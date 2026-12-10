import { faker } from '@faker-js/faker';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createPrometheusTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.healthchecks;

// type Healthcheck = {
//     badge_url: string,
//     desc: string,
//     failure_kw: string,
//     filter_body: boolean,
//     filter_subject: boolean,
//     grace: number,
//     last_ping: null | string,
//     manual_resume: boolean,
//     methods: string,
//     n_pings: number,
//     name: string,
//     next_ping: null | string,
//     schedule: string,
//     slug: string,
//     start_kw: string,
//     started: boolean,
//     status: string,
//     subject_fail: string,
//     subject: string,
//     success_kw: string,
//     tags: string,
//     tz: string,
//     unique_key: string,
//     uuid: string,
// };

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url);
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createPrometheusTests(instance.url, { auth: 'bearer', path: `/projects/${getEnv(instance.url, 'PROMETHEUS_PROJECT')}/metrics`, token: getEnv(instance.url, 'API_KEY_READONLY') });
            createPrometheusTests(instance.url, { auth: 'none', path: `/projects/${getEnv(instance.url, 'PROMETHEUS_PROJECT')}/metrics/${getEnv(instance.url, 'API_KEY_READONLY')}` });

            test('API: Prometheus metrics content', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/projects/${getEnv(instance.url, 'PROMETHEUS_PROJECT')}/metrics`, {
                        headers: {
                            Authorization: `Bearer ${getEnv(instance.url, 'API_KEY_READONLY')}`,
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
                        'hc_check_grace',
                        'hc_check_paused',
                        'hc_check_started',
                        'hc_check_up',
                        'hc_checks_down_total',
                        'hc_checks_total',
                    ];
                    for (const metric of metrics) {
                        expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                    }
                });
            });

            test('API: Status endpoint', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/api/v3/status`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    expect(response.data, 'Response body should equal expected value').toStrictEqual('OK');
                });
            });

            const apiKeys = [
                {
                    title: 'full API key',
                    key: getEnv(instance.url, 'API_KEY_READWRITE'),
                    status: 200,
                },
                {
                    title: 'readonly API key',
                    key: getEnv(instance.url, 'API_KEY_READONLY'),
                    status: 200,
                },
                {
                    title: 'wrong API key',
                    key: faker.string.alpha(10),
                    status: 401,
                },
                {
                    title: 'missing API key',
                    key: undefined,
                    status: 401,
                }
            ];
            for (const variant of apiKeys) {
                test(`API: List checks (${variant.title})`, async () => {
                    const headers: Record<string, string> = {};
                    if (!!variant.key) {
                        headers['X-Api-Key'] = variant.key;
                    }
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/api/v3/checks`, { headers: headers });
                        expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                    });
                });

                test(`API: List badges (${variant.title})`, async () => {
                    const headers: Record<string, string> = {};
                    if (!!variant.key) {
                        headers['X-Api-Key'] = variant.key;
                    }
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/api/v3/badges`, { headers: headers });
                        expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                    });
                });

                test(`API: List channels (${variant.title})`, async () => {
                    test.skip(variant.title.toLowerCase().includes('readonly')); // TODO: Find the reason this fails
                    const headers: Record<string, string> = {};
                    if (!!variant.key) {
                        headers['X-Api-Key'] = variant.key;
                    }
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/api/v3/channels`, { headers: headers });
                        expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                    });
                });
            }

            const validUsers = [
                {
                    email: 'homelab-test@homelab.matejhome.com',
                },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.email.split('@')[0]}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(/\/accounts\/login\/?$/);
                    });

                    await test.step('Login', async () => {
                        await page.locator('input[name="email"]').fill(user.email);
                        await page.locator('input[name="password"]').fill(getEnv(instance.url, `${user.email.split('@')[0]}_PASSWORD`));
                        await page.locator('button[type="submit"]:has-text("Log In")').click({ noWaitAfter: true, timeout: 10_000 });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(/\/projects\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\/checks\/?$/);
                        await expect(page.locator('table#checks-table .checks-row').first(), 'Checks table row should be visible').toBeVisible();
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
                    const originalUrl = await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(/\/accounts\/login\/?$/);
                        return page.url();
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('input[name="email"]').fill(user.email);
                        await page.locator('input[name="password"]').fill(faker.string.alpha(10));
                        await page.locator('button[type="submit"]:has-text("Log In")').click({ noWaitAfter: true, timeout: 10_000 });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await page.waitForURL(/\/accounts\/login\/?$/);
                        await expect(page.locator('.text-danger:has-text("Incorrect email or password.")'), 'Invalid credentials message should be visible').toBeVisible();
                        await expect(page, 'URL should not change').toHaveURL(originalUrl);
                    });
                });
            }
        });
    }
});
