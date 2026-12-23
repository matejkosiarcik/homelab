import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps['vaultwarden'];

// TODO: Fix failing tests
test.describe.skip(app.title, () => {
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

            test.describe(instance.title, () => {
                test('API: Health endpoint', async () => {
                    const response = await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/alive`);
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                        return response;
                    });

                    await test.step('Validate response', async () => {
                        expect(response.data, 'Response datetime should match expected value').toMatch(/\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d+Z/);
                    });
                });
            });

            const validUsers = [
                { email: 'homelab-test@matejhome.com' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.email.split('@')[0]}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/#/login`);
                        await page.locator('form input[type="email"]').waitFor({ state: 'visible', timeout: 6000 });
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input[type="email"]').fill(user.email);
                        await page.locator('form button:has-text("Continue")').click({ noWaitAfter: true });
                        await page.locator('form input[type="password"]').waitFor({ state: 'visible', timeout: 2000 });
                        await page.locator('form input[type="password"]').fill(getEnv(instance.url, `${user.email.split('@')[0]}_PASSWORD`));
                        await page.locator('form button:has-text("Log in with master password")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/#/vault`);
                        await page.locator('app-vault').waitFor();
                    });
                });
            }

            const invalidUsers = [
                { email: lazy(() => `${faker.string.alpha(10)}@matejhome.com`), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.email().split('@')[0]}`}`, async ({ page }) => {
                    const originalUrl = await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/#/login`);
                        await page.locator('form input[type="email"]').waitFor({ state: 'visible', timeout: 6000 });
                        return page.url();
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[type="email"]').fill(user.email());
                        await page.locator('form button:has-text("Continue")').click({ noWaitAfter: true });
                        await page.locator('form input[type="password"]').waitFor({ state: 'visible', timeout: 2000 });
                        await page.locator('form input[type="password"]').fill(user.password());
                        await page.locator('form button:has-text("Log in with master password")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('bit-error:has-text("Invalid master password")'), 'Invalid master password message should be visible').toBeVisible();
                        await expect(page, 'URL should not change').toHaveURL(originalUrl);
                    });
                });
            }
        });
    }
});
