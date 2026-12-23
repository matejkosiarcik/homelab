import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps['openwebui'];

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
                { email: 'matej@matejhome.com' },
                { email: 'homelab-test@matejhome.com' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.email.split('@')[0]}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/auth?redirect=%2F`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input#email').fill(user.email);
                        await page.locator('form input#password').fill(getEnv(instance.url, `${user.email.split('@')[0]}_PASSWORD`));
                        await page.locator('form button[type="submit"]:has-text("Sign in")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/`);
                        await expect(page.locator('section[aria-label*="Notifications"] [data-content]:has-text("You\'re now logged in.")'), 'Successful login notification should be visible').toBeVisible();
                        await expect(page.locator('#chat-input'), 'Chat input should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                { email: () => 'homelab-test@matejhome.com', password: lazy(() => faker.string.alpha(10)) },
                { email: lazy(() => `${faker.string.alpha(10)}@matejhome.com`), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.email().split('@')[0]}`}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/auth?redirect=%2F`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input#email').fill(user.email());
                        await page.locator('form input#password').fill(user.password());
                        await page.locator('form button[type="submit"]:has-text("Sign in")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('section[aria-label*="Notifications"] [data-content]:has-text("The email or password provided is incorrect. Please check for typos and try logging in again.")'), 'Invalid credentials notification should be visible').toBeVisible();
                    });
                });
            }

        });
    }
});
