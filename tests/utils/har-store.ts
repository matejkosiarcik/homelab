import { URL } from 'node:url';
import { formatISO } from 'date-fns';
import { Entry as HarEntry } from 'har-format';
import { redactHarEntry } from '#/utils/har-redaction.ts';

export type AxiosHarTimings = {
    blocked?: number;
    connect?: number;
    dns?: number;
    receive?: number;
    send?: number;
    ssl?: number;
    wait?: number;
};

type AxiosHarStoreEntry = {
    request: {
        body: string;
        headers: Record<string, MaybeArray<string>>;
        httpVersion: string;
        method: string;
        url: string;
        startDate: Date | null,
    };
    response: {
        body: string;
        error: string | null;
        headers: Record<string, MaybeArray<string>>;
        httpVersion: string;
        status: number;
        statusText: string;
        endDate: Date | null;
        timings: AxiosHarTimings;
    };
};

function getHeaderValues(headers: Record<string, MaybeArray<string>>, name: string): string[] {
    return Object.entries(headers)
        .filter(([key]) => key.toLowerCase() === name.toLowerCase())
        .flatMap(([, value]) => [value].flat());
}

/**
 * Store axios requests/responses and output HAR files for usage in test reports
 */
export class AxiosHarStore {
    private static _shared: AxiosHarStore | undefined;
    private readonly _entries: HarEntry[] = [];

    public constructor() {}

    public static get shared(): AxiosHarStore {
        if (!this._shared) {
            this._shared = new AxiosHarStore();
        }
        return this._shared;
    }

    public get entries(): HarEntry[] {
        return this._entries;
    }

    public clear(): void {
        this._entries.splice(0);
    }

    public addEntry(entry: AxiosHarStoreEntry): void {
        this._entries.push({
            cache: {},
            pageref: '',
            request: {
                bodySize: entry.request.body.length,
                cookies: (() => {
                    const cookies = getHeaderValues(entry.request.headers, 'cookie')
                        .flatMap((header) => header.split(';'))
                        .map((cookie) => cookie.trim())
                        .filter((cookie) => cookie.includes('='));
                    return cookies.map((value) => ({
                        name: value.split('=', 2)[0],
                        value: value.slice(value.indexOf('=') + 1),
                    }));
                })(),
                headers:
                    Object.entries(entry.request.headers)
                        .map(([key, value]) => {
                            return [value].flat().map((value) => ({ name: key, value: value }));
                        })
                        .flat(),
                headersSize: -1,
                httpVersion: entry.request.httpVersion,
                method: entry.request.method.toUpperCase(),
                postData:
                    entry.request.body ?
                        {
                            mimeType: getHeaderValues(entry.request.headers, 'content-type')[0]?.split(';')[0] ?? 'x-unknown',
                            params: undefined,
                            text: entry.request.body,
                        }
                    : undefined,
                queryString:
                    Array.from(URL.parse(entry.request.url)?.searchParams.entries() ?? []).map(([key, value]) => ({
                        name: key,
                        value: value,
                    })),
                url: entry.request.url,
            },
            response: {
                _transferSize: -1,
                bodySize: entry.response.body.length,
                comment: entry.response.error || undefined,
                content: {
                    compression: 0,
                    mimeType: getHeaderValues(entry.response.headers, 'content-type')[0]?.split(';')[0] ?? 'x-unknown',
                    size: entry.response.body.length,
                    text: entry.response.body,
                },
                cookies: (() => {
                    return getHeaderValues(entry.response.headers, 'set-cookie').map((value) => {
                        const parts = value.split(';').map((part) => part.trim());
                        const cookie = parts[0];
                        const expires = parts.find((part) => /^expires=/i.test(part))?.slice('expires='.length);
                        const expiresTime = expires ? Date.parse(expires) : NaN;
                        return {
                            expires: Number.isNaN(expiresTime) ? undefined : formatISO(new Date(expiresTime)),
                            httpOnly: parts.some((part) => part.toLowerCase() === 'httponly'),
                            name: cookie.split('=', 2)[0],
                            path: parts.find((part) => /^path=/i.test(part))?.slice('path='.length) || 'N/A',
                            sameSite: parts.find((part) => /^samesite=/i.test(part))?.slice('samesite='.length) || 'None',
                            secure: parts.some((part) => part.toLowerCase() === 'secure'),
                            value: cookie.includes('=') ? cookie.slice(cookie.indexOf('=') + 1) : '',
                        };
                    });
                })(),
                headers:
                    Object.entries(entry.response.headers)
                        .map(([key, value]) => {
                            return [value].flat().map((value) => ({ name: key, value: value }));
                        })
                        .flat(),
                headersSize: -1,
                httpVersion: entry.response.httpVersion,
                redirectURL: '',
                status: entry.response.status,
                statusText: entry.response.statusText,
            },
            startedDateTime: entry.request.startDate ? formatISO(entry.request.startDate) : 'N/A',
            time: (entry.request.startDate && entry.response.endDate) ? (entry.response.endDate.getTime() - entry.request.startDate.getTime()) : -1,
            timings: {
                blocked: entry.response.timings.blocked ?? -1,
                connect: entry.response.timings.connect ?? -1,
                dns: entry.response.timings.dns ?? -1,
                receive: entry.response.timings.receive ?? -1,
                send: entry.response.timings.send ?? -1,
                ssl: entry.response.timings.ssl ?? -1,
                wait: entry.response.timings.wait ?? -1,
            },
        });
    }

    public getOutput(): string {
        const output = {
            log: {
                creator: {
                    name: 'Homelab Tests',
                    version: '0.0.0',
                },
                entries: this._entries.map(redactHarEntry),
                pages: [],
                version: '1.2',
            },
        };
        return JSON.stringify(output);
    }
}
