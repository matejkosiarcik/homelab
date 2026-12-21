import https from 'node:https';
import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { randomBytesFaker, getEnv } from '../../utils/utils';

const app = apps.vnc;

function requestWebSocket(url: string, authorization?: string): Promise<number> {
    return new Promise((resolve, reject) => {
        const request = https.request(`${url}/websockify`, {
            headers: {
                Connection: 'Upgrade',
                Upgrade: 'websocket',
                'Sec-WebSocket-Key': randomBytesFaker(16).toString('base64'),
                'Sec-WebSocket-Version': '13',
                ...(authorization ? { Authorization: authorization } : {}),
            },
            rejectUnauthorized: false,
        });
        request.setTimeout(5000, () => request.destroy(new Error('WebSocket request timed out')));
        request.on('response', (response) => {
            response.resume();
            resolve(response.statusCode ?? 0);
        });
        request.on('upgrade', (response, socket) => {
            socket.destroy();
            resolve(response.statusCode ?? 0);
        });
        request.on('error', reject);
        request.end();
    });
}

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
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            test('API: HTTPS redirect root to /vnc.html', async () => {
                const response = await test.step('Request server with valid credentials', async () => {
                    const response = await axios.get(instance.url, {
                        auth: { username: 'matej', password: getEnv(instance.url, 'NOVNC_MATEJ_PASSWORD') },
                        maxRedirects: 0,
                    });
                    expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                    return response;
                });

                await test.step('Validate response', async () => {
                    expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(`${instance.url}/vnc.html`);
                });
            });

            const validUsers = [
                { username: 'matej' },
            ];

            test('API: Internal admin credentials are rejected by the proxy', async () => {
                await test.step('Request the application with internal credentials', async () => {
                    const response = await axios.get(`${instance.url}/vnc_lite.html`, {
                        auth: { username: 'admin', password: getEnv(instance.url, 'INTERNAL_ADMIN_PASSWORD') },
                    });
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                });
            });

            test('API: Proxy protects noVNC endpoints', async () => {
                for (const path of ['/vnc.html', '/vnc_lite.html', '/app/ui.js', '/metrics']) {
                    await test.step(`Request ${path} without credentials`, async () => {
                        const response = await axios.get(`${instance.url}${path}`);
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                }
            });

            test('API: Proxy authenticates metrics requests', async () => {
                for (const user of [
                    { username: 'matej', passwordEnv: 'NOVNC_MATEJ_PASSWORD' },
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

            test('API: Proxy protects the WebSocket connection', async () => {
                await test.step('Request WebSocket without credentials', async () => {
                    expect(await requestWebSocket(instance.url), 'Response status should be unsuccessful').toStrictEqual(401);
                });

                await test.step('Request WebSocket with an incorrect password', async () => {
                    const auth = `Basic ${Buffer.from(`matej:${faker.string.alphanumeric(20)}`).toString('base64')}`;
                    expect(await requestWebSocket(instance.url, auth), 'Response status should be unsuccessful').toStrictEqual(401);
                });

                await test.step('Request WebSocket with valid credentials', async () => {
                    const auth = `Basic ${Buffer.from(`matej:${getEnv(instance.url, 'NOVNC_MATEJ_PASSWORD')}`).toString('base64')}`;
                    expect(await requestWebSocket(instance.url, auth), 'WebSocket upgrade should succeed').toStrictEqual(101);
                });
            });

            for (const user of validUsers) {
                createApiRootTest(instance.url, {
                    title: `Authenticated - User ${user.username}`,
                    headers: {
                        Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `NOVNC_${user.username}_PASSWORD`)}`).toString('base64')}`
                    },
                });

                test(`UI: Successful open - User ${user.username}`, async ({ page }) => {
                    await test.step('Open application', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `NOVNC_${user.username}_PASSWORD`)}`).toString('base64')}` });
                        await page.goto(instance.url);
                    });

                    await test.step('Validate application opened successfully', async () => {
                        await page.waitForURL(`${instance.url}/vnc.html`);
                        await expect(page.locator('button#noVNC_connect_button').first(), 'Connect button should be visible').toBeVisible();
                    });
                });

                test(`API: Successful root - User ${user.username}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            headers: {
                                Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `NOVNC_${user.username}_PASSWORD`)}`).toString('base64')}`,
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alphanumeric(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alphanumeric(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful app open - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    await test.step('Attempt open with invalid credentials', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username()}:${user.password()}`).toString('base64')}` });
                        await page.goto(`${instance.url}/vnc.html`);
                    });

                    await test.step('Validate access is denied', async () => {
                        await page.waitForURL(`${instance.url}/vnc.html`);
                        await expect(page.locator('button#noVNC_connect_button').first(), 'Connect button should not be visible').not.toBeVisible();
                    });
                });

                test(`API: Unsuccessful root - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            headers: {
                                Authorization: `Basic ${Buffer.from(`${user.username()}:${user.password()}`).toString('base64')}`,
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });
            }

            test('UI: Unsuccessful app open - No user', async ({ page }) => {
                await test.step('Attempt open without credentials', async () => {
                    await page.goto(`${instance.url}/vnc.html`);
                });

                await test.step('Validate access is denied', async () => {
                    await page.waitForURL(`${instance.url}/vnc.html`);
                    await expect(page.locator('button#noVNC_connect_button').first(), 'Connect button should not be visible').not.toBeVisible();
                });
            });
        });
    }
});
