import { faker } from '@faker-js/faker';
import { lazy } from '../../utils/lazy';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createDockerSockguardTests, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv, waitForHidden } from '#/utils/utils.ts';

const app = apps.ntfy;
const uiLock = 'ntfy-ui';

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url, { type: 'apache' });
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createDockerSockguardTests(instance.url, [{ username: 'homelab-test', passwordEnv: 'HOMELAB_TEST_PASSWORD' }]);

            test('API: Health endpoint', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/v1/health`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const body = response.data as { healthy: boolean, role: string };
                    expect(body, 'Response health should equal expected value').toStrictEqual({ healthy: true, role: 'active' });
                });
            });

            test('UI: Open app', { lock: uiLock }, async ({ page }) => {
                await test.step('Open application', async () => {
                    await page.goto(instance.url);
                });

                await test.step('Validate application opened successfully', async () => {
                    await expect(page.locator('text="All notifications"').first(), 'All notifications heading should be visible').toBeVisible({ timeout: 5000 });
                });
            });

            const validUsers = [
                { username: 'matej' },
                { username: 'homelab-test' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, { lock: uiLock }, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await waitForHidden(page.locator('#splash'));
                        await page.getByRole('button', { name: 'Subscribe to topic', exact: true }).click({ noWaitAfter: true });
                        await page.locator('.MuiDialogContent-root input#topic').fill('test');
                        await expect(page.locator('.MuiDialogActions-root button:has-text("Subscribe")'), 'Subscribe button should be enabled').toBeEnabled();
                        await page.locator('.MuiDialogActions-root button:has-text("Subscribe")').click({ noWaitAfter: true });
                    });

                    await test.step('Login', async () => {
                        await page.locator('.MuiDialogContent-root input#username').fill(user.username);
                        await page.locator('.MuiDialogContent-root input#password').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await expect(page.locator('.MuiDialogActions-root button:has-text("Login")'), 'Login button should be enabled').toBeEnabled();
                        await page.locator('.MuiDialogActions-root button:has-text("Login")').click({ noWaitAfter: true, timeout: 4000 });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/test`);
                        await expect(page.locator('.MuiFormControl-root input[placeholder="Type a message here"]'), 'Message input should be visible').toBeVisible();
                    });
                });

                test(`API+UI: Send notification in homelab-publisher and view in ${user.username}`, { lock: uiLock }, async ({ page }) => {
                    const notification = faker.string.alphanumeric(30);
                    const notificationItem = page
                        .getByRole('listitem', { name: 'Notification' })
                        .filter({ hasText: notification });

                    await test.step('Open subscription', async () => {
                        await page.goto(instance.url);
                        await waitForHidden(page.locator('#splash'));
                        await page.getByRole('button', { name: 'Subscribe to topic', exact: true }).click({ noWaitAfter: true });
                        await page.locator('.MuiDialogContent-root input#topic').fill('test');
                        await expect(page.locator('.MuiDialogActions-root button:has-text("Subscribe")'), 'Subscribe button should be enabled').toBeEnabled();
                        await page.locator('.MuiDialogActions-root button:has-text("Subscribe")').click({ noWaitAfter: true });
                    });

                    await test.step('Login', async () => {
                        await page.locator('.MuiDialogContent-root input#username').fill(user.username);
                        await page.locator('.MuiDialogContent-root input#password').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await expect(page.locator('.MuiDialogActions-root button:has-text("Login")'), 'Login button should be enabled').toBeEnabled();
                        await page.locator('.MuiDialogActions-root button:has-text("Login")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(`${instance.url}/test`);
                        await expect(page.locator('.MuiFormControl-root input[placeholder="Type a message here"]'), 'Message input should be visible').toBeVisible();
                    });

                    await test.step('Send notification', async () => {
                        await expect(page.locator(`.MuiCardContent-root:has-text("${notification}")`), 'Notification should not be visible').not.toBeVisible();
                        const response = await axios.request({
                            auth: {
                                username: 'homelab-publisher',
                                password: getEnv(instance.url, 'HOMELAB_PUBLISHER_PASSWORD'),
                            },
                            data: notification,
                            maxRedirects: 0,
                            method: 'POST',
                            url: `${instance.url}/test`,
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    });

                    await test.step('Validate notification', async () => {
                        await expect(notificationItem, 'Notification should be visible').toBeVisible();
                    });

                    await test.step('Dismiss notification', async () => {
                        await notificationItem.getByRole('button', { name: 'Delete' }).click({ noWaitAfter: true });
                        await expect(notificationItem, 'Notification should not be visible').not.toBeVisible();
                    });
                });
            }

            const invalidViewerUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alpha(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidViewerUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.username()}`}`, { lock: uiLock }, async ({ page }) => {
                    const originalUrl = await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await waitForHidden(page.locator('#splash'));
                        const loginUrl = page.url();
                        await page.getByRole('button', { name: 'Subscribe to topic', exact: true }).click({ noWaitAfter: true });
                        await page.locator('.MuiDialogContent-root input#topic').fill('test');
                        await expect(page.locator('.MuiDialogActions-root button:has-text("Subscribe")'), 'Subscribe button should be enabled').toBeEnabled();
                        await page.locator('.MuiDialogActions-root button:has-text("Subscribe")').click({ noWaitAfter: true });
                        return loginUrl;
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('.MuiDialogContent-root input#username').fill(user.username());
                        await page.locator('.MuiDialogContent-root input#password').fill(user.password());
                        await expect(page.locator('.MuiDialogActions-root button:has-text("Login")'), 'Login button should be enabled').toBeEnabled();
                        await page.locator('.MuiDialogActions-root button:has-text("Login")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.locator('.MuiDialog-container'), 'Authorization dialog should contain the unauthorized user message').toContainText(`User ${user.username()} not authorized`);
                        await expect(page, 'URL should not change').toHaveURL(originalUrl);
                    });
                });
            }

            const invalidPublisherUsers2 = [
                {
                    username: () => 'homelab-test',
                    password: lazy(() => faker.string.alpha(10)),
                },
                {
                    username: lazy(() => faker.string.alpha(10)),
                    password: lazy(() => faker.string.alpha(10)),
                    random: true,
                },
            ];
            for (const user of invalidPublisherUsers2) {
                test(`API: Unsuccessful send notification - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.request({
                            auth: {
                                username: user.username(),
                                password: user.password(),
                            },
                            data: faker.string.alphanumeric(30),
                            maxRedirects: 0,
                            method: 'POST',
                            url: `${instance.url}/test`,
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });
            }
        });
    }
});
