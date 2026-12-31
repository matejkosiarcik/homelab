import { Agent } from 'node:https';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { getEnv } from '#/utils/utils.ts';
import { createApiRootTest, createDockerSockguardTests, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';

const app = apps.prunemateAgent;

test.describe(app.title, () => {
    for (const instance of app.instances) {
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
