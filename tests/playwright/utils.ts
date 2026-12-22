import fs from 'node:fs';
import fsx from 'node:fs/promises';
import path from 'node:path';
import { test as baseTest, Browser, BrowserContext, Page } from '@playwright/test';
import type { OverridenBrowser, OverridenContext, OverridenPage } from '#/types/playwright.d.ts';
import { Log } from '#/utils/log.ts';
import { captureHarResponseBodies } from '#/playwright/har.ts';

// Track page initialization so it is only run once and completes before closing the page
const pageSetups = new WeakMap<Page, Promise<OverridenPage>>();

const pageScreenshots = new WeakMap<Page, Promise<void>>();
const pageVideoRecordings = new WeakMap<Page, Promise<void> | null>();

/**
 * Return current test directory for storing artifacts
 */
export function testArtifactDirectory(): string {
    const testInfo = baseTest.info();
    const testName = testInfo.titlePath.filter((el) => !!el).join(' ').replaceAll(/[^a-zA-Z0-9]+/g, '-');
    return path.join('tmp', testInfo.project.name, `test---name-${testName}---id-${testInfo.testId}---try-${testInfo.retry + 1}---worker-${testInfo.workerIndex}`);
}

/**
 * Return current page directory for storing artifacts
 */
export function pageArtifactDirectory(page: OverridenPage): string {
    const pageDirectoryName = `page---date-${page._openedAt.date.toISOString().replaceAll(/[:.]/g, '-')}---hrtime-${page._openedAt.hrtime.toString(10)}`;
    return path.join(testArtifactDirectory(), pageDirectoryName);
}

/**
 * Add custom properties and override some builtin functions on a playwright Page
 */
export function extendPage(_page: Page): Promise<OverridenPage> {
    const alreadyExtendedPage = pageSetups.get(_page);
    if (alreadyExtendedPage) {
        return alreadyExtendedPage;
    }

    const extendedPage = initializePage(_page);
    pageSetups.set(_page, extendedPage);
    return extendedPage;
}

async function initializePage(_page: Page): Promise<OverridenPage> {
    const page = (_page as OverridenPage);

    // Abort when the page is already overridden
    if (page._overridden) {
        return page;
    }

    // Set defaults
    page._openedAt ??= { date: new Date(), hrtime: process.hrtime.bigint() };
    page._overridden ??= true;
    page._default ??= false;
    page._testid ??= baseTest.info().testId;

    page.beforeClose = async function (): ReturnType<OverridenPage['beforeClose']> {
        await pageSetups.get(page);
        try {
            await stopPageVideoCapture(page);
        } finally {
            await capturePageScreenshot(page);
        }
    };

    const originalClose = page.close.bind(page);
    page.close = async function (...args: Parameters<Page['close']>): ReturnType<Page['close']> {
        const errors: unknown[] = [];
        try {
            await page.beforeClose();
        } catch (error) {
            errors.push(error);
        }
        try {
            await originalClose(...args);
        } catch (error) {
            errors.push(error);
        }
        if (errors.length > 0) {
            throw new AggregateError(errors, 'Failed to close page');
        }
    };

    const originalGoto = page.goto.bind(page);
    page.goto = async function (...args: Parameters<Page['goto']>): ReturnType<Page['goto']> {
        const originalUrl = page.url();
        const targetUrl = args[0];

        try {
            return await originalGoto(...args);
        } catch (error) {
            const currentUrl = page.url();
            if (error instanceof Error) {
                (error as Error).message += `\nOriginal URL: ${originalUrl}\nTarget URL: ${targetUrl}\nCurrent URL: ${currentUrl}\nOptions: ${JSON.stringify(args[1] ?? {}, null, 0)}`;
            }
            throw error;
        }
    };

    const originalWaitForURL = page.waitForURL.bind(page);
    page.waitForURL = async function (...args: Parameters<Page['waitForURL']>): ReturnType<Page['waitForURL']> {
        const originalUrl = page.url();
        const targetUrl = args[0];

        try {
            return await originalWaitForURL(...args);
        } catch (error) {
            const currentUrl = page.url();
            if (error instanceof Error) {
                (error as Error).message += `\nOriginal URL: ${originalUrl}\nTarget URL: ${targetUrl}\nCurrent URL: ${currentUrl}\nOptions: ${JSON.stringify(args[1] ?? {}, null, 0)}`;
            }
            throw error;
        }
    };

    await setupPageConsoleCapture(page);
    await setupPageErrorCapture(page);
    await setupPageHarCapture(page);
    await setupPageVideoCapture(page);

    return page;
}

/**
 * Add custom properties and override some builtin functions on a playwright Context
 */
export async function extendContext(_context: BrowserContext): Promise<OverridenContext> {
    const context = (_context as OverridenContext);
    await new Promise((resolve, _) => { resolve(true) }); // Placeholder to avoid ESLint error

    // Abort when the context is already overridden
    if (context._overridden) {
        return context;
    }

    // Set defaults
    context._openedAt ??= { date: new Date(), hrtime: process.hrtime.bigint() };
    context._overridden ??= true;
    context._default ??= false;
    context._testid ??= baseTest.info().testId;

    // Include pages opened by the application, such as popups
    context.on('page', (page) => {
        void extendPage(page).catch((error) => Log.error(`Setting up page capture error: ${error}`));
    });

    // Make sure all opened pages in this context are automatically extended
    const originalNewPage = context.newPage.bind(context);
    context.newPage = async function (...args: Parameters<BrowserContext['newPage']>): ReturnType<BrowserContext['newPage']> {
        const page = (await originalNewPage(...args)) as OverridenPage;
        await extendPage(page);
        return page;
    };

    const originalClose = context.close.bind(context);
    context.close = async function (...args: Parameters<BrowserContext['close']>): ReturnType<BrowserContext['close']> {
        const errors: unknown[] = [];
        for (const page of context.pages()) {
            try {
                const setupPage = pageSetups.get(page);
                if (setupPage) {
                    await (await setupPage).beforeClose();
                }
            } catch (error) {
                errors.push(error);
            }
        }
        try {
            await originalClose(...args);
        } catch (error) {
            errors.push(error);
        }
        if (errors.length > 0) {
            throw new AggregateError(errors, 'Failed to close context');
        }
    };

    return context;
}

/**
 * Add custom properties and override some builtin functions on a playwright Browser
 */
export async function extendBrowser(_browser: Browser): Promise<OverridenBrowser> {
    const browser = (_browser as OverridenBrowser);
    await new Promise((resolve, _) => { resolve(true) }); // Placeholder to avoid ESLint error

    // Abort when the browser is already overridden
    if (browser._overridden) {
        return browser;
    }

    // Set defaults
    browser._openedAt ??= { date: new Date(), hrtime: process.hrtime.bigint() };
    browser._overridden ??= true;
    browser._default ??= false;

    // Make sure all opened pages in this browser are automatically extended
    const originalNewPage = browser.newPage.bind(browser);
    browser.newPage = async function (..._args: Parameters<Browser['newPage']>): ReturnType<Browser['newPage']> {
        const page = (await originalNewPage(..._args)) as OverridenPage;
        await extendContext(page.context());
        await extendPage(page);
        return page;
    };

    // Make sure all opened contexts in this browser are automatically extended
    const originalNewContext = browser.newContext.bind(browser);
    browser.newContext = async function (..._args: Parameters<Browser['newContext']>): ReturnType<Browser['newContext']> {
        const context = (await originalNewContext(..._args)) as OverridenContext;
        await extendContext(context);
        return context;
    };

    return browser;
}

async function setupPageVideoCapture(page: OverridenPage): Promise<void> {
    const outputFile = path.join(pageArtifactDirectory(page), 'video.webm');
    await page.screencast.start({ path: outputFile, size: { height: 720, width: 1280 } });
    pageVideoRecordings.set(page, null);
}

async function capturePageScreenshot(page: Page): Promise<void> {
    if (!pageSetups.has(page) || page.isClosed()) {
        return;
    }

    let screenshot = pageScreenshots.get(page);
    if (!screenshot) {
        screenshot = (async () => {
            for (const { filename, fullPage } of [
                { filename: 'screenshot.png', fullPage: false },
                { filename: 'screenshot-full.png', fullPage: true },
            ]) {
                try {
                    await page.screenshot({ path: path.join(pageArtifactDirectory(page as OverridenPage), filename), fullPage, timeout: 5000 });
                } catch (error) {
                    Log.error(`Capturing page screenshot ${filename} error: ${error}`);
                }
            }
        })();
        pageScreenshots.set(page, screenshot);
    }
    await screenshot;
}

async function stopPageVideoCapture(page: Page): Promise<void> {
    if (!pageVideoRecordings.has(page)) {
        return;
    }

    const stoppedVideo = pageVideoRecordings.get(page) ?? page.screencast.stop();
    pageVideoRecordings.set(page, stoppedVideo);
    await stoppedVideo;
}

/**
 * Forward page console logs into an attachment file
 */
async function setupPageConsoleCapture(page: OverridenPage): Promise<void> {
    const outputFile = path.join(pageArtifactDirectory(page), 'console.txt');

    // Precreate empty output file
    await fsx.mkdir(path.dirname(outputFile), { recursive: true });
    await fsx.writeFile(outputFile, '', 'utf8');

    // Forward each console.[log/error/etc...] into output file
    page.on('console', async (message) => {
        const date = new Date().toISOString();
        const location = `${message.location().url || 'N/A'}:${message.location().line ?? '?'}:${message.location().column ?? '?'}`;
        const output = message.text()
            .trim()
            .split('\n')
            .map((line) => `${date} console.${message.type()} from ${location} at ${page.url()} | ${line.trim()}\n`)
            .join('\n');
        await fsx.appendFile(outputFile, output, 'utf8');
    });
}

/**
 * Forward page errors into an attachment file
 */
async function setupPageErrorCapture(page: OverridenPage): Promise<void> {
    const outputFile = path.join(pageArtifactDirectory(page), 'errors.txt');

    // Precreate empty output file
    await fsx.mkdir(path.dirname(outputFile), { recursive: true });
    await fsx.writeFile(outputFile, '', 'utf8');

    // Forward errors into output file
    page.on('pageerror', (error) => {
        const date = new Date().toISOString();
        let output = `${date} error-${error.name} as ${page.url()}:`;

        const message = (error.message || 'N/A')
            .trim()
            .split('\n')
            .map((line) => ` | ${line.trim()}`)
            .join('\n');
        output += `\n | Message:\n${message}`;

        if (error.cause) {
            const cause = `${error.cause}`
                .trim()
                .split('\n')
                .map((line) => ` | ${line.trim()}`)
                .join('\n');
            output += `\n | Cause:\n${cause}`;
        }

        if (error.stack) {
            const stack = `${error.stack}`
                .trim()
                .split('\n')
                .map((line) => ` | ${line.trim()}`)
                .join('\n');
            output += `\n | Stack:\n${stack}`;
        }

        fs.appendFileSync(outputFile, output, 'utf8');
    });

    // Forward crashes into output file
    page.on('crash', (page) => {
        const date = new Date().toISOString();
        const output = `${date} crash at ${page.url()}`;
        fs.appendFileSync(outputFile, output, 'utf8');
    });
}

/**
 * Save HAR into an attachment file
 */
async function setupPageHarCapture(page: OverridenPage): Promise<void> {
    const outputFile = path.resolve(pageArtifactDirectory(page), 'har.json');

    // Precreate empty output file
    await fsx.mkdir(path.dirname(outputFile), { recursive: true });
    await fsx.writeFile(outputFile, '', 'utf8');

    // Capture HAR directly into output file
    await page.routeFromHAR(outputFile, {
        update: true,
        updateContent: 'embed',
        updateMode: 'full',
    });
    await captureHarResponseBodies(page, outputFile);
}
