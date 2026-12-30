import crypto from 'node:crypto';
import fs from 'node:fs';
import fsx from 'node:fs/promises';
import https from 'node:https';
import os from 'node:os';
import path from 'node:path';
import axios, { AxiosRequestConfig, type AxiosResponse } from 'axios';
import dotevn from 'dotenv';
import { execa } from 'execa';
import express, { type Request, type Response } from 'express';
import png2ico from 'png-to-ico';
import { CookieJar } from 'tough-cookie';
import { Log } from './log.ts';

if (fs.existsSync('.env')) {
    dotevn.config({ path: '.env', quiet: true });
}

let started = false;

async function delay(timeout: number): Promise<void> {
    return new Promise((resolve) => {
        setTimeout(() => {
            resolve();
        }, timeout);
    });
}

type EnvMode = 'dev' | 'prod';

const envMode = (() => {
    if (!process.env['HOMELAB_ENV']) {
        Log.error('HOMELAB_ENV is unset');
        process.exit(1);
    }
    return process.env['HOMELAB_ENV'] as EnvMode;
})();

const appType = (() => {
    if (!process.env['HOMELAB_APP_TYPE']) {
        Log.error('HOMELAB_APP_TYPE is unset');
        process.exit(1);
    }
    return process.env['HOMELAB_APP_TYPE'];
})();

type UrlsConfig = {
    type: string,
    favicons: {
        default?: string;
    },
    urls: {
        env?: 'dev' | 'prod',
        path: string,
        target: string,
    }[],
}

const urlsConfig = JSON.parse(fs.readFileSync('urls.json', 'utf8')) as UrlsConfig;
const fileCache = new Map<string, Buffer>();

function upstreamUrl(imagePath: string): string {
    if (urlsConfig.type != appType) {
        throw new Error(`No favicon configuration for app type ${appType}`);
    }
    const faviconPath = urlsConfig.favicons.default || imagePath;

    if (faviconPath.startsWith('@')) {
        return faviconPath;
    }

    // Full URL bypasses Apache upstream routes, e.g. to fetch directly from the app container
    if (/^https?:\/\//.test(faviconPath)) {
        return faviconPath;
    }

    const upstreamUrl =
        urlsConfig.urls
        .filter((el) => !el.env || el.env == envMode) // Filter URLs for current ENV mode
        .filter((el) => el.path === faviconPath || (el.path.endsWith('/') && faviconPath.startsWith(el.path))) // Filter upstream based on the path
        .toSorted((a, b) => a.path.length - b.path.length) // Prefer the most-specific matching route over a catch-all route
        .at(-1)!;
    if (!upstreamUrl) {
        throw new Error(`Unknown target for path ${imagePath}`);
    }

    const resolvedPath = faviconPath.replace(upstreamUrl.path, URL.parse(upstreamUrl.target)!.pathname);
    return upstreamUrl.target + resolvedPath;
}

/**
 * Extract largest Image component from an ICO image
 * The output is usually a PNG, but can be other formats, depending what was inside the ICO
 */
async function extractLargestPngFromIco(icoImage: Buffer): Promise<Buffer> {
    const tmpDir = await fsx.mkdtemp(path.join(os.tmpdir(), 'favicons-'));
    try {
        const tmpIco = path.join(tmpDir, 'favicon.ico');
        await fsx.writeFile(tmpIco, icoImage);

        await execa('magick', ['convert', '-background', 'none', '-auto-orient', tmpIco, path.join(tmpDir, 'favicon.png')]);

        // Find the biggest PNG
        const files = await fsx.readdir(tmpDir, { withFileTypes: true, recursive: false });
        const convertedPngs = files.filter(el => el.isFile() && el.name.endsWith('.png'));
        let maxSize = 0;
        let biggestPngFile = '';
        for (const file of convertedPngs) {
            const { width, height } = await imageDimensions(path.join(tmpDir, file.name));
            if (width * height > maxSize) {
                maxSize = width * height;
                biggestPngFile = file.name;
            }
        }

        if (!biggestPngFile) {
            throw new Error('No PNG extracted from ICO');
        }

        return await fsx.readFile(path.join(tmpDir, biggestPngFile));
    } finally {
        await fsx.rm(tmpDir, { recursive: true, force: true });
    }
}

async function imageDimensions(input: string | Buffer): Promise<{ width: number; height: number }> {
    const result = typeof input === 'string'
        ? await execa('magick', ['identify', '-format', '%w %h', input])
        : await execa('magick', ['identify', '-format', '%w %h', '-'], { input });
    const [width, height] = result.stdout.split(' ').map(Number);
    if (!width || !height) {
        throw new Error('Could not determine image dimensions');
    }
    return { width, height };
}

/**
 * Converts PNG to PNG, downsizing images larger than 64x64 px
 */
async function convertPngToPng(pngImage: Buffer): Promise<Buffer> {
    const { stdout } = await execa('magick', ['-', '-resize', '64x64>', 'png:-'], {
        input: pngImage,
        encoding: 'buffer',
    });
    return Buffer.from(stdout);
}

/**
 * Converts ICO to PNG
 * Usually just passes the PNG as is
 * But if the source is too big, it downsizes it to 64x64 px
 */
async function convertIcoToPng(icoImage: Buffer): Promise<Buffer> {
    const pngBuffer = await extractLargestPngFromIco(icoImage);
    return await convertPngToPng(pngBuffer);
}

async function convertPngToIco(pngImage: Buffer): Promise<Buffer> {
    const sizes = [32, 16];
    const pngs: Buffer[] = [];
    const { width, height } = await imageDimensions(pngImage);
    for (const size of sizes) {
        if (width < size || height < size) {
            continue;
        }
        const { stdout } = await execa('magick', ['-', '-resize', `${size}x${size}`, 'png:-'], {
            input: pngImage,
            encoding: 'buffer',
        });
        pngs.push(Buffer.from(stdout));
    }

    if (pngs.length === 0) {
        // Fallback in case the source PNG is too small for predefined sizes
        pngs.push(pngImage);
    }

    return await png2ico(pngs);
}

async function convertIcoToIco(icoImage: Buffer): Promise<Buffer> {
    const pngBuffer = await extractLargestPngFromIco(icoImage);
    return convertPngToIco(pngBuffer);
}

async function convertSvgToPng(svgImage: Buffer): Promise<Buffer> {
    const { stdout } = await execa('magick', ['svg:-', '-resize', '64x64^', '-gravity', 'center', '-extent', '64x64', 'png:-'], {
        input: svgImage,
        encoding: 'buffer',
    });
    return Buffer.from(stdout);
}

async function convertSvgToIco(svgImage: Buffer): Promise<Buffer> {
    const png = await convertSvgToPng(svgImage);
    const output = await convertPngToIco(png);
    return output;
}

function hashImage(image: Buffer): string {
    return crypto.createHash('sha256').update(image).digest('hex').slice(-10);
}

async function convertImage(upstreamImage: Buffer, sourceImageType: 'ico' | 'png' | 'svg', targetImageType: 'ico' | 'png'): Promise<Buffer> {
    const upstreamImageHash = hashImage(upstreamImage);
    const imageKey = `${sourceImageType}-${upstreamImageHash}-${targetImageType}`;

    const cachedImage = fileCache.get(imageKey);
    if (cachedImage) {
        Log.info(`Serving cached image: ${imageKey}`);
        return cachedImage;
    }

    const output = await (async () => {
        switch (sourceImageType) {
            case 'ico':
                return targetImageType === 'png' ? await convertIcoToPng(upstreamImage) : await convertIcoToIco(upstreamImage);
            case 'png':
                return targetImageType === 'png' ? await convertPngToPng(upstreamImage) : await convertPngToIco(upstreamImage);
            case 'svg':
                return targetImageType === 'png' ? await convertSvgToPng(upstreamImage) : await convertSvgToIco(upstreamImage);
            default:
                throw new Error(`Unknown source image type: ${sourceImageType}`);
        }
    })();

    Log.info(`Saving converted image: ${imageKey}`);
    fileCache.set(imageKey, output);
    return output;
}

async function requestImage(imageUrl: string): Promise<Buffer> {
    if (imageUrl.startsWith('@')) {
        return await fsx.readFile(imageUrl.replace(/^@/, './icons/'));
    }

    const imagePath = URL.parse(imageUrl)!.pathname;
    const allowedMimeTypes = (() => {
        switch (path.extname(imagePath).slice(1)) {
            case 'png': return ['image/png', 'image/x-png', 'application/png', 'application/x-png'];
            case 'svg': return ['image/svg+xml', 'application/svg+xml', 'text/svg+xml', 'image/svg', 'text/xml', 'application/xml'];
            case 'ico': return ['image/x-icon', 'image/vnd.microsoft.icon', 'image/ico', 'image/icon', 'application/ico', 'application/x-icon', 'application/x-ico'];
            default: throw new Error(`Unknown image type: ${imagePath}`);
        }
    })();

    const headers: Record<string, string> = {};
    const basicAuthUsername = (() => {
        switch (appType) {
            case 'prometheus':
            case 'smtp4dev':
            case 'vnc': {
                return 'admin';
            }
            default: {
                return '';
            }
        }
    })();
    const basicAuthPassword = (() => {
        switch (appType) {
            case 'prometheus':
            case 'smtp4dev':
            case 'vnc': {
                const password = process.env['FAVICON_PASSWORD'];
                if (!password) {
                    throw new Error('Env FAVICON_PASSWORD unset');
                }
                return password;
            }
            default: {
                return '';
            }
        }
    })();
    switch (appType) {
        case 'prometheus':
        case 'smtp4dev':
        case 'vnc': {
            headers['Authorization'] = `Basic ${Buffer.from(`${basicAuthUsername}:${basicAuthPassword}`).toString('base64')}`;
            break;
        }
        default: {
            break;
        }
    }
    const requestConfig: AxiosRequestConfig = {
        headers: headers,
        maxRedirects: 99,
        responseType: 'arraybuffer',
        timeout: 1000,
        validateStatus: () => true,
        httpsAgent: new https.Agent({
            rejectUnauthorized: false
        }),
    };

    const axiosResponse = await (async () => {
        switch (appType) {
            case 'homepage': return await requestHomepageImage(imageUrl, requestConfig);
            default: return await axios.get<ArrayBuffer>(imageUrl, requestConfig);
        }
    })();

    if (axiosResponse.status === 0) {
        throw new Error(`Upstream unavailable: ${axiosResponse}`);
    }
    if (axiosResponse.status !== 200) {
        throw new Error(`Upstream returned status ${axiosResponse.status} for ${imageUrl}`);
    }
    const contentType = `${axiosResponse.headers['Content-Type'] || axiosResponse.headers['content-type']}`.split(';')[0];
    if (!allowedMimeTypes.includes(contentType)) {
        throw new Error(`Upstream returned mismatched image type ${contentType} for ${imageUrl}, expected one of ${allowedMimeTypes.join(', ')}`);
    }

    return Buffer.from(axiosResponse.data);
}

// Homepage needs multi-request authentication flow before we can request the actual image
async function requestHomepageImage(imageUrl: string, requestConfig: AxiosRequestConfig): Promise<AxiosResponse<ArrayBuffer>> {
    // Force HTTPS even when accessing homepage over internal HTTP
    function secureCookieUrl(url: string): string {
        const secureUrl = new URL(url);
        secureUrl.protocol = 'https:';
        return secureUrl.toString();
    }

    const password = process.env['FAVICON_PASSWORD'];
    if (!password) {
        throw new Error('Env FAVICON_PASSWORD unset');
    }

    const cookieJar = new CookieJar();

    async function request<T>(url: string, options: AxiosRequestConfig): Promise<AxiosResponse> {
        const requestUrl = new URL(url, imageUrl).toString();
        const cookie = await cookieJar.getCookieString(secureCookieUrl(requestUrl));
        const response = await axios.request<T>({
            ...requestConfig,
            url: requestUrl,
            headers: {
                ...requestConfig.headers,
                ...options.headers,
                ...(cookie ? { Cookie: cookie } : {}),
            },
            maxRedirects: options.maxRedirects ?? requestConfig.maxRedirects ?? 0,
            ...(options.data ? { data: options.data } : {}),
            method: options.method ?? requestConfig.method ?? 'GET',
            responseType: options.responseType ?? requestConfig.responseType ?? 'arraybuffer',
        });
        const setCookies = response.headers['set-cookie'];
        if (setCookies) {
            await Promise.all(setCookies.map(async (setCookie) => {
                await cookieJar.setCookie(setCookie, secureCookieUrl(requestUrl));
            }));
        }
        return response;
    };

    const csrfResponse = await request<{ csrfToken?: unknown }>('/api/auth/csrf', {
        responseType: 'json',
    });
    const csrfToken = csrfResponse.data.csrfToken;
    if (csrfResponse.status !== 200 || typeof csrfToken !== 'string') {
        throw new Error('Unable to get Homepage authentication CSRF token');
    }

    const signInResponse = await request('/api/auth/callback/credentials', {
        method: 'post',
        data: new URLSearchParams({
            callbackUrl: '/',
            csrfToken: csrfToken,
            json: 'true',
            password: password,
        }),
        headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
        },
    });
    if (signInResponse.status !== 200) {
        throw new Error(`Homepage sign-in failed with status ${signInResponse.status}`);
    }

    const imageResponse = await request<ArrayBuffer>(imageUrl, {});
    return imageResponse;
}

async function getFavicon(imagePath: string): Promise<Buffer> {
    const outputImageType = path.extname(imagePath).slice(1) as 'ico' | 'png';

    switch (outputImageType) {
        case 'ico':
        case 'png':
            break;
        default:
            throw new Error(`Unknown image type ${imagePath}`);
    }

    const upstreamImageUrl = upstreamUrl(imagePath);
    const upstreamImage = await requestImage(upstreamImageUrl);
    const outputImage = await convertImage(upstreamImage, (upstreamImageUrl.startsWith('@') ? path.extname(upstreamImageUrl.replace(/^@/, '')).slice(1) : path.extname(URL.parse(upstreamImageUrl)!.pathname).slice(1)) as 'ico' | 'png' | 'svg', outputImageType);
    return outputImage;
}

const app = express();

// Healthcheck
app.get('/.health', (_: Request, response: Response) => {
    response.sendStatus(started ? 200 : 503);
});

app.get('/favicon.ico', async (request: Request, response: Response) => {
    try {
        const image = await getFavicon(request.path);
        response.status(200);
        response.setHeader('Content-Type', 'image/x-icon');
        response.send(image);
    } catch (error) {
        Log.error('Favicon error:', error);
        response.sendStatus(500);
    }
});

app.get('/favicon.png', async (request: Request, response: Response) => {
    try {
        const image = await getFavicon(request.path);
        response.status(200);
        response.setHeader('Content-Type', 'image/png');
        response.send(image);
    } catch (error) {
        Log.error('Favicon error:', error);
        response.sendStatus(500);
    }
});

app.listen(8080, () => {
    Log.info('Server started.');
});

// Request favicons at startup before reporting successful start
(async () => {
    async function getFaviconStartup(path: string) {
        while (true) {
            try {
                await getFavicon(path);
                break;
            } catch {
                await delay(1000);
            }
        }
    }

    const startTimeout = setTimeout(() => {
        Log.error('Favicon startup did not complete within 5 minutes, consider investigation.');
    }, 5 * 60_000);

    try {
        await Promise.all([
            getFaviconStartup('favicon.ico'),
            getFaviconStartup('favicon.png'),
        ]);
    } finally {
        clearTimeout(startTimeout);
    }

    started = true;
})();

process.on('SIGTERM', () => {
    process.exit(0);
});
