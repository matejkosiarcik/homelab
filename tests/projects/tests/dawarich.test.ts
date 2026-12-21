import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createGenericPrometheusTests, createHttpToHttpsRedirectTests, createProxyTests, createRedisPrometheusTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.dawarich;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url, { type: 'apache' });
            createRedisPrometheusTests(instance.url);
            createGenericPrometheusTests(
                `${instance.url}/metrics`,
                'App',
                {
                    type: 'basic',
                    users: [
                        { username: 'prometheus' },
                        { username: 'matej' },
                    ],
                },
                [
                    'ruby_collector_metrics_total',
                ],
            );
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            const apiKeyVariants = [
                { title: 'valid API key', key: () => getEnv(instance.url, 'MATEJ_API_KEY'), status: 200 },
                { title: 'invalid API key', key: lazy(() => faker.string.alphanumeric(32)), status: 401 },
                { title: 'missing API key', key: () => undefined, status: 401 },
            ];
            for (const variant of apiKeyVariants) {
                test(`API: List points (${variant.title})`, async () => {
                    const key = variant.key();
                    const response = await axios.get(`${instance.url}/api/v1/points`, {
                        headers: key ? { Authorization: `Bearer ${key}` } : {},
                        params: { start_at: '1970-01-01', end_at: '1970-01-02', per_page: 1 },
                    });
                    expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                    if (variant.status === 200) {
                        expect(Array.isArray(response.data), 'Response body should be an array of points').toBeTruthy();
                        expect(response.data, 'Response body should equal expected value').toStrictEqual([]);
                    }
                });
            }

            const validUsers = [
                { email: 'matej@matejhome.com' },
                { email: 'homelab-test@matejhome.com' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.email.split('@')[0]}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(`${instance.url}/users/sign_in`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('input#user_email[type="email"]').fill(user.email);
                        await page.locator('input#user_password[type="password"]').fill(getEnv(instance.url, `${user.email.split('@')[0]}_PASSWORD`));
                        await page.locator('input[type="submit"][value="Log in"]').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/map/v2`);
                        await expect(page.locator('#maps-maplibre-container'), 'Map should be visible').toBeVisible();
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
                        await page.goto(`${instance.url}/users/sign_in`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('input#user_email[type="email"]').fill(user.email());
                        await page.locator('input#user_password[type="password"]').fill(user.password());
                        await page.locator('input[type="submit"][value="Log in"]').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('#flash-messages'), 'Flash message should contain the invalid credentials message').toContainText('Invalid email or password.');
                        await expect(page, 'URL Should not change').toHaveURL(`${instance.url}/users/sign_in`);
                    });
                });
            }

        });
    }
});
