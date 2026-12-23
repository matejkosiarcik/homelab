import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.unificontroller;

type UnifiControllerStatusResponse = {
    meta: {
        rc: string,
        server_version: string,
        up: boolean,
        uuid: string,
    },
    data: unknown[],
};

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
            createApiRootTest(`${instance.url}:8443`, { title: 'portal' });
            createTcpTests(instance.url, [80, 443, 8080, 8443]); // port 6789 skipped
            createFaviconTests(instance.url);

            test('API: Status endpoint', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/status`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const body = response.data as UnifiControllerStatusResponse;
                    expect(body.meta.rc, 'Response body .meta.rc should equal expected value').toStrictEqual('ok');
                    expect(body.meta.up, 'Response body .meta.up should equal expected value').toStrictEqual(true);
                    expect(body.meta.uuid, 'Response body .meta.uuid should match expected value').toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/);
                    expect(body.meta.server_version, 'Response body .meta.server_version should match expected value').toMatch(/^\d+\.\d+\.\d+$/);
                    expect(body.data, 'Response body .data').toHaveLength(0);
                });
            });

            const validUsers = [
                { username: 'homelab-admin' },
                { username: 'homelab-test' },
                { username: 'homelab-viewer' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(/\/manage\/account\/login(?:\?.*)?$/);
                        await page.locator('form input[name="username"]').waitFor({ state: 'visible', timeout: 6000 });
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username);
                        await page.locator('form input[name="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('button#loginButton').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/manage/default/dashboard`, { timeout: 30_000 });
                        await expect(page.locator('[data-testid="header_usericon"]'), 'User profile icon should be visible').toBeVisible({ timeout: 20_000 });
                        await expect(page.locator('a[data-testid="navigation-dashboard"]'), 'Dashboard navigation link should be visible').toBeVisible({ timeout: 20_000 });
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alpha(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    const originalUrl = await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(/\/manage\/account\/login(?:\?.*)?$/);
                        await page.locator('form input[name="username"]').waitFor({ state: 'visible', timeout: 6000 });
                        return page.url();
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username());
                        await page.locator('form input[name="password"]').fill(user.password());
                        await page.locator('button#loginButton').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('.appInfoBox--danger:has-text("Invalid username and/or password.")'), 'Invalid credentials message should be visible').toBeVisible();
                        await expect(page, 'URL should not change').toHaveURL(originalUrl);
                    });
                });
            }
        });
    }
});
