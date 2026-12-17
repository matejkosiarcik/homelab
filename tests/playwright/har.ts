import fs from 'node:fs/promises';
import type { CDPSession, Page } from '@playwright/test';
import type { Har } from 'har-format';
import { isRedactedHarBody, redactHarEntry } from '#/utils/har-redaction.ts';

type CapturedBody = {
    url: string;
    method: string;
    startedAt: number;
    status: number;
    body: Buffer;
};

const captures = new Map<string, { bodies: CapturedBody[], pending: Set<Promise<void>> }>();

function isStructuredText(contentType: string): boolean {
    const mimeType = contentType.split(';', 1)[0].trim().toLowerCase();
    return mimeType === 'application/json' || mimeType === 'text/json' || mimeType.endsWith('+json') || mimeType === 'application/xml' || mimeType === 'text/xml' || mimeType.endsWith('+xml');
}

export async function captureHarResponseBodies(page: Page, outputFile: string): Promise<void> {
    if (page.context().browser()?.browserType().name() !== 'chromium') {
        return;
    }

    const session: CDPSession = await page.context().newCDPSession(page);
    const capture = { bodies: [] as CapturedBody[], pending: new Set<Promise<void>>() };
    const requestStarts = new Map<string, number>();
    captures.set(outputFile, capture);

    session.on('Network.requestWillBeSent', (event) => {
        requestStarts.set(event.requestId, event.wallTime * 1000);
    });

    session.on('Fetch.requestPaused', (event) => {
        const pending = (async () => {
            try {
                const contentType = event.responseHeaders?.find((header) => header.name.toLowerCase() === 'content-type')?.value ?? '';
                if (event.responseStatusCode && event.networkId && isStructuredText(contentType) && !isRedactedHarBody(event.request.url, contentType)) {
                    const startedAt = requestStarts.get(event.networkId);
                    if (startedAt !== undefined) {
                        const result = await session.send('Fetch.getResponseBody', { requestId: event.requestId });
                        capture.bodies.push({
                            url: event.request.url,
                            method: event.request.method,
                            startedAt: startedAt,
                            status: event.responseStatusCode,
                            body: Buffer.from(result.body, result.base64Encoded ? 'base64' : 'utf8'),
                        });
                    }
                }
            } catch {
                // Playwright may close the page before a response body is available
            } finally {
                await session.send('Fetch.continueRequest', { requestId: event.requestId }).catch(() => {});
            }
        })();
        capture.pending.add(pending);
        void pending.finally(() => capture.pending.delete(pending));
    });

    await session.send('Network.enable');
    await session.send('Fetch.enable', { patterns: [{ urlPattern: '*', requestStage: 'Response' }] });
}

export async function completeHarResponseBodies(outputFile: string): Promise<void> {
    const capture = captures.get(outputFile);
    captures.delete(outputFile);
    await Promise.all(capture?.pending ?? []);
    const content = await fs.readFile(outputFile, 'utf8');
    if (!content) {
        return;
    }
    const har = JSON.parse(content) as Har;
    const matchedEntries = new Set<Har['log']['entries'][number]>();

    for (const body of capture?.bodies ?? []) {
        const candidates = har.log.entries.filter((entry) =>
            entry.request.url === body.url && entry.request.method === body.method && entry.response.status === body.status &&
            !matchedEntries.has(entry) && Math.abs(Date.parse(entry.startedDateTime) - body.startedAt) < 1000
        );
        candidates.sort((a, b) => Math.abs(Date.parse(a.startedDateTime) - body.startedAt) - Math.abs(Date.parse(b.startedDateTime) - body.startedAt));
        const entry = candidates[0];
        if (!entry || (candidates[1] && candidates[1].startedDateTime === entry.startedDateTime)) {
            continue;
        }
        matchedEntries.add(entry);
        if (entry.response.content.text !== undefined) {
            continue;
        }
        entry.response.content.size = body.body.length;
        try {
            entry.response.content.text = new TextDecoder('utf-8', { fatal: true }).decode(body.body);
            delete entry.response.content.encoding;
        } catch {
            entry.response.content.text = body.body.toString('base64');
            entry.response.content.encoding = 'base64';
        }
    }

    har.log.entries = har.log.entries.map(redactHarEntry);
    await fs.writeFile(outputFile, JSON.stringify(har), 'utf8');
}
