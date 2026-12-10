import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.reportportal;
const project = 'my-organization.homelab';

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

            for (const service of [
                { name: 'UI', path: '/health' },
                { name: 'API', path: '/api/health' },
                { name: 'Jobs', path: '/jobs/health' },
                { name: 'Analyzer', path: '/analyzer' },
            ]) {
                test(`${service.name}: health`, async () => {
                    const response = await axios.get(`${instance.url}${service.path}`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                });
            }

            test('API: Get list of launches with API key', async () => {
                const response = await axios.get(`${instance.url}/api/v1/${project}/launch?page.page=1&page.size=1`, {
                    headers: {
                        Authorization: `Bearer ${getEnv(instance.url, 'API_KEY')}`,
                    },
                });
                expect(response.status, 'Response status should be successful').toStrictEqual(200);
            });

            const validUsers = [
                {
                    email: 'admin@reportportal.internal',
                    passwordEnv: 'ADMIN_PASSWORD',
                },
                {
                    email: 'matej@matejhome.com',
                    passwordEnv: 'MATEJ_PASSWORD',
                },
                {
                    email: 'homelab-test@homelab.matejhome.com',
                    passwordEnv: 'HOMELAB_TEST_PASSWORD',
                },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.email}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/#login`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('input[name="login"]').fill(user.email);
                        await page.locator('input[name="password"]').fill(getEnv(instance.url, user.passwordEnv));
                        await page.locator('form button[type="submit"]').click();
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(/https:\/\/[\w-]+\.matejhome\.com\/#organizations\/[\w-]+\/projects(?:\/[\w/-]+)?/);
                        await expect(page.locator('input[name="password"]'), 'Password input should be hidden').toBeHidden();
                    });
                });
            }

            const invalidUsers = [
                {
                    email: 'homelab-test@homelab.matejhome.com',
                },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - User ${user.email}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/#login`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('input[name="login"]').fill(user.email);
                        await page.locator('input[name="password"]').fill('incorrect-password');
                        await page.locator('form button[type="submit"]').click();
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.getByText('Email or password is incorrect').first(), 'Invalid credentials message should be visible').toBeVisible();
                        await expect(page.locator('input[name="password"]'), 'Password input should be visible').toBeVisible();
                        expect(page.url(), 'Page should still be at login').toStrictEqual(`${instance.url}/#login`);
                    });
                });
            }
        });
    }
});
