import fs from 'node:fs/promises';
import os from 'node:os';
import actualbudgetApi from '@actual-app/api';
import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.actualbudget;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createMetricsDeniedTest(instance.url);
            createProxyTests(instance.url, { type: 'nginx' });
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            const validUsers = [
                { username: 'admin' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url, { timeout: Math.max(test.info().project.use.navigationTimeout ?? 0, 60_000) });
                        await page.waitForURL(`${instance.url}/login`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('input[type="password"][placeholder="Password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('button[type="button"]:has-text("Sign in")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(instance.url);
                        await expect(page.locator('#root:has-text("Files")'), 'Files page should be visible').toBeVisible();
                        await expect(page.locator('button:has-text("Create new file")'), 'Create new file button should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'admin', password: lazy(() => faker.string.alpha(10)) },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login with wrong password - User ${user.username()}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url, { timeout: Math.max(test.info().project.use.navigationTimeout ?? 0, 60_000) });
                        await page.waitForURL(`${instance.url}/login`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('input[type="password"][placeholder="Password"]').fill(user.password());
                        await page.locator('button[type="button"]:has-text("Sign in")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await page.waitForSelector('text="Invalid password"', { timeout: 6000 });
                        await expect(page, 'URL should not change').toHaveURL(`${instance.url}/login`);
                    });
                });
            }

            test('API: Download budget', async () => {
                const cacheDir = await fs.mkdtemp(`${os.tmpdir()}/actualbudget-`);
                const originalConsoleLog = console.log;
                const silentConsoleLog = () => {};

                try {
                    await fs.mkdir(cacheDir, { recursive: true });
                    console.log = silentConsoleLog;

                    const accounts = await test.step('Connect to server', async () => {
                        await actualbudgetApi.init({
                            dataDir: cacheDir,
                            serverURL: instance.url,
                            password: getEnv(instance.url, 'ADMIN_PASSWORD'),
                        });
                        await actualbudgetApi.downloadBudget(getEnv(instance.url, 'SYNC_ID'), { password: getEnv(instance.url, 'ENCRYPTION_PASSWORD') });
                        await actualbudgetApi.sync();
                        return await actualbudgetApi.getAccounts();
                    });

                    await test.step('Validate server data', async () => {
                        expect(accounts, 'There should be some accounts').not.toHaveLength(0);
                        expect(accounts, 'There should be exactly 1 account').toHaveLength(1);
                        await actualbudgetApi.getTransactions(accounts[0].id, '1900-01-01', '2999-12-31');
                    });
                } finally {
                    await test.step('Close server connection', async () => {
                        await actualbudgetApi.shutdown();
                    });

                    await test.step('Cleanup data', async () => {
                        console.log = originalConsoleLog;
                        await fs.rm(cacheDir, { recursive: true, force: true });
                    });
                }
            })
        });
    }
});
