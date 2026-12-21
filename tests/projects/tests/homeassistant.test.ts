import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { createApiRootTest, createFaviconTests, createGenericPrometheusTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.homeassistant;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url, { type: 'apache' });
            createGenericPrometheusTests(
                `${instance.url}/api/prometheus`,
                'App',
                {
                    type: 'token',
                    token: getEnv(instance.url, 'PROMETHEUS_BEARER_TOKEN'),
                    tokenPrefix: 'Bearer ',
                },
                [
                    'homeassistant_area_info',
                    'homeassistant_entity_available',
                    'homeassistant_last_updated_time_seconds',
                    'homeassistant_sensor_timestamp_seconds',
                    'homeassistant_state_change_created',
                    'homeassistant_state_change_total',
                    'python_info',
                ],
            );
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            const validUsers = [
                { username: 'homelab-admin' },
                { username: 'homelab-viewer' },
                { username: 'homelab-test' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(/\/auth\/authorize(?:\?.*)?$/);
                        await page.locator('form input[name="username"]').waitFor({ timeout: 6000 });
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username);
                        await page.locator('form input[name="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.getByRole('button', { name: 'Log in', exact: true }).click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/dashboard-main/home`);
                        await expect(page.locator('home-assistant'), 'Home Assistant interface should be visible').toBeVisible();
                        await expect(page.locator('ha-sidebar'), 'Sidebar should be visible').toBeVisible();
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
                        await page.waitForURL(/\/auth\/authorize(?:\?.*)?$/);
                        const loginUrl = page.url();
                        await page.locator('form input[name="username"]').waitFor({ timeout: 6000 });
                        return loginUrl;
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username());
                        await page.locator('form input[name="password"]').fill(user.password());
                        await page.getByRole('button', { name: 'Log in', exact: true }).click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('ha-alert[alert-type="error"]:has-text("Invalid username or password")'), 'Invalid credentials message should be visible').toBeVisible();
                        await expect(page, 'URL should not change').toHaveURL(originalUrl);
                    });
                });
            }
        });
    }
});
