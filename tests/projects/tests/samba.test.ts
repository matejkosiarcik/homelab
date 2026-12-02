import _ from 'lodash';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createPrometheusTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';
import { faker } from '@faker-js/faker';

const app = apps.samba;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            const httpsUrl = instance.url.replace(/^smb:\/\//, 'https://');

            createHttpToHttpsRedirectTests(httpsUrl);
            createProxyTests(httpsUrl);
            createApiRootTest(httpsUrl);
            createTcpTests(httpsUrl, [80, 139, 443, 445]);
            createFaviconTests(httpsUrl);
            createPrometheusTests(httpsUrl, { auth: 'basic' });

            test('API: Reject missing file-server path', async () => {
                const response = await axios.get(`${httpsUrl}/${faker.string.alphanumeric(10)}`);
                expect(response.status, 'Response status').toStrictEqual(404);
                expect(response.headers['content-type'], 'Response content type').toContain('text/html');
                expect(response.data, 'Response body').toContain('<title>Error 404 — Not Found</title>');
            });

            test('API: Prometheus metrics content', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${httpsUrl}/metrics`, {
                        auth: {
                            username: 'prometheus',
                            password: getEnv(instance.url, 'PROMETHEUS_PASSWORD'),
                        },
                    });
                    expect(response.status, 'Response Status').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const content = response.data as string;
                    await test.info().attach('metrics.txt', { contentType: 'text/plain', body: content });
                    const lines = content.split('\n');
                    const metrics = [
                        'go_info',
                        'samba_client_count',
                        'samba_exporter_information',
                        'samba_individual_user_count',
                        'samba_locked_file_count',
                        'samba_pid_count',
                        'samba_request_time',
                        'samba_satutsd_up',
                        'samba_server_up',
                        'samba_share_count',
                        'samba_smbd_sum_cpu_usage_percentage',
                        'samba_smbd_sum_io_counter_read_bytes',
                        'samba_smbd_sum_io_counter_read_count',
                        'samba_smbd_sum_io_counter_write_bytes',
                        'samba_smbd_sum_io_counter_write_count',
                        'samba_smbd_sum_open_file_count',
                        'samba_smbd_sum_thread_count',
                        'samba_smbd_sum_virtual_memory_usage_bytes',
                        'samba_smbd_sum_virtual_memory_usage_percent',
                        'samba_smbd_unique_process_id_count',
                    ];
                    for (const metric of metrics) {
                        expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                    }
                });
            });
        });
    }
});
