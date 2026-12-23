import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.tvheadend;

type TvheadendServerInfoResponse = {
    sw_version: string,
    api_version: number,
    name: string,
    capabilities: string[],
};

// TODO: Fix failing tests
test.describe.skip(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createHttpToHttpsRedirectTests(`${instance.url.replace('https://', 'http://')}:9981`);
            createMetricsDeniedTest(instance.url);
            createProxyTests(instance.url, { type: 'nginx' });
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443, 9981, 9982]);
            createFaviconTests(instance.url);

            test('API: Info', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/api/serverinfo`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const body = response.data as TvheadendServerInfoResponse;
                    expect(body.api_version, 'API Version').toBeGreaterThan(0);
                    expect(body.sw_version, 'SW Version should match expected value').toMatch(/.+/);
                    expect(body.name, 'Name should match expected value').toMatch(/.+/);
                    expect(body.capabilities, 'Capabilities').not.toHaveLength(0);
                });
            });

            test('UI: Open - No user', async ({ page }) => {
                await test.step('Open application', async () => {
                    await page.goto(instance.url);
                });

                await test.step('Validate login prompt is visible', async () => {
                    await page.waitForURL(`${instance.url}/extjs.html`);
                    await expect(page.locator('.x-tab-panel-header .x-tab-extra-comp:has-text("(login)")'), 'Login indicator should be visible').toBeVisible({ timeout: 10_000 });
                });
            });

            const validUsers = [
                { username: 'homelab-test' },
                { username: 'homelab-stream' },
                { username: 'homelab-viewer' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful open - User ${user.username}`, async ({ browser }) => {
                    const page = await browser.newPage({ httpCredentials: { username: user.username, password: getEnv(instance.url, `${user.username}_PASSWORD`) } });

                    await test.step('Open application', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/extjs.html`);
                        await expect(page.locator('.x-tab-panel-header .x-tab-extra-comp:has-text("(login)")'), 'Login indicator should be visible').toBeVisible({ timeout: 10_000 });
                    });

                    await test.step('Open user session', async () => {
                        await page.locator('.x-tab-panel-header .x-tab-extra-comp:has-text("(login)")').click({ noWaitAfter: true, timeout: 5000 });
                    });

                    await test.step('Validate user session is active', async () => {
                        await expect(page.locator(`.x-tab-panel-header .x-tab-strip-text:has-text("Logged in as ${user.username}")`), 'Logged-in user indicator should be visible').toBeVisible({ timeout: 10_000 });
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alpha(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful app open - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ browser }) => {
                    const page = await browser.newPage({ httpCredentials: { username: user.username(), password: user.password() } });

                    await test.step('Attempt open with invalid credentials', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/extjs.html`);
                        await expect(page.locator('.x-tab-panel-header .x-tab-extra-comp:has-text("(login)")'), 'Login indicator should be visible').toBeVisible({ timeout: 10_000 });
                        await page.locator('.x-tab-panel-header .x-tab-extra-comp:has-text("(login)")').click({ noWaitAfter: true, timeout: 5000 });
                    });

                    await test.step('Validate access is denied', async () => {
                        await expect(page.locator('body h1:has-text("403 Forbidden")'), 'Forbidden message should be visible').toBeVisible();
                    });
                });
            }
        });
    }
});
