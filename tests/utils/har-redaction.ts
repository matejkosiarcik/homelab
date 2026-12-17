import type { Entry as HarEntry } from 'har-format';

const assetExtensions = /\.(?:html?|xhtml|css|m?js|cjs|jsx|png|jpe?g|gif|webp|avif|svg|ico|bmp|tiff?|apng|mp4|m4v|webm|mov|avi|mpe?g|ogv|3gp)$/i;

export function isRedactedHarBody(url: string, contentType: string): boolean {
    const mimeType = contentType.split(';', 1)[0].trim().toLowerCase();
    const pathname = URL.parse(url)?.pathname ?? url.split(/[?#]/, 1)[0];

    if (/\.map$/i.test(pathname)) {
        return true;
    }
    if (mimeType.startsWith('image/') || mimeType.startsWith('video/')) {
        return true;
    }
    if (['text/html', 'application/xhtml+xml', 'text/css', 'text/jscript', 'text/livescript', 'application/node', 'application/source-map', 'application/x-sourcemap', 'text/x-sourcemap'].includes(mimeType)) {
        return true;
    }
    if (/^(?:application|text)\/(?:x-)?(?:java|ecma)script(?:1\.\d)?$/.test(mimeType)) {
        return true;
    }
    return ['', 'x-unknown', 'application/octet-stream', 'text/plain'].includes(mimeType) && assetExtensions.test(pathname);
}

function isSourceMap(contentType: string, text: string | undefined, encoding: string | undefined): boolean {
    if (!text || (encoding && encoding !== 'base64') || !/(?:json|\+json)(?:\s*;|$)/i.test(contentType)) {
        return false;
    }
    try {
        const decoded = encoding === 'base64' ? Buffer.from(text, 'base64').toString('utf8') : text;
        if (!decoded.includes('"sources"') && !decoded.includes('"sections"')) {
            return false;
        }
        const content: unknown = JSON.parse(decoded);
        if (!content || typeof content !== 'object') {
            return false;
        }
        const sourceMap = content as Record<string, unknown>;
        return sourceMap['version'] === 3 && ((Array.isArray(sourceMap['sources']) && typeof sourceMap['mappings'] === 'string') || Array.isArray(sourceMap['sections']));
    } catch {
        return false;
    }
}

export function redactHarEntry(entry: HarEntry): HarEntry {
    const postData = entry.request.postData ? { ...entry.request.postData } : undefined;
    if (postData && isRedactedHarBody(entry.request.url, postData.mimeType)) {
        delete postData.text;
        delete postData.params;
    }

    const content = { ...entry.response.content };
    if (isRedactedHarBody(entry.request.url, content.mimeType) || isSourceMap(content.mimeType, content.text, content.encoding)) {
        delete content.text;
        delete content.encoding;
    }

    return {
        ...entry,
        request: { ...entry.request, postData },
        response: { ...entry.response, content },
    };
}
