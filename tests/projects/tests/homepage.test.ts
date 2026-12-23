import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.homepage;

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
                        await page.waitForURL(`${instance.url}/auth/signin?callbackUrl=${encodeURIComponent('/')}`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('input[name="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('button[type="submit"]').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}`);
                        await expect(page.locator('ul.services-list li.service').first(), 'Service list should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'admin', password: lazy(() => faker.string.alphanumeric(10)) },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login with wrong password - User ${user.username()}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/auth/signin?callbackUrl=${encodeURIComponent('/')}`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('input[name="password"]').fill(user.password());
                        await page.locator('button[type="submit"]').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('text="Invalid password. Please try again."'), 'Invalid password message should be visible').toBeVisible();
                        await page.waitForURL(`${instance.url}/auth/signin?callbackUrl=${encodeURIComponent(instance.url + '/')}&error=CredentialsSignin`);
                        expect(page.url(), 'URL should contain expected value').toContain('error=CredentialsSignin');
                    });
                });
            }

            test('API: Get healthcheck', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/api/healthcheck`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    expect(response.data, 'Response Content should equal expected value').toStrictEqual('up');
                });
            });
        });
    }
});
