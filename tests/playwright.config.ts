import events from 'node:events';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import type { PlaywrightTestConfig, Project, ReporterDescription } from '@playwright/test';
import { defineConfig } from '@playwright/test';
import dotenv from 'dotenv';

// Increase limit (default is 10) to not run into "MaxListenersExceededWarning"
events.EventEmitter.defaultMaxListeners = 100;

// Load env files
if (!fs.existsSync('.secrets.env')) {
    throw new Error('Secrets file .secrets.env not found');
}
dotenv.config({ path: '.secrets.env', quiet: true, fast: true });
if (fs.existsSync('.env')) {
    dotenv.config({ path: '.env', quiet: true, fast: true });
}

// Test reporters
const reporters: ReporterDescription[] = [
    ['list'],
    [
        'perfetto',
        {
            outputFile: path.join('test-report', 'perfetto', 'perfetto.json.gz'),
        },
    ],
    [
        'html',
        {
            open: 'never',
            outputFolder: path.join('test-report', 'html'),
        },
    ],
    [
        '@reportportal/agent-js-playwright',
        {
            apiKey: process.env['REPORTPORTAL__API_KEY'],
            endpoint: 'https://reportportal.matejhome.com/api/v2',
            project: 'my-organization.homelab',
            launch: `Homelab tests`,
        },
    ],
];

// Test projects
const projects: Project[] = [
    {
        name: 'tests',
    },
];

// Final config
const config: PlaywrightTestConfig = {
    failOnFlakyTests: true,
    forbidOnly: !!process.env['CI'],
    fullyParallel: false,
    globalSetup: path.join('playwright', 'global-setup.ts'),
    globalTeardown: path.join('playwright', 'global-teardown.ts'),
    globalTimeout: 55 * 60_000,
    outputDir: path.join('test-report', 'artifacts'),
    projects: projects,
    reporter: reporters,
    reportSlowTests: null,
    retries: 1,
    retryStrategy: 'isolated',
    testDir: path.join('projects', 'tests'),
    timeout: 2 * 60_000,
    workers: Math.ceil(os.cpus().length * 0.5),
    use: {
        actionTimeout: 2500,
        baseURL: 'https://example.com',
        contextOptions: {
            ignoreHTTPSErrors: true,
            strictSelectors: true,
        },
        headless: true,
        ignoreHTTPSErrors: true,
        locateOnlyVisible: true,
        navigationTimeout: 20_000,
        screenshot: 'off',
        trace: 'retain-on-first-failure',
        video: 'off',
        viewport: {
            height: 720,
            width: 1280,
        },
    },
};

export default defineConfig(config);
