import { faker } from '@faker-js/faker';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createPrometheusTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.homeassistant;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url);
            createPrometheusTests(instance.url, { auth: 'bearer', path: '/api/prometheus' });
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            test('API: Prometheus metrics content', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/api/prometheus`, {
                        headers: {
                            Authorization: `Bearer ${getEnv(instance.url, 'PROMETHEUS_BEARER_TOKEN')}`,
                        },
                    });
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const content = response.data as string;
                    await test.info().attach('metrics.txt', { contentType: 'text/plain', body: content });
                    const lines = content.split('\n');
                    const metrics = [
                        'homeassistant_area_info',
                        'homeassistant_entity_available',
                        'homeassistant_last_updated_time_seconds',
                        'homeassistant_sensor_timestamp_seconds',
                        'homeassistant_state_change_created',
                        'homeassistant_state_change_total',
                        'python_info',
                    ];
                    for (const metric of metrics) {
                        expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                    }
                });
            });

            const validUsers = [
                {
                    username: 'homelab-admin',
                },
                {
                    username: 'homelab-viewer',
                },
                {
                    username: 'homelab-test',
                },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(/\/auth\/authorize(?:\?.*)?$/);
                        await page.locator('form input[name="username"]').waitFor({ timeout: 6000 });
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username);
                        await page.locator('form input[name="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.getByRole('button', { name: 'Log in', exact: true }).click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/home/overview`);
                        await expect(page.locator('home-assistant'), 'Home Assistant interface should be visible').toBeVisible();
                        await expect(page.locator('ha-sidebar'), 'Sidebar should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                {
                    username: 'homelab-test',
                },
                {
                    username: faker.string.alpha(10),
                    random: true,
                },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.username}`}`, async ({ page }) => {
                    const originalUrl = await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(/\/auth\/authorize(?:\?.*)?$/);
                        const loginUrl = page.url();
                        await page.locator('form input[name="username"]').waitFor({ timeout: 6000 });
                        return loginUrl;
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username);
                        await page.locator('form input[name="password"]').fill(faker.string.alpha(10));
                        await page.getByRole('button', { name: 'Log in', exact: true }).click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('ha-alert[alert-type="error"]:has-text("Invalid username or password")'), 'Invalid credentials message should be visible').toBeVisible();
                        await expect(page, 'URL should not change').toHaveURL(originalUrl);
                    });
                });
            }
        });
    }
});
