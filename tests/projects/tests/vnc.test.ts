import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createHttpsRootRedirectTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '../../utils/utils';

const app = apps.vnc;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url);
            createApiRootTest(instance.url, { title: 'Unauthenticated', status: 401 });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createHttpsRootRedirectTest(instance.url, '/vnc.html');

            const validUsers = [
                { username: 'matej' },
            ];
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
                        await page.goto(instance.url);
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
                    await page.goto(instance.url);
                });

                await test.step('Validate access is denied', async () => {
                    await page.waitForURL(`${instance.url}/vnc.html`);
                    await expect(page.locator('button#noVNC_connect_button').first(), 'Connect button should not be visible').not.toBeVisible();
                });
            });
        });
    }
});
