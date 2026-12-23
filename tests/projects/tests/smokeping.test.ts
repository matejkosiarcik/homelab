import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.smokeping;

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
            createApiRootTest(instance.url, { title: 'Unauthenticated', status: 401 });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            const validUsers = [
                { username: 'matej' },
                { username: 'homelab-viewer' },
                { username: 'homelab-test' },
            ];
            for (const user of validUsers) {
                createApiRootTest(instance.url, {
                    title: `Authenticated - ${user.username}`,
                    headers: {
                        Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `${user.username}_PASSWORD`)}`).toString('base64')}`
                    },
                });

                test(`API: Successful get root - User ${user.username}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            headers: {
                                Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `${user.username}_PASSWORD`)}`).toString('base64')}`,
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    });
                });

                test(`UI: Successful open - User ${user.username}`, async ({ page }) => {
                    await test.step('Open application', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `${user.username}_PASSWORD`)}`).toString('base64')}` });
                        await page.goto(instance.url);
                    });

                    await test.step('Validate application opened successfully', async () => {
                        await expect(page, 'Page title should identify SmokePing').toHaveTitle(/SmokePing/);
                        await expect(page.locator('h1'), 'Application heading should be visible').toContainText('SmokePing');
                        await expect(page.getByRole('link', { name: 'Local network', exact: true }), 'Probe targets should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alphanumeric(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alphanumeric(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`API: Unsuccessful get root with bad password - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            auth: {
                                username: user.username(),
                                password: user.password(),
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });

                test(`API: Unsuccessful get root without password - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            auth: {
                                username: user.username(),
                                password: '',
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });

                test(`UI: Unsuccessful app open with bad password - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    await test.step('Attempt open with invalid credentials', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username()}:${user.password()}`).toString('base64')}` });
                        await page.goto(instance.url);
                    });

                    await test.step('Validate access is denied', async () => {
                        await expect(page.locator('h1'), 'Application heading should not be visible').not.toContainText('SmokePing');
                    });
                });

                test(`UI: Unsuccessful app open without password - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    await test.step('Attempt open without a password', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username()}:`).toString('base64')}` });
                        await page.goto(instance.url);
                    });

                    await test.step('Validate access is denied', async () => {
                        await expect(page.locator('h1'), 'Application heading should not be visible').not.toContainText('SmokePing');
                    });
                });
            }

            test('API: Unsuccessful get root - No user', async () => {
                await test.step('Request server', async () => {
                    const response = await axios.get(instance.url);
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                });
            });

            test('UI: Unsuccessful app open - No user', async ({ page }) => {
                await test.step('Attempt open without credentials', async () => {
                    await page.goto(instance.url);
                });

                await test.step('Validate access is denied', async () => {
                    await expect(page.locator('h1'), 'Application heading should not be visible').not.toContainText('SmokePing');
                });
            });

            test('UI: Probe graphs render', async ({ page }) => {
                await test.step('Open probe', async () => {
                    await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`homelab-test:${getEnv(instance.url, 'homelab-test_PASSWORD')}`).toString('base64')}` });
                    await page.goto(`${instance.url}/smokeping/smokeping.cgi?target=Local.Loopback`);
                });

                await test.step('Validate probe graphs', async () => {
                    await expect(page.locator('h1'), 'Probe heading should be visible').toContainText('Local probe baseline');
                    const graph = page.locator('img[src^="/smokeping/images/Local/"]').first();
                    await expect(graph, 'Latency graph should be visible').toBeVisible();
                    await expect.poll(async () => graph.evaluate((image) => (image as HTMLImageElement).naturalWidth), 'Latency graph should contain image data').toBeGreaterThan(0);
                });
            });

            test('API: Static assets', async () => {
                for (const asset of [
                    { path: '/smokeping/css/smokeping-screen.css', contentType: /^text\/css(?:;|$)/ },
                    { path: '/smokeping/js/prototype.js', contentType: /^(?:application|text)\/javascript(?:;|$)/ },
                ]) {
                    await test.step(`Request ${asset.path}`, async () => {
                        const response = await axios.get(`${instance.url}${asset.path}`, {
                            auth: {
                                username: 'homelab-test',
                                password: getEnv(instance.url, 'homelab-test_PASSWORD'),
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                        expect(response.headers['content-type'], 'Asset should have the correct content type').toMatch(asset.contentType);
                    });
                }
            });
        });
    }
});
