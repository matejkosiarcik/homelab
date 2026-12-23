import net from 'node:net';
import { faker } from '@faker-js/faker';
import PromiseSocket from 'promise-socket';
import sharp from 'sharp';
import sharpIco from 'sharp-ico';
import { expect, test } from '#/playwright/test.ts';
import { axios } from '#/utils/axios.ts';
import { getEnv, hasEnv } from '#/utils/utils.ts';

type PrometheusBasicAuthUser = { username: string, passwordEnv?: string };
type PrometheusBasicAuth = { users: [PrometheusBasicAuthUser, ...PrometheusBasicAuthUser[]], invalidUsers?: PrometheusBasicAuthUser[] };
type PrometheusTokenAuth = { token: string, tokenPrefix?: string, invalidStatus?: number, missingStatus?: number };
type GenericPrometheusAuth =
    | ({ type: 'basic', } & PrometheusBasicAuth)
    | ({ type: 'token', } & PrometheusTokenAuth)
    | ({ type: 'basic+token', } & PrometheusBasicAuth & PrometheusTokenAuth)
    | { type: 'none' };

function restrictedPrometheusUsers(url: string): PrometheusBasicAuthUser[] {
    return ['homelab-writer', 'homelab-publisher']
        .filter((username) => hasEnv(url, `${username}_PASSWORD`))
        .map((username) => ({ username }));
}

export function createDockerSockguardTests(url: string, invalidUsers: PrometheusBasicAuthUser[] = []) {
    createMetricsComponentDeniedTests(url, 'docker-sockguard', 'Docker Sockguard');
    return createGenericPrometheusTests(
        `${url}/docker-sockguard/metrics`,
        'Docker Sockguard',
        {
            type: 'basic',
            users: [
                { username: 'prometheus', passwordEnv: 'DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD' },
                { username: 'matej' },
                ...['homelab-viewer', 'homelab-admin']
                    .filter((username) => hasEnv(url, `${username}_PASSWORD`))
                    .map((username) => ({ username })),
            ],
            invalidUsers: [...invalidUsers, ...restrictedPrometheusUsers(url)],
        },
        [
            'sockguard_build_info',
            'sockguard_http_request_duration_seconds_bucket',
            'sockguard_http_request_duration_seconds_count',
            'sockguard_http_request_duration_seconds_sum',
            'sockguard_http_requests_active',
            'sockguard_http_requests_total',
            'sockguard_listener_up',
            'sockguard_policy_version',
            'sockguard_start_time_seconds',
        ],
    );
}

export function createRunWispPrometheusTests(url: string) {
    return createGenericPrometheusTests(
        `${url}/runwisp/metrics`,
        'RunWisp',
        {
            type: 'basic',
            users: [
                { username: 'prometheus', passwordEnv: 'RUNWISP_PROMETHEUS_PASSWORD' },
                { username: 'matej' },
                ...['homelab-viewer', 'homelab-admin']
                    .filter((username) => hasEnv(url, `${username}_PASSWORD`))
                    .map((username) => ({ username })),
            ],
            invalidUsers: restrictedPrometheusUsers(url),
        },
        [
            'runwisp_build_info',
            'runwisp_daemon_cpu_percent',
            'runwisp_daemon_memory_total_bytes',
            'runwisp_daemon_memory_used_bytes',
            'runwisp_daemon_uptime_seconds',
            'runwisp_runs_total',
            'runwisp_task_active_runs',
        ],
    );
}

export function createTcpTests(url: string, _ports: number | number[], _options?: { title?: string | undefined } | undefined) {
    const options = {
        title: _options?.title ?? '',
    };
    const ports = [_ports].flat();
    return test(`TCP: Connect to ports${options.title ? ` ${options.title}` : ''}`, async () => {
        for (const port of ports) {
            await test.step.soft(`TCP: Connect to port ${port}${options.title ? ` ${options.title}` : ''}`, async () => {
                const host = url.replace(/^.*?:\/\//, '');
                const socket = new net.Socket();
                const promiseSocket = new PromiseSocket(socket);
                const timeout = setTimeout(() => socket.destroy(new Error(`TCP connection to ${host}:${port} timed out`)), 5000);
                try {
                    await promiseSocket.connect(port, host);
                    await promiseSocket.end();
                } finally {
                    clearTimeout(timeout);
                    socket.destroy();
                }
            });
        }
    });
}

export function createApiRootTest(url: string, _options?: { headers?: Record<string, string> | undefined, title?: string | undefined, status?: number | undefined } | undefined) {
    const options = {
        headers: _options?.headers ?? {},
        title: _options?.title ?? '',
        status: _options?.status ?? 200,
    };
    return [
        test(`API: Get root${options.title ? ` - ${options.title}` : ''}`, async () => {
            const response = await test.step('Request server', async () => {
                const response = await axios.get(url, { headers: options.headers });
                expect(response.status, options.status >= 200 && options.status < 300 ? 'Response status should be successful' : options.status >= 400 && options.status < 600 ? 'Response status should be unsuccessful' : 'Response status should equal expected value').toStrictEqual(options.status);
                return response;
            });

            await test.step('Validate response', async () => {
                if (options.title !== 'portal') {
                    expect(['Apache', 'nginx'], 'Response header "Server" should identify Apache or nginx').toContain(response.headers['Server'] || response.headers['server']);
                }
            });
        }),
    ];
}

export function createHttpToHttpsRedirectTests(url: string, _options?: { title?: string | undefined } | undefined) {
    const options = {
        title: _options?.title ?? '',
    };
    const port = url.match(/:(\d+)$/)?.[0] ?? '';
    const urlWithTrailingSlash = new URL(url).pathname === '/' || url.endsWith('/') ? url : `${url}/`;
    return test(`API: Redirect HTTP${port} to HTTPS${options.title ? ` - ${options.title}` : ''}`, async () => {
        await test.step.soft(`API: Redirect HTTP${port} to HTTPS (root)${options.title ? ` - ${options.title}` : ''}`, async () => {
            const response = await test.step('Request server', async () => {
                const response = await axios.get(url.replace('https://', 'http://'), { maxRedirects: 0 });
                expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                return response;
            });

            await test.step('Validate response', async () => {
                expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(url.replace('http://', 'https://').replace(/:\d+$/, ''));
            });
        });

        await test.step.soft(`API: Redirect HTTP${port} to HTTPS (root slash)${options.title ? ` - ${options.title}` : ''}`, async () => {
            const response = await test.step('Request server', async () => {
                const response = await axios.get(`${url.replace('https://', 'http://')}/`, { maxRedirects: 0 });
                expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                return response;
            });

            await test.step('Validate response', async () => {
                expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(urlWithTrailingSlash.replace('http://', 'https://').replace(/:\d+$/, ''));
            });
        });

        await test.step.soft(`API: Redirect HTTP${port} to HTTPS (random subpage)${options.title ? ` - ${options.title}` : ''}`, async () => {
            const subpage = `/${faker.string.alpha(10)}`;
            const response = await test.step('Request server', async () => {
                const response = await axios.get(`${url.replace('https://', 'http://')}${subpage}`, { maxRedirects: 0 });
                expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                return response;
            });

            await test.step('Validate response', async () => {
                expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(`${url.replace('http://', 'https://').replace(/:\d+$/, '')}${subpage}`);
            });
        });
    });
}

export function createHttpsRootRedirectTest(url: string, targetPath: string) {
    return test(`API: HTTPS redirect root to ${targetPath}`, async () => {
        const response = await test.step('Request server', async () => {
            const response = await axios.get(url, { maxRedirects: 0 });
            expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
            return response;
        });

        await test.step('Validate response', async () => {
            expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(`${url}${targetPath}`);
        });
    });
}

export function createHttpsToHttpRedirectTests(url: string) {
    return test('API: Redirect HTTPS to HTTP', async () => {
        await test.step.soft('API: Redirect HTTPS to HTTP (root)', async () => {
            const response = await test.step('Request server', async () => {
                const response = await axios.get(url.replace('http://', 'https://'), { maxRedirects: 0 });
                expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                return response;
            });

            await test.step('Validate response', async () => {
                expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(url.replace('https://', 'http://'));
            });
        });

        await test.step.soft('API: Redirect HTTPS to HTTP (root slash)', async () => {
            const response = await test.step('Request server', async () => {
                const response = await axios.get(`${url.replace('http://', 'https://')}/`, { maxRedirects: 0 });
                expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                return response;
            });

            await test.step('Validate response', async () => {
                expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(url.replace('https://', 'http://'));
            });
        });

        await test.step.soft('API: Redirect HTTPS to HTTP (random subpage)', async () => {
            const subpage = `/${faker.string.alpha(10)}`;
            const response = await test.step('Request server', async () => {
                const response = await axios.get(`${url.replace('http://', 'https://')}${subpage}`, { maxRedirects: 0 });
                expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                return response;
            });

            await test.step('Validate response', async () => {
                expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(`${url.replace('https://', 'http://')}${subpage}`);
            });
        });
    });
}

export function createFaviconTests(url: string, _options?: { headers?: Record<string, string> | undefined, title?: string | undefined } | undefined) {
    const options = {
        headers: _options?.headers ?? {},
        title: _options?.title ?? '',
    };
    return test(`API: Get favicons${options.title ? ` - ${options.title}` : ''}`, async () => {
        await test.step.soft(`API: Get favicon.ico${options.title ? ` - ${options.title}` : ''}`, async () => {
            const response = await test.step('Request server', async () => {
                const response = await axios.get(`${url}/favicon.ico`, {
                    headers: options.headers,
                    responseType: 'arraybuffer',
                });
                expect(response.status, 'Response status should be successful').toStrictEqual(200);
                return response;
            });

            await test.step('Validate response', async () => {
                const sharpIcons = sharpIco.sharpsFromIco(response.data);
                expect(sharpIcons.length, `Favicon.ico should have some decoded images`).toBeGreaterThanOrEqual(1);
                for (const el of sharpIcons.entries()) {
                    const faviconBuffer = await (async () => {
                        if ('data' in el[1]) {
                            return await sharp(el[1].data).toFormat('raw').toBuffer();
                        }
                        return el[1].toFormat('raw').toBuffer();
                    })();
                    expect(faviconBuffer.length, `Favicon.ico image ${el[0]} decoded size should be nonzero`).toBeGreaterThan(1);
                }
            });
        });
        await test.step.soft(`API: Get favicon.png${options.title ? ` - ${options.title}` : ''}`, async () => {
            const response = await test.step('Request server', async () => {
                const response = await axios.get(`${url}/favicon.png`, {
                    headers: options.headers,
                    responseType: 'arraybuffer',
                });
                expect(response.status, 'Response status should be successful').toStrictEqual(200);
                return response;
            });

            await test.step('Validate response', async () => {
                const faviconBuffer = await sharp(response.data).toFormat('raw').toBuffer();
                expect(faviconBuffer.length, 'Favicon.png decoded size should be nonzero').toBeGreaterThan(1);
            });
        });
    });
}

export function createMetricsDeniedTest(url: string) {
    return test('API: Application metrics are denied', async () => {
        for (const method of ['GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS', 'TRACE']) {
            await test.step.soft(`${method} /metrics`, async () => {
                const response = await axios.request({ url: `${url}/metrics`, method });
                if (method === 'TRACE') {
                    expect([400, 403, 405, 501], 'Response status should reject the request').toContain(response.status);
                } else {
                    expect(response.status, 'Response status should be forbidden').toStrictEqual(403);
                }
            });
        }
    });
}

export function createProxyTests(url: string, _options: { type: 'apache' | 'nginx'; redirect?: boolean | undefined; title?: string | undefined }) {
    const options = {
        type: _options.type,
        redirect: _options.redirect ?? true,
        title: _options.title ?? '',
    };
    const proxyPath = `/.${options.type}`;

    if (options.type === 'nginx') {
        createNginxPrometheusTests(url, { title: options.title });
        createNginxStatusTests(url, { title: options.title });
    } else {
        createApachePrometheusTests(url, { title: options.title });
        createApacheStatusTests(url, { title: options.title });
    }

    return test(`API: Proxy${options.title ? ` - ${options.title}` : ''}`, async () => {
        await test.step.soft(`API: Proxy root${options.title ? ` - ${options.title}` : ''}`, async () => {
            await test.step('Request server', async () => {
                const response = await axios.get(`${url}${proxyPath}`);
                expect(response.status, 'Response status should be successful').toStrictEqual(200);
            });
        });

        if (options.redirect) {
            await test.step.soft(`API: Proxy redirect to HTTPS${options.title ? ` - ${options.title}` : ''}`, async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${url.replace('https://', 'http://')}${proxyPath}`, { maxRedirects: 0 });
                    expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                    return response;
                });

                await test.step('Validate response', async () => {
                    expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(`${url.replace('http://', 'https://')}${proxyPath}`);
                });
            });
        }
    });
}

export function createApachePrometheusTests(url: string, options?: { title?: string | undefined }) {
    return createGenericPrometheusTests(
        `${url}/.apache/metrics`,
        `Apache${options?.title ? ` ${options.title}` : ''}`,
        {
            type: 'basic',
            users: [
                { username: 'prometheus', passwordEnv: 'PROXY_PROMETHEUS_PASSWORD' },
                ...(hasEnv(url, 'MATEJ_PASSWORD') ? [{ username: 'matej' }] : []),
                ...(hasEnv(url, 'HOMELAB_VIEWER_PASSWORD') ? [{ username: 'homelab-viewer' }] : []),
                ...['homelab-admin']
                    .filter((username) => hasEnv(url, `${username}_PASSWORD`))
                    .map((username) => ({ username })),
            ],
            invalidUsers: [
                { username: 'proxy-prometheus', passwordEnv: 'PROXY_PROMETHEUS_PASSWORD' },
                { username: 'proxy-status', passwordEnv: 'PROXY_PROMETHEUS_PASSWORD' },
                { username: 'status', passwordEnv: 'PROXY_PROMETHEUS_PASSWORD' },
                ...restrictedPrometheusUsers(url),
            ],
        },
        [
            'apache_accesses_total',
            'apache_connections',
            'apache_cpu_time_ms_total',
            'apache_cpuload',
            'apache_duration_ms_total',
            'apache_exporter_build_info',
            'apache_generation',
            'apache_info',
            'apache_load',
            'apache_processes',
            'apache_scoreboard',
            'apache_sent_kilobytes_total',
            'apache_up',
            'apache_uptime_seconds_total',
            'apache_version',
            'apache_workers',
        ],
    );
}

export function createApacheStatusTests(url: string, options?: { title?: string | undefined }) {
    test(`API: Apache status${options?.title ? ` - ${options.title}` : ''}`, async () => {
        const proxyStatusVariants: { title: string; auth: { username: string; password: string } | undefined; status: number }[] = [
            {
                title: 'no credentials',
                auth: undefined,
                status: 401,
            },
            {
                title: 'empty password',
                auth: {
                    username: 'prometheus',
                    password: '',
                },
                status: 401,
            },
            {
                title: 'wrong password',
                auth: {
                    username: 'prometheus',
                    password: faker.string.alphanumeric(10),
                },
                status: 401,
            },
            {
                title: 'wrong username/password',
                auth: {
                    username: faker.string.alphanumeric(10),
                    password: faker.string.alphanumeric(10),
                },
                status: 401,
            },
            {
                title: 'old username',
                auth: {
                    username: 'proxy-status',
                    password: getEnv(url, 'PROXY_PROMETHEUS_PASSWORD'),
                },
                status: 401,
            },
            {
                title: 'removed status user',
                auth: {
                    username: 'status',
                    password: getEnv(url, 'PROXY_PROMETHEUS_PASSWORD'),
                },
                status: 401,
            },
            {
                title: 'successful',
                auth: {
                    username: 'prometheus',
                    password: getEnv(url, 'PROXY_PROMETHEUS_PASSWORD'),
                },
                status: 200,
            },
        ];
        if (hasEnv(url, 'MATEJ_PASSWORD')) {
            proxyStatusVariants.push(
                { title: 'matej with wrong password', auth: { username: 'matej', password: faker.string.alphanumeric(10) }, status: 401 },
                { title: 'matej with empty password', auth: { username: 'matej', password: '' }, status: 401 },
                { title: 'matej', auth: { username: 'matej', password: getEnv(url, 'MATEJ_PASSWORD') }, status: 200 },
            );
        }
        if (hasEnv(url, 'HOMELAB_VIEWER_PASSWORD')) {
            proxyStatusVariants.push(
                { title: 'homelab-viewer with wrong password', auth: { username: 'homelab-viewer', password: faker.string.alphanumeric(10) }, status: 401 },
                { title: 'homelab-viewer with empty password', auth: { username: 'homelab-viewer', password: '' }, status: 401 },
                { title: 'homelab-viewer', auth: { username: 'homelab-viewer', password: getEnv(url, 'HOMELAB_VIEWER_PASSWORD') }, status: 200 },
            );
        }
        for (const username of ['homelab-admin']) {
            if (hasEnv(url, `${username}_PASSWORD`)) {
                proxyStatusVariants.push({ title: username, auth: { username, password: getEnv(url, `${username}_PASSWORD`) }, status: 200 });
            }
        }
        for (const { username } of restrictedPrometheusUsers(url)) {
            proxyStatusVariants.push({ title: username, auth: { username, password: getEnv(url, `${username}_PASSWORD`) }, status: 401 });
        }
        if (hasEnv(url, 'HOMELAB_TEST_PASSWORD')) {
            proxyStatusVariants.push({
                title: 'homelab-test',
                auth: { username: 'homelab-test', password: getEnv(url, 'HOMELAB_TEST_PASSWORD') },
                status: 401,
            });
        }
        for (const variant of proxyStatusVariants) {
            await test.step.soft(`API: Proxy status (${variant.title})${options?.title ? ` - ${options.title}` : ''}`, async () => {
                await test.step('Request server', async () => {
                    const response = await axios.get(`${url}/.apache/status`, { ...(variant.auth ? { auth: variant.auth } : {}) });
                    expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                });
            });
        }
    });
}

export function createNginxPrometheusTests(url: string, options?: { title?: string | undefined }) {
    return createGenericPrometheusTests(
        `${url}/.nginx/metrics`,
        `Nginx${options?.title ? ` ${options.title}` : ''}`,
        {
            type: 'basic',
            users: [
                { username: 'prometheus', passwordEnv: 'PROXY_PROMETHEUS_PASSWORD' },
                ...(hasEnv(url, 'MATEJ_PASSWORD') ? [{ username: 'matej' }] : []),
                ...(hasEnv(url, 'HOMELAB_VIEWER_PASSWORD') ? [{ username: 'homelab-viewer' }] : []),
                ...['homelab-admin']
                    .filter((username) => hasEnv(url, `${username}_PASSWORD`))
                    .map((username) => ({ username })),
            ],
            invalidUsers: restrictedPrometheusUsers(url),
        },
        [
            'nginx_connections_accepted',
            'nginx_connections_active',
            'nginx_connections_handled',
            'nginx_connections_reading',
            'nginx_connections_waiting',
            'nginx_connections_writing',
            'nginx_exporter_build_info',
            'nginx_http_requests_total',
            'nginx_up',
        ],
        { validatePathCaseVariants: true },
    );
}

export function createNginxStatusTests(url: string, options?: { title?: string | undefined }) {
    test(`API: Nginx status${options?.title ? ` - ${options.title}` : ''}`, async () => {
        const statusUrl = `${url}/.nginx/status`;
        const variants = [
            { title: 'no credentials', auth: undefined, status: 401 },
            { title: 'empty password', auth: { username: 'prometheus', password: '' }, status: 401 },
            { title: 'wrong password', auth: { username: 'prometheus', password: faker.string.alphanumeric(10) }, status: 401 },
            { title: 'wrong username/password', auth: { username: faker.string.alphanumeric(10), password: faker.string.alphanumeric(10) }, status: 401 },
            { title: 'removed status user', auth: { username: 'status', password: getEnv(url, 'PROXY_PROMETHEUS_PASSWORD') }, status: 401 },
            { title: 'successful', auth: { username: 'prometheus', password: getEnv(url, 'PROXY_PROMETHEUS_PASSWORD') }, status: 200 },
        ];
        if (hasEnv(url, 'HOMELAB_VIEWER_PASSWORD')) {
            variants.push(
                { title: 'homelab-viewer with wrong password', auth: { username: 'homelab-viewer', password: faker.string.alphanumeric(10) }, status: 401 },
                { title: 'homelab-viewer with empty password', auth: { username: 'homelab-viewer', password: '' }, status: 401 },
                { title: 'homelab-viewer', auth: { username: 'homelab-viewer', password: getEnv(url, 'HOMELAB_VIEWER_PASSWORD') }, status: 200 },
            );
        }
        for (const username of ['matej', 'homelab-admin']) {
            if (hasEnv(url, `${username}_PASSWORD`)) {
                variants.push({ title: username, auth: { username, password: getEnv(url, `${username}_PASSWORD`) }, status: 200 });
            }
        }
        for (const { username } of restrictedPrometheusUsers(url)) {
            variants.push({ title: username, auth: { username, password: getEnv(url, `${username}_PASSWORD`) }, status: 401 });
        }
        for (const variant of variants) {
            await test.step.soft(`Request ${variant.title}`, async () => {
                const response = await axios.get(statusUrl, { ...(variant.auth ? { auth: variant.auth } : {}), maxRedirects: 0 });
                expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                if (variant.status === 200) {
                    expect(response.data, 'Response body should contain nginx status').toMatch(/^Active connections: [0-9]+/m);
                }
            });
        }

        await test.step.soft('Status path is case-insensitive', async () => {
            const statusUrlUppercase = `${url}/.NGINX/STATUS`;
            expect((await axios.get(statusUrlUppercase)).status).toStrictEqual(401);
            const response = await axios.get(statusUrlUppercase, {
                auth: { username: 'prometheus', password: getEnv(url, 'PROXY_PROMETHEUS_PASSWORD') },
            });
            expect(response.status).toStrictEqual(200);
            expect(response.data).toMatch(/^Active connections: [0-9]+/m);
        });

        await test.step.soft('Request with non-readonly method', async () => {
            const response = await axios.post(statusUrl, '', { auth: { username: 'prometheus', password: getEnv(url, 'PROXY_PROMETHEUS_PASSWORD') }, maxRedirects: 0 });
            expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
        });
    });
}

export function createRedisPrometheusTests(url: string) {
    createMetricsComponentDeniedTests(url, 'redis', 'Redis');
    return createGenericPrometheusTests(
        `${url}/redis/metrics`,
        'Redis',
        {
            type: 'basic',
            users: [
                { username: 'prometheus', passwordEnv: 'REDIS_PROMETHEUS_PASSWORD' },
                { username: 'matej' },
                ...(hasEnv(url, 'HOMELAB_VIEWER_PASSWORD') ? [{ username: 'homelab-viewer' }] : []),
            ],
            invalidUsers: restrictedPrometheusUsers(url),
        },
        [
            'process_cpu_seconds_total',
            'process_max_fds',
            'process_open_fds',
            'redis_active_clients',
            'redis_async_loading',
            'redis_backup_in_progress',
            'redis_blocked_clients',
            'redis_cluster_enabled',
            'redis_commands_total',
            'redis_connected_clients',
            'redis_connections_received_total',
            'redis_db_keys',
            'redis_db_keys_expiring',
            'redis_errors_total',
            'redis_expired_keys_total',
            'redis_hz',
            'redis_instance_info',
            'redis_max_clients',
            'redis_process_id',
            'redis_pubsub_channels',
            'redis_pubsub_clients',
            'redis_pubsub_patterns',
            'redis_rdb_saves_total',
            'redis_slowlog_commands_total',
            'redis_start_time_seconds',
            'redis_total_reads_processed',
            'redis_total_watched_keys',
            'redis_total_writes_processed',
            'redis_unexpected_error_replies',
            'redis_up',
            'redis_uptime_in_seconds',
        ],
        { validatePathCaseVariants: true },
    );
}

function createMetricsComponentDeniedTests(url: string, component: string, title: string) {
    return test(`API: ${title} non-metrics paths are denied`, async () => {
        for (const path of [`/${component}`, `/${component}/`, `/${component}/other`, `/${component.toUpperCase()}/other`]) {
            await test.step.soft(`GET ${path}`, async () => {
                const response = await axios.get(`${url}${path}`, {
                    auth: { username: 'matej', password: getEnv(url, 'matej_PASSWORD') },
                    maxRedirects: 0,
                });
                expect(response.status, 'Response status should be forbidden').toStrictEqual(403);
            });
        }
    });
}

export function createGenericPrometheusTests(
    url: string,
    title: string,
    auth: GenericPrometheusAuth,
    metrics: string[],
    options: { titleSuffix?: string, validatePathCaseVariants?: boolean } = {},
) {
    return test(`API: ${title} prometheus metrics${options.titleSuffix ? ` (${options.titleSuffix})` : ''}`, async () => {
        const requestTimeout = 10_000;
        const basicAuth = auth.type === 'basic' || auth.type === 'basic+token' ? auth : undefined;
        const tokenAuth = auth.type === 'token' || auth.type === 'basic+token' ? auth : undefined;
        const users = basicAuth
            ? basicAuth.users.map((user) => ({
                username: user.username,
                passwordEnv: user.passwordEnv ?? `${user.username}_PASSWORD`,
            }))
            : [];
        const primaryUser = users[0];
        const passwordEnv = primaryUser?.passwordEnv ?? '';
        const tokenHeader = tokenAuth ? `${tokenAuth.tokenPrefix ?? ''}${tokenAuth.token}` : '';
        const basicUnauthorizedStatus = 401;
        const tokenUnauthorizedStatus = tokenAuth?.invalidStatus ?? 401;
        const missingAuthenticationStatus = tokenAuth?.missingStatus ?? tokenUnauthorizedStatus;
        const basicUsers = users;
        const invalidUsers = basicAuth
            ? [
                ...(basicAuth.invalidUsers ?? []),
                ...(hasEnv(url, 'HOMELAB_TEST_PASSWORD') && !(basicAuth.invalidUsers ?? []).some((user) => user.username === 'homelab-test')
                    ? [{ username: 'homelab-test', passwordEnv: 'HOMELAB_TEST_PASSWORD' }]
                    : []),
            ].map((user) => ({
                username: user.username,
                passwordEnv: user.passwordEnv ?? `${user.username}_PASSWORD`,
            }))
            : [];
        const validAuthVariants = [
            ...(basicAuth ? [{
                subtitle: 'basic auth',
                requestOptions: {
                    auth: {
                        username: primaryUser.username,
                        password: getEnv(url, passwordEnv),
                    },
                },
            }] : []),
            ...(tokenAuth ? [{
                subtitle: 'token auth',
                requestOptions: {
                    headers: {
                        Authorization: tokenHeader,
                    },
                },
            }] : []),
            ...(auth.type === 'none' ? [{ subtitle: 'no auth', requestOptions: {} }] : []),
        ];

        if (basicAuth || tokenAuth) {
            await test.step.soft('Validate missing authentication', async () => {
                const endpoint = new URL(url);
                const baseUrl = endpoint.origin;
                const basePath = `${endpoint.pathname}${endpoint.search}`;
                const pathVariants = options.validatePathCaseVariants
                    ? [
                        { path: basePath, subtitle: 'verbatim' },
                        { path: basePath.toLowerCase(), subtitle: 'lowercase' },
                        { path: basePath.toUpperCase(), subtitle: 'uppercase' },
                    ]
                    : [{ path: basePath, subtitle: 'verbatim' }];
                const authVariants = [
                    ...(basicAuth ? [
                        { auth: undefined, subtitle: 'missing authentication', status: missingAuthenticationStatus },
                        { auth: { username: faker.string.alphanumeric(12), password: faker.string.alphanumeric(12) }, subtitle: 'wrong credentials', status: basicUnauthorizedStatus },
                        { auth: { username: primaryUser.username, password: faker.string.alphanumeric(12) }, subtitle: 'wrong password', status: basicUnauthorizedStatus },
                        { auth: { username: primaryUser.username, password: '' }, subtitle: 'empty password', status: basicUnauthorizedStatus },
                    ] : []),
                    ...(tokenAuth ? [
                        ...(!basicAuth ? [{ auth: undefined, subtitle: 'missing authentication', status: missingAuthenticationStatus }] : []),
                        { auth: { token: faker.string.alphanumeric(12) }, subtitle: 'invalid token', status: tokenUnauthorizedStatus },
                        { auth: { token: `Bearer ${faker.string.alphanumeric(12)}` }, subtitle: 'invalid bearer token', status: tokenUnauthorizedStatus },
                        { auth: { token: faker.internet.jwt() }, subtitle: 'wrong bearer token', status: tokenUnauthorizedStatus },
                    ] : []),
                ];
                for (const pathVariant of pathVariants) {
                    for (const authVariant of authVariants) {
                        await test.step.soft(`${pathVariant.subtitle} - ${authVariant.subtitle}`, async () => {
                            const response = await axios.get(`${baseUrl}${pathVariant.path}`, {
                                timeout: requestTimeout,
                                ...(authVariant.auth && 'username' in authVariant.auth && 'password' in authVariant.auth ? {
                                    auth: {
                                        username: authVariant.auth.username,
                                        password: authVariant.auth.password,
                                    },
                                } : {}),
                                ...(authVariant.auth && 'token' in authVariant.auth ? {
                                    headers: {
                                        Authorization: `${tokenAuth?.tokenPrefix ?? ''}${authVariant.auth.token}`,
                                    },
                                } : {}),
                            });
                            expect(response.status, 'Response status should be unsuccessful').toStrictEqual(authVariant.status);
                        });
                    }
                }
            });
        }

        await test.step.soft('Validate invalid HTTP methods with valid auth', async () => {
            // TODO: Also consider CONNECT, HEAD, and OPTIONS methods
            for (const method of ['DELETE', 'INVALID', 'PATCH', 'POST', 'PUT', 'QUERY', 'SEARCH', 'TRACE', 'RANDOM']) {
                for (const authVariant of validAuthVariants) {
                    await test.step.soft(`HTTP method ${method} with ${authVariant.subtitle}`, async () => {
                        const response = await axios.request({
                            ...authVariant.requestOptions,
                            method: method === 'RANDOM' ? faker.string.alpha({ length: 10, casing: 'upper' }) : method,
                            timeout: requestTimeout,
                            url: url,
                        });
                        const knownMethods = ['DELETE', 'PATCH', 'POST', 'PUT', 'QUERY', 'SEARCH', 'TRACE'];

                        if (knownMethods.includes(method)) {
                            expect(response.status, 'Response status should be unsuccessful').toStrictEqual(405);
                        } else {
                            expect(response.status, 'Response status should be unsuccessful').toBeGreaterThanOrEqual(400);
                        }
                    });
                }
            }
        });

        await test.step.soft('Validate valid HTTP methods with valid auth', async () => {
            for (const method of ['GET']) {
                for (const authVariant of validAuthVariants) {
                    await test.step.soft(`HTTP method ${method} with ${authVariant.subtitle}`, async () => {
                        const response = await axios.request({
                            ...authVariant.requestOptions,
                            method: method,
                            timeout: requestTimeout,
                            url: url,
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    });
                }
            }
        });

        for (const user of invalidUsers) {
            await test.step.soft(`Validate rejected credentials for ${user.username}`, async () => {
                const response = await axios.get(url, {
                    timeout: requestTimeout,
                    auth: {
                        username: user.username,
                        password: getEnv(url, user.passwordEnv),
                    },
                });
                expect(response.status, 'Response status should be unsuccessful').toStrictEqual(basicUnauthorizedStatus);
            });
        }

        for (const user of basicUsers.slice(1)) {
            await test.step.soft(`Validate accepted credentials for ${user.username}`, async () => {
                const response = await axios.get(url, {
                    timeout: requestTimeout,
                    auth: {
                        username: user.username,
                        password: getEnv(url, user.passwordEnv),
                    },
                });
                expect(response.status, 'Response status should be successful').toStrictEqual(200);
            });

            for (const password of [faker.string.alphanumeric(12), '']) {
                await test.step.soft(`Validate rejected credentials for ${user.username} with ${password ? 'wrong password' : 'empty password'}`, async () => {
                    const response = await axios.get(url, {
                        timeout: requestTimeout,
                        auth: {
                            username: user.username,
                            password: password,
                        },
                    });
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(basicUnauthorizedStatus);
                });
            }
        }

        for (const authVariant of validAuthVariants) {
            await test.step.soft(`Validate metrics content with ${authVariant.subtitle}`, async () => {
                const response = await test.step('Request metrics', async () => {
                    const response = await axios.get(url, { ...authVariant.requestOptions, timeout: requestTimeout });
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step.soft('Validate response', async () => {
                    const content = response.data as string;
                    await test.info().attach('metrics.txt', { contentType: 'text/plain', body: content });
                    const lines = content.split('\n');
                    for (const metric of metrics) {
                        expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                    }
                });
            });
        }
    });
}

export function create404Tests(url: string, options: { html404: boolean, requireAuth: boolean }) {
    return test('API: Not found file', async () => {
        const requestUrl = `${url}/${faker.string.alphanumeric(10)}`;

        if (options.requireAuth) {
            await test.step.soft('Authenticated request', async () => {
                const response = await axios.get(requestUrl, {
                    auth: {
                        username: 'matej',
                        password: getEnv(url, 'MATEJ_PASSWORD'),
                    },
                });
                if (options.html404) {
                    expect(response.headers['content-type'], 'Response header "Content-Type" should contain expected value').toContain('text/html');
                    expect(response.data, 'Response body should contain expected value').toContain('<title>Error 404 — Not Found</title>');
                } else {
                    expect(response.headers['content-type'], 'Response header "Content-Type" should contain expected value').toContain('text/plain');
                    expect(response.data, 'Response body should contain expected value').toContain('404');
                }
            });

            await test.step.soft('Unauthenticated request', async () => {
                const response = await axios.get(requestUrl);
                expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                expect(response.headers['content-type'], 'Response header "Content-Type" should contain expected value').toContain('text/html');
                expect(response.data, 'Response body should contain expected value').toContain('<title>Error 401 — Unauthorized</title>');
            });

            await test.step.soft('Authenticated request - bad password', async () => {
                const response = await axios.get(requestUrl, {
                    auth: {
                        username: 'matej',
                        password: faker.string.alpha(10),
                    },
                });
                expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                expect(response.headers['content-type'], 'Response header "Content-Type" should contain expected value').toContain('text/html');
                expect(response.data, 'Response body should contain expected value').toContain('<title>Error 401 — Unauthorized</title>');
            });

            await test.step.soft('Authenticated request - bad user and password', async () => {
                const response = await axios.get(requestUrl, {
                    auth: {
                        username: faker.string.alpha(10),
                        password: faker.string.alpha(10),
                    },
                });
                expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                expect(response.headers['content-type'], 'Response header "Content-Type" should contain expected value').toContain('text/html');
                expect(response.data, 'Response body should contain expected value').toContain('<title>Error 401 — Unauthorized</title>');
            });
        } else {
            await test.step.soft('Request', async () => {
                const response = await axios.get(requestUrl);
                if (options.html404) {
                    expect(response.headers['content-type'], 'Response header "Content-Type" should contain expected value').toContain('text/html');
                    expect(response.data, 'Response body should contain expected value').toContain('<title>Error 404 — Not Found</title>');
                } else {
                    expect(response.headers['content-type'], 'Response header "Content-Type" should contain expected value').toContain('text/plain');
                    expect(response.data, 'Response body should contain expected value').toContain('404');
                }
            });
        }
    });
}
