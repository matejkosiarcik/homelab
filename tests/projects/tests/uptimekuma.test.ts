import { faker } from '@faker-js/faker';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createPrometheusTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.uptimekuma;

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
            createPrometheusTests(instance.url, {
                auth: 'basic',
                username: 'prometheus',
                token: getEnv(instance.url, 'API_KEY'),
            });

            test('API: Prometheus metrics content', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/metrics`, {
                        auth: {
                            username: 'prometheus',
                            password: getEnv(instance.url, 'API_KEY'),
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
                        'app_version',
                        'expressjs_number_of_open_connections',
                        'monitor_cert_days_remaining',
                        'monitor_cert_is_valid',
                        'monitor_response_time_seconds',
                        'monitor_response_time',
                        'monitor_status',
                        'monitor_uptime_ratio',
                    ];
                    for (const metric of metrics) {
                        expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                    }
                });
            });

            const validUsers = [
                {
                    username: 'matej'
                },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/dashboard`);
                        await expect(page.locator('.form-container form'), 'Login form should be visible').toBeVisible();
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input[autocomplete="username"]').fill(user.username);
                        await page.locator('form input[type="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('form button[type="submit"]:has-text("Log In")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await expect(page.locator('.form-container form'), 'Login form should not be visible').not.toBeVisible();
                        await expect(page.getByRole('heading', { name: 'Quick Stats'}), 'Quick Stats heading should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                {
                    username: faker.string.alpha(10),
                    random: true,
                },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.username}`}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/dashboard`);
                        await expect(page.locator('.form-container form'), 'Login form should be visible').toBeVisible();
                        await expect(page.getByRole('alert', { name: 'Incorrect username or password.' }), 'Invalid credentials message should not be visible').not.toBeVisible();
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[autocomplete="username"]').fill(user.username);
                        await page.locator('form input[type="password"]').fill(faker.string.alpha(10));
                        await page.locator('form button[type="submit"]:has-text("Log In")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('[role="alert"]:has-text("Incorrect username or password.")'), 'Invalid credentials message should be visible').toBeVisible();
                    });
                });
            }
        });
    }
});
