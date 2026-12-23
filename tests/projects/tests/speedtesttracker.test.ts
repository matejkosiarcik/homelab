import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.speedtesttracker;

type SpeedtestTrackerHealthcheckResponse = {
    message: string,
};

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

            test('API: Healthcheck', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/api/healthcheck`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const body = response.data as SpeedtestTrackerHealthcheckResponse;
                    expect(body.message, 'Response Message should match expected value').toMatch(/.+/);
                });
            });

            const validUsers = [
                { email: 'matej@matejhome.com' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.email.split('@')[0]}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(`${instance.url}/admin/login`);
                        await page.locator('form input[id="form.email"][type="email"]').waitFor({ state: 'visible', timeout: 6000 });
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input[id="form.email"][type="email"]').fill(user.email);
                        await page.locator('form input[id="form.password"][type="password"]').fill(getEnv(instance.url, `${user.email.split('@')[0]}_PASSWORD`));
                        await page.locator('form button:has-text("Sign in")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/admin`);
                        await expect(page.locator('header h1:has-text("Dashboard")'), 'Dashboard heading should be visible').toBeVisible();
                        await expect(page.locator('main .fi-section-header-heading:has-text("Download")'), 'Download heading should be visible').toBeVisible();
                        await expect(page.locator('main .fi-section-header-heading:has-text("Upload")'), 'Upload heading should be visible').toBeVisible();
                        await expect(page.locator('main .fi-section-header-heading:has-text("Ping")'), 'Ping heading should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                { email: () => 'matej@matejhome.com', password: lazy(() => faker.string.alpha(10)) },
                { email: lazy(() => `${faker.string.alpha(10)}@matejhome.com`), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.email().split('@')[0]}`}`, async ({ page }) => {
                    const originalUrl = await test.step('Open login', async () => {
                        await page.goto(`${instance.url}/admin/login`);
                        await page.locator('form input[id="form.email"][type="email"]').waitFor({ state: 'visible', timeout: 6000 });
                        return page.url();
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[id="form.email"][type="email"]').fill(user.email());
                        await page.locator('form input[id="form.password"][type="password"]').fill(user.password());
                        await page.locator('form button:has-text("Sign in")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('.fi-fo-field-wrp-error-message:has-text("These credentials do not match our records.")'), 'Invalid credentials message should be visible').toBeVisible();
                        await expect(page, 'URL should not change').toHaveURL(originalUrl);
                    });
                });
            }

            test('UI: Open app', async ({ page }) => {
                await test.step('Open application', async () => {
                    await page.goto(instance.url);
                });

                await test.step('Validate login page', async () => {
                    await page.waitForURL(`${instance.url}/admin/login`);
                });
            });
        });
    }
});
