import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.smtp4dev;

// Smtp4dev
type Smtp4devResponse = {
    results: [
        {
            isRelayed: boolean,
            deliveredTo: string,
            id: string,
            from: string,
            to: string[],
            receivedDate: string,
            subject: string,
            attachmentCount: number,
            isUnread: boolean,
        },
    ],
    currentPage: number,
    pageCount: number,
    pageSize: number,
    rowCount: number,
    firstRowOnPage: number,
    lastRowOnPage: number,
};

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url, { type: 'apache' });
            createApiRootTest(instance.url, { title: 'Unauthenticated', status: 401 });
            createTcpTests(instance.url, [25, 80, 443]);
            createFaviconTests(instance.url);

            const validUsers = [
                { username: 'matej' },
                { username: 'homelab-viewer' },
                { username: 'homelab-test' },
            ];

            test('API: Internal admin credentials are rejected by the proxy', async () => {
                await test.step('Request the application with internal credentials', async () => {
                    const response = await axios.get(`${instance.url}/api/messages?page=1&pageSize=10`, {
                        auth: { username: 'admin', password: getEnv(instance.url, 'INTERNAL_ADMIN_PASSWORD') },
                    });
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                });
            });

            test('API: Proxy protects application endpoints', async () => {
                for (const path of ['/api/messages?page=1&pageSize=10', '/metrics']) {
                    await test.step(`Request ${path} without credentials`, async () => {
                        const response = await axios.get(`${instance.url}${path}`);
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });

                    await test.step(`Request ${path} with an incorrect password`, async () => {
                        const response = await axios.get(`${instance.url}${path}`, {
                            auth: { username: 'homelab-viewer', password: faker.string.alphanumeric(20) },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                }
            });

            test('API: Proxy authenticates metrics requests', async () => {
                for (const user of [
                    { username: 'homelab-viewer', passwordEnv: 'HOMELAB_VIEWER_PASSWORD' },
                    { username: 'prometheus', passwordEnv: 'PROXY_PROMETHEUS_PASSWORD' },
                ]) {
                    await test.step(`Request /metrics with ${user.username} credentials`, async () => {
                        const response = await axios.get(`${instance.url}/metrics`, {
                            auth: { username: user.username, password: getEnv(instance.url, user.passwordEnv) },
                        });
                        expect(response.status, 'Response status should not be unauthorized').not.toStrictEqual(401);
                        expect(response.status, 'Response status should not be forbidden').not.toStrictEqual(403);
                        expect(response.status, 'Response status should not be a server error').toBeLessThan(500);
                    });
                }
            });

            test('API: Proxy restricts non-readonly requests to administrators', async () => {
                const url = `${instance.url}/api/homelab-auth-test`;

                for (const user of ['homelab-viewer', 'homelab-test']) {
                    await test.step(`Request application with ${user} credentials`, async () => {
                        const response = await axios.post(url, '', {
                            auth: { username: user, password: getEnv(instance.url, `${user}_PASSWORD`) },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                }

                await test.step('Request application with administrator credentials', async () => {
                    const response = await axios.post(url, '', {
                        auth: { username: 'matej', password: getEnv(instance.url, 'MATEJ_PASSWORD') },
                    });
                    expect(response.status, 'Response status should not be unauthorized').not.toStrictEqual(401);
                    expect(response.status, 'Response status should not be a server error').toBeLessThan(500);
                });
            });

            test('API: Proxy protects notification negotiation', async () => {
                const url = `${instance.url}/hubs/notifications/negotiate?negotiateVersion=1`;

                await test.step('Request negotiation without credentials', async () => {
                    const response = await axios.post(url);
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                });

                await test.step('Request negotiation with viewer credentials', async () => {
                    const response = await axios.post(url, '', {
                        auth: { username: 'homelab-viewer', password: getEnv(instance.url, 'HOMELAB_VIEWER_PASSWORD') },
                    });
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    expect(response.data.connectionToken, 'Response should include a connection token').toBeTruthy();
                });
            });

            for (const user of validUsers) {
                createApiRootTest(instance.url, {
                    title: `Authenticated - User ${user.username}`,
                    headers: {
                        Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `${user.username}_PASSWORD`)}`).toString('base64')}`
                    },
                });

                test(`UI: Successful open - User ${user.username}`, async ({ page }) => {
                    await test.step('Open application', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `${user.username}_PASSWORD`)}`).toString('base64')}` });
                        await page.goto(instance.url);
                    });

                    await test.step('Validate application opened successfully', async () => {
                        await expect(page.locator('#tab-messages'), 'Messages tab should be visible').toBeVisible({ timeout: 5000 });
                    });
                });

                test(`API: Successful get messages - User ${user.username}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/api/messages?page=1&pageSize=10`, {
                            auth: {
                                username: user.username,
                                password: getEnv(instance.url, `${user.username}_PASSWORD`),
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alphanumeric(10)), apiPassword: lazy(() => faker.string.alpha(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alphanumeric(10)), apiPassword: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful app open - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    await test.step('Attempt open with invalid credentials', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username()}:${user.password()}`).toString('base64')}` });
                        try {
                            await page.goto(instance.url);
                        } catch {
                            // Ignore error
                        }
                    });

                    await test.step('Validate access is denied', async () => {
                        await expect(page.locator('#tab-messages'), 'Messages tab should not be visible').not.toBeVisible({ timeout: 5000 });
                    });
                });

                test(`API: Unsuccessful get messages with bad password - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/api/messages?page=1&pageSize=10`, {
                            auth: {
                                username: user.username(),
                                password: user.apiPassword(),
                            },
                            validateStatus: () => true,
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });

                test(`API: Unsuccessful get messages without password - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/api/messages?page=1&pageSize=10`, {
                            auth: {
                                username: user.username(),
                                password: '',
                            },
                            validateStatus: () => true,
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });
            }

            test('UI: Unsuccessful app open - No user', async ({ page }) => {
                await test.step('Attempt open without credentials', async () => {
                    try {
                        await page.goto(instance.url);
                    } catch {
                        // Ignore error
                    }
                });

                await test.step('Validate access is denied', async () => {
                    await expect(page.locator('#tab-messages'), 'Messages tab should not be visible').not.toBeVisible({ timeout: 5000 });
                });
            });

            test('API: Successful get messages', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/api/messages?page=1&pageSize=10`, {
                        auth: {
                            username: 'homelab-test',
                            password: getEnv(instance.url, 'HOMELAB_TEST_PASSWORD'),
                        },
                    });
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const data = response.data as Smtp4devResponse;
                    expect(typeof data.currentPage, 'Data currentPage type should equal expected value').toStrictEqual('number');
                    expect(typeof data.firstRowOnPage, 'Data firstRowOnPage type should equal expected value').toStrictEqual('number');
                    expect(typeof data.lastRowOnPage, 'Data lastRowOnPage type should equal expected value').toStrictEqual('number');
                    expect(typeof data.pageCount, 'Data pageCount type should equal expected value').toStrictEqual('number');
                    expect(typeof data.pageSize, 'Data pageSize type should equal expected value').toStrictEqual('number');
                    expect(typeof data.rowCount, 'Data rowCount type should equal expected value').toStrictEqual('number');
                    expect(data.results, 'Data results should be array').toBeInstanceOf(Array);
                    expect(data.currentPage, 'Data currentPage array status should equal expected value').toStrictEqual(1);
                    expect(data.lastRowOnPage, 'Data results should be array').toBeGreaterThanOrEqual(data.firstRowOnPage - 1);
                    expect(data.pageSize, 'Data pageSize array status should equal expected value').toStrictEqual(10);
                });
            });
        });
    }
});
