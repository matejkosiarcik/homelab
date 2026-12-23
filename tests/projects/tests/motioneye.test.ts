import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.motioneye;

type MotioneyeError = {
    error: string,
    prompt: boolean,
};

// TODO: Fix failing tests
test.describe.skip(app.title, () => {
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

            const validUsers = [
                { username: 'admin' },
                { username: 'homelab-stream' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful full login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username);
                        await page.locator('form input[name="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('.button:has-text("Login")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/`);
                        await expect(page.locator('img.camera'), 'Camera image should be visible').toBeVisible();
                        await expect(page.locator('.settings-top-bar .icon.settings-button'), 'Settings button should be visible').toBeVisible();
                    });
                });

                test(`UI: Successful embed open - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(`${instance.url}/picture/1/frame/`);
                        await page.waitForURL(`${instance.url}/picture/1/frame/`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username);
                        await page.locator('form input[name="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('.button:has-text("Login")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/picture/1/frame/`);
                        await expect(page.locator('.admin .icon.settings-button'), 'Admin settings button should not be visible').not.toBeVisible();
                        await expect(page.locator('img.camera'), 'Camera image should be visible').toBeVisible();
                    });
                });

                if (user.username === 'stream') {
                    test(`UI: Successful stream open - User ${user.username}`, async ({ page }) => {
                        await test.step('Open stream', async () => {
                            await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `${user.username}_PASSWORD`)}`).toString('base64')}` });
                            await page.goto(`${instance.url}/stream`, { waitUntil: 'commit' });
                        });

                        await test.step('Validate stream', async () => {
                            await expect(page.locator('body > img'), 'Camera image should be visible').toBeVisible({ timeout: 5000 });
                        });
                    });
                }
            }

            const invalidUsers = [
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful full login - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username());
                        await page.locator('form input[name="password"]').fill(user.password());
                        await page.locator('.button:has-text("Login")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await page.waitForURL(`${instance.url}/`);
                        await expect(page.locator('.login-dialog-error:has-text("Invalid credentials.")'), 'Invalid credentials message should be visible').toBeVisible();
                    });
                });

                test(`UI: Unsuccessful embed open - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(`${instance.url}/picture/1/frame/`);
                        await page.waitForURL(`${instance.url}/picture/1/frame/`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username());
                        await page.locator('form input[name="password"]').fill(user.password());
                        await page.locator('.button:has-text("Login")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await page.waitForURL(`${instance.url}/picture/1/frame/`);
                        await expect(page.locator('.login-dialog-error:has-text("Invalid credentials.")'), 'Invalid credentials message should be visible').toBeVisible();
                    });
                });

                test(`API: Unsuccessful stream open - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/stream`, {
                            auth: {
                                username: user.username(),
                                password: user.password(),
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });
            }

            test(`API: Unsuccessful stream open - No user`, async () => {
                await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/stream`);
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                });
            });

            test(`API: Unsuccessful snapshot open - No user`, async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/picture/1/current`);
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(403);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const body = response.data as MotioneyeError;
                    expect(body, 'Response body should equal expected value').toStrictEqual({ error: 'unauthorized', prompt: false });
                });
            });
        });
    }
});
