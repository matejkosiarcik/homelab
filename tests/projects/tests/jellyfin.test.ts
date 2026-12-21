import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createGenericPrometheusTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.jellyfin;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createHttpToHttpsRedirectTests(`${instance.url.replace('https://', 'http://')}:8096`);
            createGenericPrometheusTests(
                `${instance.url}/metrics`,
                'App',
                {
                    type: 'basic',
                    users: [
                        { username: 'prometheus' },
                        { username: 'matej' },
                        { username: 'homelab-viewer' },
                    ],
                },
                [
                    'dotnet_build_info',
                    'dotnet_contention_total',
                    'process_cpu_count',
                    'process_cpu_seconds_total',
                    'process_num_threads',
                    'prometheus_net_metric_families',
                    'system_net_http_current_requests',
                    'system_net_http_requests_failed',
                    'system_net_http_requests_started',
                    'system_runtime_cpu_usage',
                ],
            );
            createProxyTests(instance.url, { type: 'apache' });
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443, 8096]);
            createFaviconTests(instance.url);

            test('API: Health endpoint', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/health`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    expect(response.data, 'Response body should equal expected value').toStrictEqual('Healthy');
                });
            });

            const validUsers = [
                { username: 'matej' },
                { username: 'monika' },
                { username: 'homelab-admin' },
                { username: 'homelab-test' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(/\/web\/#\/login(?:\?.*)?/);
                        await page.locator('input#txtManualName').waitFor({ timeout: 8000 });
                    });

                    await test.step('Login', async () => {
                        await page.locator('input#txtManualName').fill(user.username);
                        await page.locator('input#txtManualPassword').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('button[type="submit"]').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/web/#/home`);
                        await expect(page.locator('#indexPage.homePage'), 'Home page should be visible').toBeVisible();
                        // TODO: Re-enable this after TVheadend
                        // await expect(page.locator('a[aria-label="Live TV"]')).toBeVisible();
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
                        await page.waitForURL(/\/web\/#\/login(?:\?.*)?/);
                        const loginUrl = page.url();
                        await page.locator('input#txtManualName').waitFor({ timeout: 8000 });
                        return loginUrl;
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('input#txtManualName').fill(user.username());
                        await page.locator('input#txtManualPassword').fill(user.password());
                        await page.locator('button[type="submit"]').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('.toast:has-text("Invalid username or password.")'), 'Invalid credentials message should be visible').toBeVisible();
                        await expect(page, 'URL should not change').toHaveURL(originalUrl);
                    });
                });
            }
        });
    }
});
