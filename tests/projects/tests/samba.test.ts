import { test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { create404Tests, createApiRootTest, createFaviconTests, createGenericPrometheusTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';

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
            createProxyTests(httpsUrl, { type: 'apache' });
            createApiRootTest(httpsUrl);
            createTcpTests(httpsUrl, [80, 139, 443, 445]);
            createFaviconTests(httpsUrl);
            createGenericPrometheusTests(
                `${httpsUrl}/metrics`,
                'App',
                { type: 'basic', users: [{ username: 'prometheus' }] },
                [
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
                ],
            );
            create404Tests(httpsUrl, { html404: true, requireAuth: false });

        });
    }
});
