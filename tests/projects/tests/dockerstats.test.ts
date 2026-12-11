import { test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { create404Tests, createDockerSockguardTests, createFaviconTests, createGenericPrometheusTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';

const app = apps.dockerstats;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url);
            createGenericPrometheusTests(
                `${instance.url}/metrics`,
                'App',
                {
                    type: 'basic',
                    users: [
                        { username: 'prometheus' },
                        { username: 'matej' },
                        { username: 'homelab-viewer' },
                        { username: 'homelab-test' },
                    ],
                },
                [
                    'dockerstats_blockio_read_bytes',
                    'dockerstats_blockio_written_bytes',
                    'dockerstats_cpu_usage_ratio',
                    'dockerstats_memory_limit_bytes',
                    'dockerstats_memory_usage_bytes',
                    'dockerstats_memory_usage_ratio',
                    'dockerstats_memory_usage_rss_bytes',
                    'dockerstats_network_received_bytes',
                    'dockerstats_network_transmitted_bytes',
                ],
            );
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createDockerSockguardTests(instance.url, [
                { username: 'prometheus' },
                { username: 'matej' },
                { username: 'homelab-viewer', passwordEnv: 'HOMELAB_VIEWER_PASSWORD' },
                { username: 'homelab-test', passwordEnv: 'HOMELAB_TEST_PASSWORD' },
            ]);
            create404Tests(instance.url, { html404: true, requireAuth: true });

        });
    }
});
