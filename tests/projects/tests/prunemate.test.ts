import { Agent } from 'node:https';
import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createDockerSockguardTests, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.prunemate;
const agentApp = apps.prunemateAgent;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url, { type: 'nginx' });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            test('API: Health endpoint', async () => {
                const response = await axios.get(`${instance.url}/healthz`);
                expect(response.status).toBe(200);
            });

            test('API: Stats require authentication', async () => {
                const response = await axios.get(`${instance.url}/api/stats`, { validateStatus: () => true });
                expect(response.status).toBe(401);
            });

            test('API: Stats accept the API key', async () => {
                const response = await axios.get(`${instance.url}/api/stats`, {
                    headers: { 'X-API-Key': getEnv(instance.url, 'API_KEY') },
                });
                expect(response.status).toBe(200);
            });

            const validUsers = [
                { username: 'matej' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/login`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('#username').fill(user.username);
                        await page.locator('#password').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('button[type="submit"]').click();
                    });

                    await test.step('Validate successful login', async () => {
                        await expect(page.locator('body.login-page')).toHaveCount(0);
                        await expect(page.locator('body')).toContainText('PruneMate');
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'matej', password: lazy(() => faker.string.alpha(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(`${instance.url}/login`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('#username').fill(user.username());
                        await page.locator('#password').fill(user.password());
                        await page.locator('button[type="submit"]').click();
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('.flash')).toContainText('Invalid credentials');
                        await expect(page).toHaveURL(`${instance.url}/login`);
                    });
                });
            }
        });
    }
});

test.describe(agentApp.title, () => {
    for (const instance of agentApp.instances) {
        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url, { type: 'nginx' });
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443, 2376]);
            createFaviconTests(instance.url);
            createDockerSockguardTests(instance.url);

            test('Docker API requires a client certificate', async () => {
                const ca = Buffer.from(getEnv(instance.url, 'TLS_CA'), 'base64');
                const endpoint = `${instance.url}:2376/_ping`;
                const client = new Agent({
                    ca,
                    cert: Buffer.from(getEnv(instance.url, 'TLS_CERT'), 'base64'),
                    key: Buffer.from(getEnv(instance.url, 'TLS_KEY'), 'base64'),
                });
                const anonymous = new Agent({ ca });

                try {
                    const response = await axios.get(endpoint, { httpsAgent: client });
                    expect(response.data).toBe('OK');
                    await expect(axios.get(endpoint, { httpsAgent: anonymous })).rejects.toThrow();
                } finally {
                    client.destroy();
                    anonymous.destroy();
                }
            });
        });
    }
});
