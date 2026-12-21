import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createRedisPrometheusTests, createTcpTests } from '#/utils/tests.ts';

const app = apps.dockercache;

type DockerProxyCatalogResponse = {
    repositories: string[];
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
            createRedisPrometheusTests(instance.url);
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            test('API: Proper root', async () => {
                await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/v2`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                });
            });

            test('API: Catalog', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/v2/_catalog`);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const body = response.data as DockerProxyCatalogResponse;
                    expect(body.repositories, 'Response repositories').not.toHaveLength(0);
                });
            });

            test('UI: Open proper root', async ({ page }) => {
                await test.step('Open registry root', async () => {
                    await page.goto(`${instance.url}/v2`);
                });
            });

            test('UI: Open catalog', async ({ page }) => {
                await test.step('Open registry catalog', async () => {
                    await page.goto(`${instance.url}/v2/_catalog`);
                });
            });
        });
    }
});
