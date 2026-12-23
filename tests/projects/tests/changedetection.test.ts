import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.changedetection;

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

            const validUsers = [
                { username: 'admin' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/login?redirect=/`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input[type="password"][name="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('form button[type="submit"]:has-text("Login")').click({ noWaitAfter: true, timeout: 5000 });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(instance.url);
                        await expect(page.locator('#new-watch-form'), 'New watch form should be visible').toBeVisible();
                        await expect(page.locator('table.watch-table td.last-checked').first(), 'Last checked table cell should be visible').toBeVisible();
                        await page.goto(`${instance.url}/settings#general`);
                        await expect(page, 'URL should point to the general settings page').toHaveURL(`${instance.url}/settings#general`);
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'admin', password: lazy(() => faker.string.alpha(10)) },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login with wrong password - User ${user.username()}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(`${instance.url}/login`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[type="password"][name="password"]').fill(user.password());
                        await page.locator('form button[type="submit"]:has-text("Login")').click({ noWaitAfter: true, timeout: 5000 });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await page.waitForSelector('.error:has-text("Incorrect password")', { timeout: 10_000 });
                        await expect(page, 'URL should not change').toHaveURL(`${instance.url}/login?redirect=/`);
                    });
                });
            }
        });
    }
});
