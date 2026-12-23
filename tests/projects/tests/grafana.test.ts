import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createGenericPrometheusTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.grafana;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url, { type: 'nginx' });
            createGenericPrometheusTests(
                `${instance.url}/metrics`,
                'App',
                { type: 'basic', users: [{ username: 'prometheus', passwordEnv: 'APP_PROMETHEUS_PASSWORD' }] },
                ['grafana_build_info'],
            );
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            test('API: Health endpoint', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/api/health`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const body = response.data as { database: string, version: string, commit: string }
                    expect(body.database, 'Response database should equal expected value').toStrictEqual('ok');
                    expect(body.version, 'Response version should match expected value').toMatch(/^\d+\.\d+\.\d+$/);
                    expect(body.commit, 'Response commit should match expected value').toMatch(/^[\da-f]+$/);
                });
            });

            const validUsers = [
                { username: 'matej' },
                { username: 'homelab-test' },
                { username: 'homelab-viewer' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/login`);
                        await page.locator('input[name="user"]').waitFor({ timeout: 6000 });
                    });

                    await test.step('Login', async () => {
                        await page.locator('input[name="user"]').fill(user.username);
                        await page.locator('input[name="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('button[type=submit]').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await expect(page.locator('button[aria-label="Profile"]'), 'Profile button should be visible').toBeVisible({ timeout: 6000 });
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alpha(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    const originalUrl = await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/login`);
                        const loginUrl = page.url();
                        await page.locator('input[name="user"]').waitFor({ timeout: 6000 });
                        return loginUrl;
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('input[name="user"]').fill(user.username());
                        await page.locator('input[name="password"]').fill(user.password());
                        await page.locator('button[type=submit]').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('.login-content-box:has-text("Login failed")'), 'Login failed message should be visible').toBeVisible();
                        await expect(page.locator('.login-content-box:has-text("Invalid username or password")'), 'Invalid credentials message should be visible').toBeVisible();
                        await expect(page, 'URL should not change').toHaveURL(originalUrl);
                    });
                });
            }
        });
    }
});
