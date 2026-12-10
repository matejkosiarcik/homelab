import { faker } from '@faker-js/faker';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createDockerSockguardTests, createFaviconTests, createHttpToHttpsRedirectTests, createPrometheusTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.dozzle;
const agentApp = apps.dozzleagent;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url);
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            const validUsers = [
                {
                    username: 'matej',
                },
                {
                    username: 'homelab-test',
                },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/login?redirectUrl=${encodeURIComponent('/')}`);
                    });

                    await test.step('Login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username);
                        await page.locator('form input[name="password"]').fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.locator('form button[type="submit"]:has-text("Login")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await page.waitForURL(instance.url);
                        await expect(page.locator('a[href^="/container/"]').first(), 'Container link should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                {
                    username: 'homelab-test',
                },
                {
                    username: faker.string.alpha(10),
                    random: true,
                },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.username}`}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/login?redirectUrl=${encodeURIComponent('/')}`);
                    });

                    await test.step('Attempt login', async () => {
                        await page.locator('form input[name="username"]').fill(user.username);
                        await page.locator('form input[name="password"]').fill(faker.string.alpha(10));
                        await page.locator('form button[type="submit"]:has-text("Login")').click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await page.waitForSelector('.text-error:has-text("Username or password are not valid")', { timeout: 10_000 });
                        await expect(page, 'URL should point to the login page with a redirect').toHaveURL(`${instance.url}/login?redirectUrl=${encodeURIComponent('/')}`);
                    });
                });
            }
        });
    }
});

test.describe(agentApp.title, () => {
    for (const instance of agentApp.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${agentApp.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            const httpsUrl = instance.url.replace('tcp://', 'https://');

            createHttpToHttpsRedirectTests(httpsUrl);
            createProxyTests(httpsUrl);
            createApiRootTest(httpsUrl);
            createTcpTests(httpsUrl, [80, 443, 7007]);
            createFaviconTests(httpsUrl);
            createPrometheusTests(httpsUrl, {
                path: '/docker-sockguard/metrics',
                token: getEnv(httpsUrl, 'DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD'),
            });
            createDockerSockguardTests(httpsUrl, [{ username: 'status', passwordEnv: 'PROXY_STATUS_PASSWORD' }]);

            test('API: Not found file', async () => {
                const response = await axios.get(`${httpsUrl}/${faker.string.alphanumeric(10)}`);
                expect(response.status, 'Response status should be unsuccessful').toStrictEqual(404);
                expect(response.headers['content-type'], 'Response header "Content-Type" should contain expected value').toContain('text/html');
                expect(response.data, 'Response body should contain expected value').toContain('<title>Error 404 — Not Found</title>');
            });
        });
    }
});
