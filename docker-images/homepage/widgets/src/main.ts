import fs from 'node:fs';
import express, { type Request, type Response } from 'express';
import axios from 'axios';
import dotevn from 'dotenv';
import { XMLParser } from 'fast-xml-parser';
import { SyntaxValidator } from 'fast-xml-validator';
import { Log } from './log.ts';

if (fs.existsSync('.env')) {
    dotevn.config({ path: '.env', quiet: true });
}

for (const envName of ['KIWIX_WIKIPEDIA_PASSWORD', 'KIWIX_WIKTIONARY_PASSWORD', 'PROMETHEUS_PASSWORD', 'RENOVATEBOT_RUNWISP_VIEWER_API_TOKEN', 'SMTP4DEV_PASSWORD']) {
    if (!process.env[envName]) {
        Log.error(`Env ${envName} unset!`);
        process.exit(1);
    }
}

const app = express();
const kiwixXmlParser = new XMLParser({ parseTagValue: false, removeNSPrefix: true });

// Healthcheck
app.get('/.health', (_: Request, response: Response) => {
    response.sendStatus(200);
});

// Kiwix
const kiwixInstances = {
    wikipedia: { url: 'https://wikipedia.matejhome.com', passwordEnv: 'KIWIX_WIKIPEDIA_PASSWORD' },
    wiktionary: { url: 'https://wiktionary.matejhome.com', passwordEnv: 'KIWIX_WIKTIONARY_PASSWORD' },
} as const;

app.get('/kiwix', async (request: Request, response: Response) => {
    const instanceName = request.query['instance'];
    if (typeof instanceName !== 'string' || !Object.hasOwn(kiwixInstances, instanceName)) {
        response.status(400).send({ error: `Invalid instance, expected one of: ${Object.keys(kiwixInstances).join(', ')}` });
        return;
    }
    const instance = kiwixInstances[instanceName as keyof typeof kiwixInstances];

    try {
        const axiosResponse = await axios.get<string>(`${instance.url}/catalog/v2/entries`, {
            headers: {
                authorization: `Basic ${Buffer.from(`homelab-viewer:${process.env[instance.passwordEnv]}`).toString('base64')}`,
            },
            params: {
                count: 0,
            },
            responseType: 'text',
            maxRedirects: 0,
            timeout: 10_000,
        });

        SyntaxValidator.validate(axiosResponse.data, { multipleRoots: false });
        const parsedCatalog: unknown = kiwixXmlParser.parse(axiosResponse.data);
        const feed = typeof parsedCatalog === 'object' && parsedCatalog !== null && 'feed' in parsedCatalog
            ? parsedCatalog.feed
            : null;
        const totalResults = typeof feed === 'object' && feed !== null && 'totalResults' in feed
            ? feed.totalResults
            : null;
        if (typeof totalResults !== 'string' || !/^\d+$/.test(totalResults)) {
            throw new Error('Kiwix catalog response is missing totalResults');
        }

        const archivesCount = Number(totalResults);
        if (!Number.isSafeInteger(archivesCount)) {
            throw new Error('Kiwix catalog response has an invalid totalResults');
        }

        response.status(200).send({ archives: archivesCount });
    } catch (error) {
        Log.error(`Kiwix ${instanceName} proxy request failed:`, error instanceof Error ? error.message : String(error));
        response.sendStatus(502);
    }
});

// Smtp4dev
type Smtp4devResponse = {
    results: [
        {
            isRelayed: boolean,
            deliveredTo: string,
            id: string,
            from: string,
            to: string[],
            receivedDate: string,
            subject: string,
            attachmentCount: number,
            isUnread: boolean,
        },
    ],
    currentPage: number,
    pageCount: number,
    pageSize: number,
    rowCount: number,
    firstRowOnPage: number,
    lastRowOnPage: number,
};

app.get('/smtp4dev', async (_: Request, response: Response) => {
    try {
        const axiosResponse = await axios.get('https://smtp4dev.matejhome.com/api/messages?page=1&pageSize=100', {
            headers: {
                authorization: `Basic ${Buffer.from(`homelab-viewer:${process.env['SMTP4DEV_PASSWORD']}`).toString('base64')}`,
            },
            maxRedirects: 99,
        });

        const total = (axiosResponse.data as Smtp4devResponse).results.length;
        const unread = (axiosResponse.data as Smtp4devResponse).results.filter((el) => el.isUnread === true).length;

        response.status(200);
        response.send({ total: total, unread: unread });
    } catch (error) {
        Log.error('Proxy error:', error);
        response.sendStatus(500);
    }
});

// RunWisp
const runWispInstances = new Map([
    ['renovatebot', {
        url: 'https://renovatebot.matejhome.com/runwisp/api/runs',
        tokenEnv: 'RENOVATEBOT_RUNWISP_VIEWER_API_TOKEN',
        taskName: 'renovate',
    }],
]);

type RunWispRun = {
    status: string,
    endReason?: string,
    startedAt?: string,
    endedAt?: string,
    exitCode?: number | null,
};

type RunWispRunsResponse = {
    items: RunWispRun[] | null,
};

function formatElapsed(milliseconds: number, smallestUnit: 'minute' | 'second' = milliseconds >= 3_600_000 ? 'minute' : 'second'): string {
    const { days, hours, minutes, seconds } = Temporal.Duration.from({ milliseconds: Math.max(0, milliseconds) }).round({
        largestUnit: 'day',
        smallestUnit: smallestUnit,
        roundingMode: 'ceil',
    });
    return [
        days && `${days}d`,
        hours && `${hours}h`,
        minutes && `${minutes}m`,
        seconds && `${seconds}s`,
    ].filter(Boolean).join(' ') || (smallestUnit === 'minute' ? '0m' : '0s');
}

app.get('/runwisp', async (request: Request, response: Response) => {
    const instanceName = request.query['instance'];
    const instance = typeof instanceName === 'string' ? runWispInstances.get(instanceName) : undefined;
    if (!instance) {
        response.status(400).send({ error: `Invalid instance, expected one of: ${[...runWispInstances.keys()].join(', ')}` });
        return;
    }

    try {
        const axiosResponse = await axios.get<RunWispRunsResponse>(instance.url, {
            headers: {
                authorization: `Bearer ${process.env[instance.tokenEnv]}`,
            },
            params: {
                limit: 1,
                taskName: instance.taskName,
                sortField: 'createdAt',
                sortDirection: 'desc',
            },
            maxRedirects: 0,
            timeout: 10_000,
        });

        const run = axiosResponse.data.items?.[0];
        if (!run) {
            response.status(200).send({
                state: null,
                duration: null,
                startedAgo: null,
            });
            return;
        }

        let state: 'Ongoing' | 'Succeeded' | `Failed (${string})`;
        if (run.status === 'pending' || run.status === 'running') {
            state = 'Ongoing';
        } else if (run.status === 'ended') {
            if (run.endReason === 'succeeded') {
                state = 'Succeeded';
            } else {
                const failureReason = run.endReason && run.endReason !== 'failed'
                    ? run.endReason
                    : typeof run.exitCode === 'number' && run.exitCode > 0
                        ? run.exitCode
                        : 'unknown error';
                state = `Failed (${failureReason})`;
            }
        } else {
            throw new Error('RunWisp returned an invalid run status');
        }

        const startedAtTimestamp = run.startedAt ?? null;
        let startedAgo: string | null = null;
        let duration: string | null = null;
        if (startedAtTimestamp !== null) {
            const startedAtMs = Date.parse(startedAtTimestamp);
            if (!Number.isFinite(startedAtMs)) {
                throw new Error('RunWisp returned an invalid run timestamp');
            }

            const nowMs = Date.now();
            startedAgo = `${formatElapsed(nowMs - startedAtMs, 'minute')} ago`;

            let endedAtMs: number | null = null;
            if (run.status === 'running') {
                endedAtMs = nowMs;
            } else if (run.endedAt) {
                endedAtMs = Date.parse(run.endedAt);
                if (!Number.isFinite(endedAtMs)) {
                    throw new Error('RunWisp returned an invalid run timestamp');
                }
            }

            if (endedAtMs !== null) {
                duration = formatElapsed(endedAtMs - startedAtMs);
            }
        }

        response.status(200).send({
            state: state,
            duration: duration,
            startedAgo: startedAgo,
        });
    } catch (error) {
        Log.error('RunWisp proxy request failed:', error instanceof Error ? error.message : String(error));
        response.sendStatus(502);
    }
});

// Prometheus
app.use('/prometheus', async (request: Request, response: Response) => {
    try {
        const targetUrl = `https://prometheus.matejhome.com${request.path}`;
        const axiosHeaders = {
            ...request.headers,
            authorization: `Basic ${Buffer.from(`homelab-viewer:${process.env['PROMETHEUS_PASSWORD']}`).toString('base64')}`,
        };
        delete axiosHeaders['host'];

        const axiosResponse = await axios.request({
            url: targetUrl,
            method: request.method,
            headers: axiosHeaders,
            data: request.body,
            responseType: 'stream',
            validateStatus: () => true,
            maxRedirects: 0,
        });

        response.status(axiosResponse.status);
        for (const [key, value] of Object.entries(axiosResponse.headers)) {
            response.header(key, value);
        }
        axiosResponse.data.pipe(response);
    } catch (error) {
        Log.error('Proxy error:', error);
        response.sendStatus(500);
    }
});

app.listen(8080, () => {
    Log.info('Server started.');
});

process.on('SIGTERM', () => {
    process.exit(0);
});
