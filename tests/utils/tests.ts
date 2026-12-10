import net from 'node:net';
import { faker } from '@faker-js/faker';
import PromiseSocket from 'promise-socket';
import sharp from 'sharp';
import sharpIco from 'sharp-ico';
import { expect, test } from '#/playwright/test.ts';
import { axios } from '#/utils/axios.ts';
import { getEnv } from '#/utils/utils.ts';

export const sharedMetrics = {
    dockerSockguard: [
        'sockguard_build_info',
        'sockguard_http_request_duration_seconds_bucket',
        'sockguard_http_request_duration_seconds_count',
        'sockguard_http_request_duration_seconds_sum',
        'sockguard_http_requests_active',
        'sockguard_http_requests_total',
        'sockguard_listener_up',
        'sockguard_policy_version',
        'sockguard_start_time_seconds',
    ] as const,
    runWisp: [
        'runwisp_build_info',
        'runwisp_daemon_cpu_percent',
        'runwisp_daemon_memory_total_bytes',
        'runwisp_daemon_memory_used_bytes',
        'runwisp_daemon_uptime_seconds',
        'runwisp_runs_total',
        'runwisp_task_active_runs',
    ] as const,
    redis: [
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
    ] as const,
};

export function createDockerSockguardTests(url: string, invalidUsers: { username: string, passwordEnv: string }[]) {
    return test('API: Docker Sockguard metrics', async () => {
        for (const user of invalidUsers) {
            await test.step.soft(`API: Docker Sockguard metrics - invalid user ${user.username}`, async () => {
                const response = await axios.get(`${url}/docker-sockguard/metrics`, {
                    auth: {
                        username: user.username,
                        password: getEnv(url, user.passwordEnv),
                    },
                });
                expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
            });
        }

        await test.step.soft(`API: Docker Sockguard metrics - invalid random user`, async () => {
            const response = await axios.get(`${url}/docker-sockguard/metrics`, {
                auth: {
                    username: faker.string.alpha(10),
                    password: faker.string.alpha(10),
                },
            });
            expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
        });

        await test.step.soft('API: Docker Sockguard metrics - missing authentication', async () => {
            const response = await axios.get(`${url}/docker-sockguard/metrics`);
            expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
        });

        await test.step.soft('API: Docker Sockguard Prometheus metrics content', async () => {
            const response = await test.step('Request server', async () => {
                const response = await axios.get(`${url}/docker-sockguard/metrics`, {
                    auth: {
                        username: 'prometheus',
                        password: getEnv(url, 'DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD'),
                    },
                    timeout: 15_000,
                });
                expect(response.status, 'Response status should be successful').toStrictEqual(200);
                return response;
            });

            await test.step('Validate response', async () => {
                const content = response.data as string;
                await test.info().attach('docker-sockguard-metrics.txt', { contentType: 'text/plain', body: content });
                const lines = content.split('\n');
                for (const metric of sharedMetrics.dockerSockguard) {
                    expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                }
            });
        });
    });
}

export function createTcpTests(url: string, _ports: number | number[], _options?: { title?: string | undefined } | undefined) {
    const options = {
        title: _options?.title ?? '',
    };
    const ports = [_ports].flat();
    return test(`TCP: Connect to ports${options.title ? ` ${options.title}` : ''}`, async () => {
        test.setTimeout(test.info().timeout * Math.max(ports.length, 1));
        for (const port of ports) {
            await test.step.soft(`TCP: Connect to port ${port}${options.title ? ` ${options.title}` : ''}`, async () => {
                const host = url.replace(/^.*?:\/\//, '');
                const socket = new net.Socket();
                const promiseSocket = new PromiseSocket(socket);
                await promiseSocket.connect(port, host);
                await promiseSocket.end();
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
                    expect(response.headers['Server'] || response.headers['server'], 'Response header "Server" should equal expected value').toStrictEqual('Apache');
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

export function createProxyTests(url: string, _options?: { redirect?: boolean | undefined; title?: string | undefined } | undefined) {
    const options = {
        redirect: _options?.redirect ?? true,
        title: _options?.title ?? '',
    };

    return test(`API: Proxy${options.title ? ` - ${options.title}` : ''}`, async () => {
        await test.step.soft(`API: Proxy root${options.title ? ` - ${options.title}` : ''}`, async () => {
            await test.step('Request server', async () => {
                const response = await axios.get(`${url}/.apache`);
                expect(response.status, 'Response status should be successful').toStrictEqual(200);
            });
        });

        if (options.redirect) {
            await test.step.soft(`API: Proxy redirect to HTTPS${options.title ? ` - ${options.title}` : ''}`, async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${url.replace('https://', 'http://')}/.apache`, { maxRedirects: 0 });
                    expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                    return response;
                });

                await test.step('Validate response', async () => {
                    expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(`${url.replace('http://', 'https://')}/.apache`);
                });
            });
        }

        const proxyStatusVariants = [
            {
                title: 'no credentials',
                auth: undefined as unknown as { username: string, password: string },
                status: 401,
            },
            {
                title: 'empty password',
                auth: {
                    username: 'status',
                    password: '',
                },
                status: 401,
            },
            {
                title: 'wrong password',
                auth: {
                    username: 'status',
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
                    password: getEnv(url, 'PROXY_STATUS_PASSWORD'),
                },
                status: 401,
            },
            {
                title: 'successful',
                auth: {
                    username: 'status',
                    password: getEnv(url, 'PROXY_STATUS_PASSWORD'),
                },
                status: 200,
            },
        ];
        for (const variant of proxyStatusVariants) {
            await test.step.soft(`API: Proxy status (${variant.title})${options.title ? ` - ${options.title}` : ''}`, async () => {
                await test.step('Request server', async () => {
                    const response = await axios.get(`${url}/.apache/status`, { auth: variant.auth });
                    expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                });
            });
        }

        const proxyPrometheusVariants = [
            {
                title: 'no credentials',
                auth: undefined as unknown as { username: string, password: string },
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
                    username: 'proxy-prometheus',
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
        for (const variant of proxyPrometheusVariants) {
            await test.step.soft(`API: Proxy prometheus metrics (${variant.title})${options.title ? ` - ${options.title}` : ''}`, async () => {
                await test.step('Request server', async () => {
                    const response = await axios.get(`${url}/.apache/metrics`, { auth: variant.auth });
                    expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                });
            });
        }

        await test.step.soft(`API: Proxy prometheus metrics content${options.title ? ` - ${options.title}` : ''}`, async () => {
            const response = await test.step('Request server', async () => {
                const response = await axios.get(`${url}/.apache/metrics`, {
                    auth: {
                        username: 'prometheus',
                        password: getEnv(url, 'PROXY_PROMETHEUS_PASSWORD'),
                    },
                });
                expect(response.status, 'Response status should be successful').toStrictEqual(200);
                return response;
            });

            await test.step('Validate response', async () => {
                const content = response.data as string;
                await test.info().attach('metrics.txt', { contentType: 'text/plain', body: content });
                const lines = content.split('\n');
                const metrics = [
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
                ];
                for (const metric of metrics) {
                    expect(lines.find((el) => el.startsWith(metric)), `Metric ${metric} should be present`).toBeDefined();
                }
            });
        });
    });
}

export function createPrometheusTests(url: string, _options: { auth?: 'none' | 'basic' | 'bearer' | undefined; path?: string | string[] | undefined; username?: string | undefined; token?: string | string[] } = {}) {
    const options = {
        auth: _options.auth ?? 'basic',
        path: _options.path ? [_options.path].flat() : ['/metrics'],
        username: _options.username ?? 'prometheus',
        passwordsOrTokens: _options.token ? [_options.token].flat() : [],
    };

    return test(`API: Prometheus metrics with ${options.auth} auth`, async () => {
        test.setTimeout(test.info().timeout * Math.max(options.path.length * (options.passwordsOrTokens.length + 3), 1));
        switch (options.auth) {
            case 'basic': {
                if (options.passwordsOrTokens.length === 0) {
                    options.passwordsOrTokens.push(getEnv(url, `${options.username}_PASSWORD`));
                }
                const prometheusVariants = [
                    {
                        title: 'no credentials',
                        auth: undefined as unknown as { username: string, password: string },
                        status: 401,
                    },
                    {
                        title: 'wrong username and password',
                        auth: {
                            username: faker.string.alphanumeric(10),
                            password: faker.string.alphanumeric(10),
                        },
                        status: 401,
                    },
                    {
                        title: 'wrong password',
                        auth: {
                            username: options.username,
                            password: faker.string.alphanumeric(10),
                        },
                        status: 401,
                    },
                    ...options.passwordsOrTokens.map((password, index) => ({
                        title: options.passwordsOrTokens.length === 1 ? 'successful' : `successful ${index + 1}`,
                        auth: {
                            username: options.username,
                            password: password,
                        },
                        status: 200,
                    })),
                ];
                for (const [index, path] of options.path.entries()) {
                    for (const variant of prometheusVariants) {
                        await test.step.soft(`API: Prometheus metrics with Basic auth (${variant.title})${options.path.length > 1 ? ` path-${index + 1}` : ''}`, async () => {
                            await test.step('Request server', async () => {
                                const response = await axios.get(`${url}${path}`, { auth: variant.auth, timeout: 10_000 });
                                expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                            });
                        });
                    }
                }
                break;
            }
            case 'bearer': {
                if (options.passwordsOrTokens.length === 0) {
                    options.passwordsOrTokens.push(getEnv(url, 'PROMETHEUS_BEARER_TOKEN'));
                }
                const prometheusVariants = [
                    {
                        title: 'no credentials',
                        auth: undefined as unknown as string,
                        status: url.includes('minio') ? 403 : 401,
                    },
                    {
                        title: 'wrong token',
                        auth: faker.internet.jwt(),
                        status: url.includes('minio') ? 403 : url.includes('healthchecks') ? 400 : 401,
                    },
                    ...options.passwordsOrTokens.map((token, index) => ({
                        title: options.passwordsOrTokens.length === 1 ? 'successful' : `successful ${index + 1}`,
                        auth: token,
                        status: 200,
                    })),
                ];
                for (const [index, path] of options.path.entries()) {
                    for (const variant of prometheusVariants) {
                        await test.step.soft(`API: Prometheus metrics with Bearer auth (${variant.title})${options.path.length > 1 ? ` path-${index + 1}` : ''}`, async () => {
                            const headers: Record<string, string> = {};
                            if (variant.auth) {
                                headers['Authorization'] = `Bearer ${variant.auth}`;
                            }

                            await test.step('Request server', async () => {
                                const response = await axios.get(`${url}${path}`, { headers: headers });
                                expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                            });
                        });
                    }
                }
                break;
            }
            case 'none': {
                const prometheusVariants = [
                    {
                        title: 'successful',
                        path: options.path,
                        status: 200,
                    },
                    // {
                    //     title: 'unsuccessful 1',
                    //     path: `${options.path.slice(0, -1)}`,
                    //     status: 403,
                    // },
                    // {
                    //     title: 'unsuccessful 2',
                    //     path: `${options.path}${faker.string.alpha(4)}`,
                    //     status: 403,
                    // },
                ];
                for (const [index, path] of options.path.entries()) {
                    for (const variant of prometheusVariants) {
                        await test.step.soft(`API: Prometheus metrics with No auth (${variant.title})${options.path.length > 1 ? ` path-${index + 1}` : ''}`, async () => {
                            await test.step('Request server', async () => {
                                const response = await axios.get(`${url}${path}`);
                                expect(response.status, variant.status === 200 ? 'Response status should be successful' : 'Response status should be unsuccessful').toStrictEqual(variant.status);
                            });
                        });
                    }
                }
                break;
            }
            default: {
                break;
            }
        }
    });
}

export function createRedisPrometheusTests(url: string) {
    return test('API: Redis prometheus metrics', async () => {
        await test.step.soft('API: Redis metrics - missing authentication', async () => {
            for (const path of ['/redis/metrics', '/REDIS/METRICS']) {
                for (const auth of [undefined, { username: 'prometheus', password: faker.string.alphanumeric(24) }]) {
                    await test.step.soft(`${path} - ${auth ? 'wrong password' : 'no credentials'}`, async () => {
                        const response = await axios.get(`${url}${path}`, { ...( !!auth ? { auth: auth } : {}) });
                        expect(response.status, 'Response status should be unsuccessful').toBe(401);
                    });
                }
            }
        });

        await test.step.soft('API: Redis metrics - invalid HTTP method', async () => {
            const response = await axios.post(`${url}/redis/metrics`, undefined, {
                auth: { username: 'prometheus', password: getEnv(url, 'REDIS_PROMETHEUS_PASSWORD') },
            });
            expect(response.status, 'Response status should be unsuccessful').toBe(401);
        });

        await test.step.soft('API: Redis prometheus metrics content', async () => {
            const response = await test.step('Request metrics', async () => {
                const response = await axios.get(`${url}/redis/metrics`, {
                    auth: {
                        username: 'prometheus',
                        password: getEnv(url, 'REDIS_PROMETHEUS_PASSWORD'),
                    },
                });
                expect(response.status, 'Response status should be successful').toStrictEqual(200);
                return response;
            });

            await test.step('Validate response', async () => {
                const content = response.data as string;
                await test.info().attach('metrics.txt', { contentType: 'text/plain', body: content });
                const lines = content.split('\n');
                for (const metric of sharedMetrics.redis) {
                    expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                }
            });
        });
    });
}

export function createGenericPrometheusTests(url: string, title: string, auth: { username: string } | { token: string } | {}, metrics: string[]) {
    return test(`API: ${title} prometheus metrics`, async () => {
        if ('username' in auth || 'token' in auth) {
            await test.step.soft('Validate missing authentication', async () => {
                const basePath = URL.parse(url)?.pathname! || (() => { throw new Error(`Couldn't parse URL ${url}`) })();
                const baseUrl = url.replace(basePath, '');
                const pathVariants = [
                    { path: basePath, subtitle: 'verbatim' },
                    { path: basePath.toLowerCase(), subtitle: 'lowercase' },
                    { path: basePath.toUpperCase(), subtitle: 'uppercase' },
                ];
                const authVariants = [
                    ...('username' in auth ? [
                        { auth: undefined, subtitle: 'missing authentication' },
                        { auth: { username: faker.string.alphanumeric(12), password: faker.string.alphanumeric(12) }, subtitle: 'wrong credentials' },
                        { auth: { username: 'prometheus', password: faker.string.alphanumeric(12) }, subtitle: 'wrong password' },
                    ] : []),
                    ...('token' in auth ? [
                        { auth: undefined, subtitle: 'missing authentication' },
                        { auth: { token: faker.string.alphanumeric(12) }, subtitle: 'invalid token' },
                        { auth: { token: `Bearer ${faker.string.alphanumeric(12)}` }, subtitle: 'invalid bearer token' },
                    ] : []),
                ];
                for (const pathVariant of pathVariants) {
                    for (const authVariant of authVariants) {
                        await test.step.soft(`${pathVariant.subtitle} - ${authVariant.subtitle}`, async () => {
                            const response = await axios.get(`${baseUrl}${pathVariant}`, {
                                ...(authVariant.auth && 'username' in authVariant.auth && 'password' in authVariant.auth ? {
                                    auth: {
                                        username: authVariant.auth.username,
                                        password: authVariant.auth.password,
                                    },
                                } : {}),
                                ...(authVariant.auth && 'token' in authVariant.auth ? {
                                    headers: {
                                        Authorization: authVariant.auth.token,
                                    },
                                } : {}),
                            });
                            expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                        });
                    }
                }
            });
        }

        await test.step.soft('Validate invalid HTTP methods', async () => {
            for (const method of ['CONNECT', 'DELETE', 'INVALID', 'PATCH', 'POST', 'PUT', 'QUERY', 'SEARCH', 'TRACE']) {
                await test.step.soft(`HTTP method ${method}`, async () => {
                    const response = await axios.request({
                        ...('token' in auth ? {
                            headers: {
                                Authorization: auth.token,
                            },
                         } : {}),
                        ...('username' in auth ? {
                            auth: {
                                password: getEnv(url, `${title.toUpperCase()}_${auth.username}_PASSWORD`),
                                username: auth.username,
                            },
                         } : {}),
                        data: undefined,
                        method: 'POST',
                        url: url,
                    });
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                });
            }
        });

        await test.step.soft.skip('Validate metrics content', async () => {
            const response = await test.step('Request metrics', async () => {
                const response = await axios.get(url, {
                    ...('token' in auth ? {
                        headers: {
                            Authorization: auth.token,
                        },
                        } : {}),
                    ...('username' in auth ? {
                        auth: {
                            password: getEnv(url, `${title.toUpperCase()}_${auth.username}_PASSWORD`),
                            username: auth.username,
                        },
                        } : {}),
                });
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
