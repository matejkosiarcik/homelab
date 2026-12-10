import { faker } from '@faker-js/faker';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { create404Tests, createApiRootTest, createDockerSockguardTests, createFaviconTests, createHttpToHttpsRedirectTests, createHttpsRootRedirectTest, createPrometheusTests, createProxyTests, createTcpTests, sharedMetrics } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';
import { createRunWispSession } from '../../utils/app-helpers/runwisp';

const app = apps.renovatebot;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            const runWispUrl = `${instance.url}/runwisp/`;

            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url);
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createDockerSockguardTests(instance.url, [{ username: 'viewer', passwordEnv: 'RUNWISP_VIEWER_PASSWORD' }]);
            createHttpsRootRedirectTest(instance.url, '/runwisp');
            createPrometheusTests(instance.url, { path: '/runwisp/metrics', token: getEnv(instance.url, 'RUNWISP_PROMETHEUS_PASSWORD') });
            create404Tests(instance.url, { html404: true, requireAuth: false });

            test('API: Get file-server health', async () => {
                const response = await axios.get(`${instance.url}/.health`);
                expect(response.status, 'Response status should be successful').toStrictEqual(200);
                expect(response.data, 'Response body should equal expected value').toStrictEqual('OK');
            });

            test.describe('RunWisp', () => {
                test('API: Get runwisp health', async () => {
                    const response = await test.step('Request endpoint', async () => {
                        const response = await axios.get(`${runWispUrl}/health`);
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                        return response;
                    });

                    await test.step.soft('Validate response', async () => {
                        const body = response.data as string;
                        expect(body, 'Response body should equal expected value').toStrictEqual('OK');
                    });
                });

                test('API: Validate permissions for unauthenticated access', async () => {
                    await test.step('Attempt to get list of tasks', async () => {
                        const response = await axios.get(`${runWispUrl}/api/tasks`);
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });

                    await test.step.soft('Attempt to trigger a new run', async () => {
                        const response = await axios.post(`${runWispUrl}/api/tasks/renovate/run`, {});
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });

                test('API: Validate admin permissions', async () => {
                    const session = await test.step('Login', async () => {
                        const session = await createRunWispSession(runWispUrl, getEnv(instance.url, 'RUNWISP_ADMIN_PASSWORD'));
                        expect(session.readOnly, 'Admin session read-only status should equal expected value').toStrictEqual(false);
                        return session;
                    });

                    await test.step('Validate auth', async () => {
                        const authStatus = await axios.get<{ authenticated: boolean; authRequired: boolean; readOnly: boolean }>(`${runWispUrl}/api/auth/status`, {
                            headers: { Cookie: `runwisp_jwt=${session.token}` },
                        });
                        expect(authStatus.status, 'Response status should be successful').toStrictEqual(200);
                        expect(authStatus.data.authRequired, 'Authentication enabled status should equal expected value').toStrictEqual(true);
                        expect(authStatus.data.authenticated, 'Admin session authentication status should equal expected value').toStrictEqual(true);
                        expect(authStatus.data.readOnly, 'Admin session read-only status should equal expected value').toStrictEqual(false);
                    });

                    await test.step.soft('Request server tasks', async () => {
                        const response = await axios.get(`${runWispUrl}/api/tasks`, {
                            headers: { Authorization: `Bearer ${session.token}` },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    });
                });

                test('API: Validate viewer permissions', async () => {
                    const session = await test.step('Login', async () => {
                        const session = await createRunWispSession(runWispUrl, getEnv(instance.url, 'RUNWISP_VIEWER_PASSWORD'));
                        expect(session.readOnly, 'Viewer session read-only status should equal expected value').toStrictEqual(true);
                        return session;
                    });

                    await test.step('Validate auth', async () => {
                        const authStatus = await axios.get<{ authenticated: boolean; authRequired: boolean; readOnly: boolean }>(`${runWispUrl}/api/auth/status`, {
                            headers: { Cookie: `runwisp_jwt=${session.token}` },
                        });
                        expect(authStatus.status, 'Response status should be successful').toStrictEqual(200);
                        expect(authStatus.data.authRequired, 'Authentication enabled status should equal expected value').toStrictEqual(true);
                        expect(authStatus.data.authenticated, 'Viewer session authentication status should equal expected value').toStrictEqual(true);
                        expect(authStatus.data.readOnly, 'Viewer session read-only status should equal expected value').toStrictEqual(true);
                    });

                    await test.step.soft('Request server tasks', async () => {
                        const tasks = await axios.get(`${runWispUrl}/api/tasks`, {
                            headers: { Authorization: `Bearer ${session.token}` },
                        });
                        expect(tasks.status, 'Response status should be successful').toStrictEqual(200);
                    });

                    await test.step.soft('Attempt to trigger a new run', async () => {
                        const response = await axios.post(`${runWispUrl}/api/tasks/renovate/run`, {}, {
                            headers: { Authorization: `Bearer ${session.token}` },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(403);
                    });
                });

                test('API: Prometheus metrics content', async () => {
                    const response = await test.step('Request metrics', async () => {
                        const response = await axios.get(`${runWispUrl}/metrics`, {
                            auth: {
                                username: 'prometheus',
                                password: getEnv(instance.url, 'RUNWISP_PROMETHEUS_PASSWORD'),
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                        return response;
                    });

                    await test.step('Validate response', async () => {
                        const content = response.data as string;
                        await test.info().attach('metrics.txt', { contentType: 'text/plain', body: content });
                        const lines = content.split('\n');
                        for (const metric of sharedMetrics.runWisp) {
                            expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                        }
                    });
                });

                const validUsers = [
                    {
                        username: 'admin',
                    },
                    {
                        username: 'viewer',
                    },
                ];
                for (const user of validUsers) {
                    test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                        await test.step('Open login', async () => {
                            await page.goto(runWispUrl);
                        });

                        await test.step('Login', async () => {
                            await expect(page.locator('#app-sidebar'), 'Sidebar should not be visible').not.toBeVisible();
                            await page.locator('input[name="password"]').fill(getEnv(instance.url, `RUNWISP_${user.username}_PASSWORD`));
                            await page.locator('button[type="submit"]').click({ noWaitAfter: true });
                        });

                        await test.step('Validate successful login', async () => {
                            await expect(page.locator('#app-sidebar'), 'Sidebar should be visible').toBeVisible();
                            expect(page.url(), 'URL should equal expected value').toStrictEqual(runWispUrl);
                        });
                    });
                }

                const invalidUsers = [
                    {
                        username: 'admin',
                    },
                ];
                for (const user of invalidUsers) {
                    test(`UI: Unsuccessful login with wrong password - User ${user.username}`, async ({ page }) => {
                        await test.step('Open login', async () => {
                            await page.goto(runWispUrl);
                        });

                        await test.step('Login', async () => {
                            await page.locator('input[name="password"]').fill(faker.string.alphanumeric(10));
                            await expect(page.locator('#app-sidebar'), 'Sidebar should not be visible').not.toBeVisible();
                            await expect(page.locator('text="Invalid password. Please try again."'), 'Invalid password message should not be visible').not.toBeVisible();
                            await page.locator('button[type="submit"]').click({ noWaitAfter: true });
                        });

                        await test.step('Validate unsuccessful login', async () => {
                            await expect(page.locator('text="Invalid password. Please try again."'), 'Invalid password message should be visible').toBeVisible();
                            await expect(page.locator('#app-sidebar'), 'Sidebar should not be visible').not.toBeVisible();
                            expect(page.url(), 'URL should equal expected value').toStrictEqual(runWispUrl);
                        });
                    });
                }
            });
        });
    }
});
