import fsx from 'node:fs/promises';
import path from 'node:path';
import axios from 'axios';
import { assert } from 'simple-assert';
import parseDuration from 'parse-duration-ms';
import sleep from 'sleep-promise';
import { Log } from './log.ts';

type InputHealthcheck = {
    grace: string,
    name: string,
    schedule: string,
    slug: string,
    tz: string,
};

type DeclaredHealthcheck = {
    grace: number,
    name: string,
    schedule: string,
    slug: string,
    tz: string,
};

type Healthcheck = DeclaredHealthcheck & {
    channels: string,
    uuid: string,
};

type NotificationChannel = {
    id: string,
    kind: string,
    name: string,
};

async function loadHealthchecks(file: string): Promise<DeclaredHealthcheck[]> {
    const fileContent = await fsx.readFile(file, 'utf8');
    const inputHealthchecks = JSON.parse(fileContent) as { healthchecks: InputHealthcheck[] };
    const outputHealthchecks = inputHealthchecks.healthchecks.map((healthcheck) => ({
        grace: parseDuration(healthcheck.grace)! / 1000,
        name: healthcheck.name,
        schedule: healthcheck.schedule,
        slug: healthcheck.slug,
        tz: healthcheck.tz,
    }));

    return outputHealthchecks;
}

// Not sure why, but this functions seems to be necessary for healthchecks v4, otherwise we get lots of ECONNRESET/socket hang up errors
async function retry<T>(fn: () => Promise<T>, _config: { retries?: number | undefined, delay?: number | undefined, onRetry?: ((error: unknown) => void | Promise<void>) | undefined }): Promise<T> {
    const config = {
        retries: _config.retries ?? 1,
        delay: _config.delay ?? 0,
        onRetry: _config.onRetry ?? (() => {}),
    }
    let lastError: unknown;
    for (let i = 0; i < config.retries; i++) {
        try {
            return await fn();
        } catch (error) {
            lastError = error;
            await config.onRetry(error);
            await sleep(config.delay);
        }
    }
    throw lastError;
}

function decodeResponseBody(responseData: unknown): string {
    if (typeof responseData === 'string') {
        return responseData;
    } else if (responseData === null || responseData === undefined) {
        return '';
    } else if (responseData instanceof ArrayBuffer) {
        return new TextDecoder().decode(responseData);
    } else if (ArrayBuffer.isView(responseData)) {
        return new TextDecoder().decode(new Uint8Array(responseData.buffer, responseData.byteOffset, responseData.byteLength));
    } else if (typeof responseData === 'object') {
        return JSON.stringify(responseData) ?? String(responseData);
    }

    return String(responseData);
}

(async () => {
    const statusFile = path.join('tmpfs', 'status.txt');
    await fsx.mkdir(path.dirname(statusFile), { recursive: true });
    await fsx.writeFile(statusFile, 'starting', { encoding: 'utf8', mode: 0o644 });
    await fsx.chmod(statusFile, 0o644);

    axios.defaults.headers.common['X-Api-Key'] = process.env['HEALTHCHECKS_API_KEY'] || (() => {
        throw new Error("HEALTHCHECKS_API_KEY unset");
    })();

    axios.defaults.baseURL = 'http://app:8000/api/v3';
    axios.defaults.validateStatus = () => true;

    Log.info('Waiting for healthchecks to return status 200');
    const startDate = new Date();
    while (true) {
        const currentDate = new Date();
        const elapsedSeconds = (currentDate.getTime() - startDate.getTime()) / 1000;
        if (elapsedSeconds > 60) {
            throw new Error("Couldn't connect to healthcheck-app in reasonable time.");
        }

        try {
            const response = await axios.get('/status');
            assert(response.status === 200, `Failed to connect to healthcheck-app\nStatus: ${response.status}\nBody: ${decodeResponseBody(response.data)}`);
            break;
        } catch {
            await sleep(1000);
        }
    }
    Log.info('Healthchecks status OK');

    // Load new healthchecks
    const declaredHealthchecks = await loadHealthchecks('healthchecks.json');

    // Load existing healthchecks in database
    const existingHealthchecks = await (async () => {
        Log.info('Loading list of existing healthchecks');
        return await retry(async () => {
            const response = await axios.get('/checks/');
            assert(response.status === 200, `Failed to fetch list of healthchecks\nStatus: ${response.status}\nBody: ${decodeResponseBody(response.data)}`);
            const body = response.data as { checks: Healthcheck[] };
            return body.checks;
        }, {
            retries: 3,
            delay: 1000,
            onRetry: (error) => {
                Log.warn(`Failed to fetch list of healthchecks, retrying... Error: ${error}`);
            },
        });
    })();

    // Load all notification channels before modifying healthchecks
    const notificationChannelIds = await (async () => {
        Log.info('Loading list of notification channels');
        return await retry(async () => {
            const response = await axios.get('/channels/');
            assert(response.status === 200, `Failed to fetch list of notification channels\nStatus: ${response.status}\nBody: ${decodeResponseBody(response.data)}`);
            const body = response.data as { channels: NotificationChannel[] };
            return new Set(body.channels.map((channel) => channel.id));
        }, {
            retries: 3,
            delay: 1000,
            onRetry: (error) => {
                Log.warn(`Failed to fetch list of notification channels, retrying... Error: ${error}`);
            },
        });
    })();
    const notificationChannels = [...notificationChannelIds].toSorted().join(',');
    Log.info('Noitifications:', notificationChannels);

    // Delete healthchecks in database which are no longer used
    const healthchecksToDelete = existingHealthchecks.filter((el1) => !declaredHealthchecks.find((el2) => el2.slug === el1.slug));
    for (const healthcheck of healthchecksToDelete) {
        Log.info(`Deleting healthcheck ${healthcheck.slug}`);
        await retry(async () => {
            const response = await axios.delete(`/checks/${healthcheck.uuid}`);
            assert(response.status === 200, `Failed to delete healthcheck\nStatus: ${response.status}\nBody: ${decodeResponseBody(response.data)}`);
        }, {
            retries: 3,
            delay: 1000,
            onRetry: (error) => {
                Log.warn(`Failed to delete healthcheck, retrying... Error: ${error}`);
            },
        });
    }

    // Edit existing healthchecks in database
    const healthchecksToEdit = existingHealthchecks.filter((el1) => declaredHealthchecks.find((el2) => el2.slug === el1.slug));
    for (const healthcheck of healthchecksToEdit) {
        const declaredHealthcheck = declaredHealthchecks.find((el) => el.slug === healthcheck.slug)!;
        const updatedHealthcheck = {
            ...healthcheck,
            channels: notificationChannels,
            grace: declaredHealthcheck.grace,
            name: declaredHealthcheck.name,
            schedule: declaredHealthcheck.schedule,
            tz: declaredHealthcheck.tz,
        };
        if (declaredHealthcheck.schedule !== healthcheck.schedule || declaredHealthcheck.grace !== healthcheck.grace || declaredHealthcheck.name !== healthcheck.name || declaredHealthcheck.tz !== healthcheck.tz || healthcheck.channels.split(',').filter(Boolean).toSorted().join(',') !== notificationChannels) {
            await retry(async () => {
                Log.info(`Updating healthcheck ${healthcheck.slug}`);
                const response = await axios.post(`/checks/${healthcheck.uuid}`, updatedHealthcheck);
                assert(response.status === 200, `Failed to update healthcheck\nStatus: ${response.status}\nBody: ${decodeResponseBody(response.data)}`);
            }, {
                retries: 3,
                delay: 1000,
                onRetry: (error) => {
                    Log.warn(`Failed to update healthcheck, retrying... Error: ${error}`);
                },
            });
        } else {
            Log.info(`Healthcheck ${healthcheck.slug} already up-to-date.`);
        }
    }

    // Add new healthchecks to database
    const healthchecksToAdd = declaredHealthchecks.filter((el1) => !existingHealthchecks.find((el2) => el2.slug === el1.slug));
    for (const healthcheck of healthchecksToAdd) {
        await retry(async () => {
            Log.info(`Creating healthcheck ${healthcheck.slug}`);
            const response = await axios.post('/checks/', { ...healthcheck, channels: notificationChannels }, {
                headers: {
                    'Content-Type': 'application/json',
                },
            });
            assert(response.status === 201, `Failed to create healthcheck\nStatus: ${response.status}\nBody: ${decodeResponseBody(response.data)}`);
        }, {
            retries: 3,
            delay: 1000,
            onRetry: (error) => {
                Log.warn(`Failed to create healthcheck, retrying... Error: ${error}`);
            },
        });
    }

    Log.info('Setup successful');
    await fsx.writeFile(statusFile, 'started\n', { encoding: 'utf8', mode: 0o644 });
    await fsx.chmod(statusFile, 0o644);

    // Sleep forever
    while (true) {
        await sleep(Math.pow(2, 31) - 1);
    }
})();
