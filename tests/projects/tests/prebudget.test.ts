import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';

const app = apps.prebudget;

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

            test('API: Get healthcheck', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/.health`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    expect(response.data, 'Response body should equal expected value').toStrictEqual('OK');
                });
            });

            test('UI: Open login page', async ({ page }) => {
                await test.step('Open application', async () => {
                    await page.goto(instance.url);
                    await page.waitForURL(`${instance.url}/login`);
                });

                await test.step('login', async () => {
                    await expect(page, 'Page title should identify the login page').toHaveTitle('PreBudget | Log in');
                    await expect(page.locator('form.login-form'), 'Login form should be visible').toBeVisible();
                    await expect(page.locator('input[name="username"]'), 'Username input should be visible').toBeVisible();
                    await expect(page.locator('input[name="password"]'), 'Password input should be visible').toBeVisible();
                    await expect(page.locator('button[type="submit"]:has-text("Log in")'), 'Login button should be visible').toBeVisible();
                });

                await test.step('Validate successful login', async () => {
                    // TODO: Finish this step
                });
            });
        });
    }
});
