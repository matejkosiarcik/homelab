import { faker } from '@faker-js/faker';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createRedisPrometheusTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.dawarich;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url);
            createRedisPrometheusTests(instance.url);
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            const apiKeyVariants = [
                { title: 'valid API key', key: () => getEnv(instance.url, 'MATEJ_API_KEY'), status: 200 },
                { title: 'invalid API key', key: () => faker.string.alphanumeric(32), status: 401 },
                { title: 'missing API key', key: () => undefined, status: 401 },
            ];
            for (const variant of apiKeyVariants) {
                test(`API: List points (${variant.title})`, async () => {
                    const key = variant.key();
                    const response = await axios.get(`${instance.url}/api/v1/points`, {
                        headers: key ? { Authorization: `Bearer ${key}` } : {},
                        params: { start_at: '1970-01-01', end_at: '1970-01-02', per_page: 1 },
                    });
                    expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toBe(variant.status);
                    if (variant.status === 200) {
                        expect(Array.isArray(response.data), 'Response body should be an array of points').toBeTruthy();
                        expect(response.data, 'Response body should equal expected value').toStrictEqual([]);
                    }
                });
            }

            const validUsers = [
                {
                    email: 'matej@matejhome.com',
                },
                {
                    email: 'homelab-test@homelab.matejhome.com',
                },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.email.split('@')[0]}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(`${instance.url}/users/sign_in`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('input#user_email[type="email"]').fill(user.email);
                        await page.locator('input#user_password[type="password"]').fill(getEnv(instance.url, `${user.email.split('@')[0]}_PASSWORD`));
                        await page.locator('input[type="submit"][value="Log in"]').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/map/v2`);
                        await expect(page.locator('#maps-maplibre-container'), 'Map should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                {
                    email: 'homelab-test@homelab.matejhome.com',
                },
                {
                    email: `${faker.string.alpha(10)}@homelab.matejhome.com`,
                    random: true,
                },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.email.split('@')[0]}`}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(`${instance.url}/users/sign_in`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('input#user_email[type="email"]').fill(user.email);
                        await page.locator('input#user_password[type="password"]').fill(faker.string.alpha(10));
                        await page.locator('input[type="submit"][value="Log in"]').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('#flash-messages'), 'Flash message should contain the invalid credentials message').toContainText('Invalid email or password.');
                        await expect(page, 'URL Should not change').toHaveURL(`${instance.url}/users/sign_in`);
                    });
                });
            }

            test('API: Prometheus metrics content', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/metrics`, {
                        auth: {
                            username: 'prometheus',
                            password: getEnv(instance.url, 'PROMETHEUS_PASSWORD'),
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
                        'ruby_collector_metrics_total',
                    ];
                    for (const metric of metrics) {
                        expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                    }
                });
            });
        });
    }
});
