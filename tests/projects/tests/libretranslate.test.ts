import { test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { createApiRootTest, createFaviconTests, createGenericPrometheusTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';

const app = apps.libretranslate;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url, { type: 'apache' });
            createApiRootTest(instance.url, { status: 401 });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createGenericPrometheusTests(
                `${instance.url}/metrics`,
                'App',
                {
                    type: 'basic',
                    users: [
                        { username: 'prometheus' },
                        { username: 'matej' },
                        { username: 'homelab-viewer' },
                    ],
                },
                [
                    'libretranslate_http_request_duration_seconds_count',
                    'libretranslate_http_request_duration_seconds_sum',
                    'libretranslate_http_requests_in_flight',
                ],
            );

            test.skip('PLACEHOLDER', () => {
                // TODO: Finish tests
            });
        });
    }
});
