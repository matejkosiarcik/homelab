import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { createApiRootTest, createFaviconTests, createGenericPrometheusTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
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
            createProxyTests(instance.url, { type: 'apache' });
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createGenericPrometheusTests(
                `${instance.url}/metrics`,
                'App',
                { type: 'basic', users: [{ username: 'prometheus', passwordEnv: 'API_KEY' }] },
                [
                    'app_version',
                    'expressjs_number_of_open_connections',
                    'monitor_cert_days_remaining',
                    'monitor_cert_is_valid',
                    'monitor_response_time_seconds',
                    'monitor_response_time',
                    'monitor_status',
                    'monitor_uptime_ratio',
                ],
            );

            const validUsers = [
                { username: 'matej' },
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
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/dashboard`);
                        await expect(page.locator('.form-container form'), 'Login form should be visible').toBeVisible();
                        await expect(page.getByRole('alert', { name: 'Incorrect username or password.' }), 'Invalid credentials message should not be visible').not.toBeVisible();
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[autocomplete="username"]').fill(user.username());
                        await page.locator('form input[type="password"]').fill(user.password());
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
