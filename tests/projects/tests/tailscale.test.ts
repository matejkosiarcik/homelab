import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createFaviconTests, createGenericPrometheusTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.tailscale;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url, { type: 'apache' });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createGenericPrometheusTests(
                `${instance.url}/metrics`,
                'App',
                {
                    type: 'basic',
                    users: [
                        { username: 'prometheus' },
                        { username: 'matej' },
                        { username: 'homelab-viewer' },
                    ],
                },
                [
                    'tailscaled_advertised_routes',
                    'tailscaled_approved_routes',
                    'tailscaled_health_messages',
                ],
            );

            test('API: Health', async () => {
                for (const username of ['matej', 'homelab-viewer', 'homelab-test']) {
                    await test.step.soft(`Request /healthz as user ${username}`, async () => {
                        const response = await axios.get(`${instance.url}/healthz`, {
                            auth: {
                                username,
                                password: getEnv(instance.url, `${username}_PASSWORD`),
                            },
                        });
                        expect(response.status, 'Authenticated health check should succeed').toStrictEqual(200);
                    });
                }
            });

            test(`API: Unsuccessful requests without auth`, async () => {
                for (const endpoint of ['/', '/healthz', '/metrics']) {
                    await test.step.soft(`Request ${endpoint} without credentials`, async () => {
                        const response = await axios.get(`${instance.url}${endpoint}`);
                        expect(response.status, 'Unauthenticated request should be rejected').toStrictEqual(401);
                    });
                }
            });

            const invalidUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alphanumeric(24)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alphanumeric(24)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`API: Unsuccessful requests with invalid auth - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    for (const endpoint of ['/', '/healthz', '/metrics']) {
                        await test.step.soft(`Request ${endpoint} with invalid credentials`, async () => {
                            const response = await axios.get(`${instance.url}${endpoint}`, {
                                auth: { username: user.username(), password: user.password() },
                            });
                            expect(response.status, 'Invalid password should be rejected').toStrictEqual(401);
                        });
                    }
                });
            }

            for (const username of ['matej', 'homelab-viewer', 'homelab-test']) {
                test(`UI: Open web client - User ${username}`, async ({ page }) => {
                    await test.step('Open application', async () => {
                        const credentials = `${username}:${getEnv(instance.url, `${username}_PASSWORD`)}`;
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(credentials).toString('base64')}` });
                        const response = await page.goto(instance.url);
                        expect(response?.status(), 'Response status should be successful').toStrictEqual(200);
                    });

                    await test.step('Validate application opened successfully', async () => {
                        await expect(page.locator('#app-root'), 'Tailscale web client should be visible').toBeVisible();
                    });
                });
            }
        });
    }
});
