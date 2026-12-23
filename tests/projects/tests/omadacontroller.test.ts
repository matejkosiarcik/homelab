import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.omadacontroller;

type OmadaControllerStatusResponse = {
    errorCode: number,
    msg: string,
    result: {
        controllerVer: string,
        controllerBasicVersion: string,
        apiVer: string,
        configured: boolean,
        type: number,
        supportApp: boolean,
        omadacId: string,
        registeredRoot: boolean,
        omadacCategory: string,
        mspMode: boolean,
    },
};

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
            createApiRootTest(instance.url);
            // createApiRootTest(`${instance.url}:8443`, { title: 'portal' });
            createTcpTests(instance.url, [80, 443, 29814, 29815, 29816]); // TODO: Add also ports 8080, 8443
            createFaviconTests(instance.url);

            test('API: Readiness endpoint', async () => {
                await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/api/info`, { maxRedirects: 0 });
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                });
            });

            test('API: Status endpoint', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/api/v2/anon/info`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const body = response.data as OmadaControllerStatusResponse;
                    expect(body.errorCode, 'Response body .errorCode should equal expected value').toStrictEqual(0);
                    expect(body.msg, 'Response body .msg should equal expected value').toStrictEqual('Success.');
                    expect(body.result.controllerBasicVersion, 'Response body .result.controllerBasicVersion should match expected value').toMatch(/\d+\.\d+\.\d+\.\d+/);
                    expect(body.result.controllerVer, 'Response body .result.controllerVer should match expected value').toMatch(/\d+\.\d+\.\d+\.\d+/);
                    expect(body.result.apiVer, 'Response body .result.apiVer should equal expected value').toStrictEqual('3');
                    expect(body.result.configured, 'Response body .result.configured should equal expected value').toStrictEqual(true);
                    expect(body.result.type, 'Response body .result.type should equal expected value').toStrictEqual(1);
                    expect(body.result.supportApp, 'Response body .result.supportApp should equal expected value').toStrictEqual(true);
                    expect(body.result.omadacId, 'Response body .result.omadacId should match expected value').toMatch(/[0-9a-f]+/);
                    expect(body.result.registeredRoot, 'Response body .result.registeredRoot should equal expected value').toStrictEqual(true);
                    expect(body.result.omadacCategory, 'Response body .result.omadacCategory should match expected value').toMatch('advanced');
                    expect(body.result.mspMode, 'Response body .result.mspMode should equal expected value').toStrictEqual(false);
                });
            });

            const validUsers = [
                { username: 'homelab-admin' },
                { username: 'homelab-viewer' },
                { username: 'homelab-test' },
            ];
            for (const user of validUsers) {
                test(`UI: Successful login - User ${user.username}`, async ({ page }) => {
                    await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/#/login`);
                        await page.getByPlaceholder('Username / TP-Link ID', { exact: true }).waitFor({ state: 'visible', timeout: 6000 });
                    });

                    await test.step('Login', async () => {
                        await page.getByPlaceholder('Username / TP-Link ID', { exact: true }).fill(user.username);
                        await page.getByPlaceholder('Password', { exact: true }).click();
                        await page.getByPlaceholder('Password', { exact: true }).fill(getEnv(instance.url, `${user.username}_PASSWORD`));
                        await page.getByText('Log in', { exact: true }).click({ noWaitAfter: true });
                    });

                    await test.step('Validate successful login', async () => {
                        await expect(page.getByText('Site List', { exact: true }), 'Site List should be visible after authentication').toBeVisible({ timeout: 15_000 });
                        await expect(page.locator('text="Home"'), 'Home link should be visible').toBeVisible();
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alpha(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`UI: Unsuccessful login - ${user.random ? 'Random user' : `User ${user.username()}`}`, async ({ page }) => {
                    const originalUrl = await test.step('Open login', async () => {
                        await page.goto(instance.url);
                        await page.waitForURL(`${instance.url}/#/login`);
                        await page.getByPlaceholder('Username / TP-Link ID', { exact: true }).waitFor({ state: 'visible', timeout: 6000 });
                        return page.url();
                    });

                    await test.step('Attempt login', async () => {
                        await page.getByPlaceholder('Username / TP-Link ID', { exact: true }).fill(user.username());
                        await page.getByPlaceholder('Password', { exact: true }).click();
                        await page.getByPlaceholder('Password', { exact: true }).fill(user.password());
                        await page.getByText('Log in', { exact: true }).click({ noWaitAfter: true });
                    });

                    await test.step('Validate unsuccessful login', async () => {
                        await expect(page.getByText(/^(Invalid username(?: or password)?\.|Invalid username\. Please try again\.|Incorrect password\.(?: Attempts left: \d+| Please try again\.)?)$/), 'Invalid credentials message should be visible').toBeVisible();
                        await expect(page, 'URL should not change').toHaveURL(originalUrl);
                    });
                });
            }
        });
    }
});
