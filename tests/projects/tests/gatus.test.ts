import { faker } from '@faker-js/faker';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createPrometheusTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.gatus;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url);
            createPrometheusTests(instance.url, { auth: 'basic' });
            createApiRootTest(instance.url, { title: 'Unauthenticated', status: 401 });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            const validUsers = [
                {
                    username: 'matej'
                },
                {
                    username: 'homelab-viewer',
                },
                {
                    username: 'homelab-test',
                },
            ];
            for (const user of validUsers) {
                test(`UI: Successful open - User ${user.username}`, async ({ page }) => {
                    await test.step('Open application', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `${user.username}_PASSWORD`)}`).toString('base64')}` });
                        await page.goto(instance.url);
                        try {
                            await expect(page.locator('.animate-spin'), 'Loading spinner should be visible').toBeVisible({ timeout: 4000 });
                        } catch {
                            // Ignore error
                        }
                        await expect(page.locator('.animate-spin'), 'Loading spinner should not be visible').not.toBeVisible({ timeout: 20_000 });
                    });

                    await test.step('Validate application opened successfully', async () => {
                        await expect(page.locator('#app .endpoint-group').first(), 'Endpoint group should be visible').toBeVisible();
                    });
                });

                test(`API: API Get root - User ${user.username}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            auth: {
                                username: user.username,
                                password: getEnv(instance.url, `${user.username}_PASSWORD`),
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    });
                });

                test(`API: Prometheus metrics - User ${user.username}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/metrics`, {
                            auth: {
                                username: user.username,
                                password: getEnv(instance.url, `${user.username}_PASSWORD`),
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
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
                test(`UI: Unsuccessful app open with bad password - ${user.random ? 'Random user' : `User ${user.username}`}`, async ({ page }) => {
                    await test.step('Attempt open with invalid credentials', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username}:${faker.string.alphanumeric(10)}`).toString('base64')}` });
                        await page.goto(instance.url);
                    });

                    await test.step('Validate access is denied', async () => {
                        await expect(page.locator('#app .endpoint-group').first(), 'Endpoint group should not be visible').not.toBeVisible();
                    });
                });

                test(`UI: Unsuccessful app open without password - ${user.random ? 'Random user' : `User ${user.username}`}`, async ({ page }) => {
                    await test.step('Attempt open without a password', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username}:`).toString('base64')}` });
                        await page.goto(instance.url);
                    });

                    await test.step('Validate access is denied', async () => {
                        await expect(page.locator('#app .endpoint-group').first(), 'Endpoint group should not be visible').not.toBeVisible();
                    });
                });

                test(`API: Unsuccessful API Get root - ${user.random ? 'Random user' : `User ${user.username}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            auth: {
                                username: user.username,
                                password: faker.string.alphanumeric(10),
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });
            }

            test('UI: Unsuccessful app open - No user', async ({ page }) => {
                await test.step('Attempt open without credentials', async () => {
                    await page.goto(instance.url);
                });

                await test.step('Validate access is denied', async () => {
                    await expect(page.locator('#app .endpoint-group').first(), 'Endpoint group should not be visible').not.toBeVisible();
                });
            });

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
                        'gatus_results_certificate_expiration_seconds',
                        'gatus_results_code_total',
                        'gatus_results_connected_total',
                        'gatus_results_duration_seconds',
                        'gatus_results_endpoint_success',
                        'gatus_results_total',
                        'promhttp_metric_handler_requests_in_flight',
                        'promhttp_metric_handler_requests_total',
                    ];
                    for (const metric of metrics) {
                        expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                    }
                });
            });
        });
    }
});
