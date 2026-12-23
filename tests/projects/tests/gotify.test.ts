import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.gotify;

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

            test('API: Health endpoint', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/health`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const body = response.data as { database: string, health: string};
                    expect(body, 'Response Content should equal expected value').toStrictEqual({ database: 'green', health: 'green' });
                });
            });

            const validUsers = [
                { username: 'matej' },
                { username: 'homelab-test' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/#/login`);
                        await expect(page.locator('form#login-form'), 'Login form should be visible').toBeVisible();
                        await expect(page.getByRole('heading', { name: 'All Messages'}), 'All Messages heading should not be visible').not.toBeVisible();
                    });

                    await test.step('Login', async () => {
                        await page.locator('form#login-form input[autocomplete="username"]').fill( user.username);
                        await page.locator('form#login-form input[type="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('form#login-form button[type="submit"]:has-text("Login")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/#/`);
                        await expect(page.locator('form#login-form'), 'Login form should not be visible').not.toBeVisible();
                        await expect(page.getByRole('heading', { name: 'All Messages'}), 'All Messages heading should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alpha(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/#/login`);
                        await expect(page.locator('form#login-form'), 'Login form should be visible').toBeVisible();
                        await expect(page.locator('#notistack-snackbar:has-text("Login failed")'), 'Login failed message should not be visible').not.toBeVisible();
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form#login-form input[autocomplete="username"]').fill(user.username());
                        await page.locator('form#login-form input[type="password"]').fill(user.password());
                        await page.locator('form#login-form button[type="submit"]:has-text("Login")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('#notistack-snackbar:has-text("Login failed")'), 'Login failed message should be visible').toBeVisible();
                    });
                });
            }
        });
    }
});
