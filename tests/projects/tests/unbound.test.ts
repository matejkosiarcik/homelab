import nodeDns from 'node:dns/promises';
import { faker } from '@faker-js/faker';
import _ from 'lodash';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { create404Tests, createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createPrometheusTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { dnsLookup, getAllHomelabDomains, getEnv, validators } from '#/utils/utils.ts';

const app = apps.unbound;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            // Get domain for DNS server for a given variant
            const instanceDomain = instance.url.replace(/^https?:\/\//, '');

            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url);
            createPrometheusTests(instance.url, { auth: 'basic' });
            createApiRootTest(instance.url, { title: 'Unauthenticated', status: 401 });
            createTcpTests(instance.url, [53, 80, 443]);
            createFaviconTests(instance.url);
            create404Tests(instance.url, { html404: true, requireAuth: true });

            const validUsers = [
                {
                    username: 'matej'
                },
                {
                    username: 'homelab-viewer'
                },
                {
                    username: 'homelab-test'
                },
            ];
            for (const user of validUsers) {
                test(`API: API Get root - User ${user.username}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            auth: {
                                username: user.username,
                                password: getEnv(instance.url, `${user.username}_PASSWORD`),
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    });
                });
            }

            const invalidUsers = [
                {
                    username: 'homelab-test'
                },
                {
                    username: faker.string.alpha(10),
                    random: true,
                },
            ];
            for (const user of invalidUsers) {
                test(`API: Unsuccessful API Get root - ${user.random ? 'Random user' : `User ${user.username}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            auth: {
                                username: user.username,
                                password: faker.string.alphanumeric(10),
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });
            }

            const prometheusValidUsers = [
                {
                    username: 'matej'
                },
                {
                    username: 'homelab-viewer'
                },
                {
                    username: 'homelab-test'
                },
                {
                    username: 'prometheus'
                },
            ];
            for (const user of prometheusValidUsers) {

                test(`API: Get prometheus metrics - User ${user.username}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/metrics`, {
                            auth: {
                                username: user.username,
                                password: getEnv(instance.url, `${user.username}_PASSWORD`),
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    });
                });
            }

            const invalidPrometheusUsers = [
                {
                    username: 'homelab-test'
                },
                {
                    username: faker.string.alpha(10),
                    random: true,
                },
            ];
            for (const user of invalidPrometheusUsers) {
                test(`API: Unsuccessful get prometheus metrics with bad password - ${user.random ? 'Random user' : `User ${user.username}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/metrics`, {
                            auth: {
                                username: user.username,
                                password: faker.string.alphanumeric(10),
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });

                test(`API: Unsuccessful get prometheus metrics without password - ${user.random ? 'Random user' : `User ${user.username}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/metrics`, {
                            auth: {
                                username: user.username,
                                password: '',
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });
            }

            test('DNS: example.com lookup', async () => {
                const instanceIp = await (async () => {
                    const instancesIps = await nodeDns.resolve(instanceDomain);
                    expect(instancesIps, 'Unbound DNS address resolution').toHaveLength(1);
                    return instancesIps[0];
                })();

                for (const transportVariant of ['tcp', 'udp'] as const) {
                    for (const ipVariant of ['A', 'AAAA'] as const) {
                        await test.step.soft(`Check example.com via ${transportVariant.toUpperCase()} ${ipVariant}`, async () => {
                            const ips = await dnsLookup('example.com', transportVariant, ipVariant, instanceIp);
                            if (['blackhole', 'internal'].some((el) => instance.title.toLowerCase().includes(el))) {
                                expect(ips, `Domain example.com should be resolved`).toHaveLength(1);
                                const expectedIp = ipVariant === 'A' ? validators.network.ipv4.zero : validators.network.ipv6.zero;
                                expect(ips[0], `Domain example.com resolved IP address should match expected value`).toMatch(expectedIp);
                            } else {
                                expect(ips, `Domain example.com should be resolved`).not.toHaveLength(0);
                                for (const ip of ips) {
                                    switch (ipVariant) {
                                        case 'A': {
                                            expect(ip, 'Resolved entry for IPv4 format check should match expected value').toMatch(validators.network.ipv4.main);
                                            expect(ip, 'Resolved entry for IPv4 zero address check should not match expected value').not.toMatch(validators.network.ipv4.zero);
                                            expect(ip, 'Resolved entry for IPv4 loopback address check should not match expected value').not.toMatch(validators.network.ipv4.loopback);
                                            expect(ip, 'Resolved entry for private IPv4 address check should not match expected value').not.toMatch(validators.network.ipv4.private);
                                            break;
                                        }
                                        case 'AAAA': {
                                            expect(ip, 'Resolved entry for IPv6 format check should match expected value').toMatch(validators.network.ipv6.main);
                                            expect(ip, 'Resolved entry for IPv6 loopback address check should not match expected value').not.toMatch(validators.network.ipv6.loopback);
                                            expect(ip, 'Resolved entry for private IPv6 address check should not match expected value').not.toMatch(validators.network.ipv6.uniqueLocal);
                                            break;
                                        }
                                    }
                                }
                            }
                        });
                    }
                }
            });

            test('DNS: self domain lookup', async () => {
                const instanceIp = await (async () => {
                    const instancesIps = await nodeDns.resolve(instanceDomain);
                    expect(instancesIps, 'Unbound DNS address resolution').toHaveLength(1);
                    return instancesIps[0];
                })();

                for (const transportVariant of ['tcp', 'udp'] as const) {
                    for (const ipVariant of ['A', 'AAAA'] as const) {
                        await test.step.soft(`Check self via ${transportVariant.toUpperCase()} ${ipVariant}`, async () => {
                            const ips = await dnsLookup(instanceDomain, transportVariant, ipVariant, instanceIp);
                            if (instance.title.toLowerCase().includes('blackhole')) {
                                expect(ips, `Domain ${instanceDomain} should be resolved`).toHaveLength(1);
                                const expectedIp = ipVariant === 'A' ? validators.network.ipv4.zero : validators.network.ipv6.zero;
                                expect(ips[0], `Domain ${instanceDomain} resolved IP address should match expected value`).toMatch(expectedIp);
                            } else {
                                switch (ipVariant) {
                                    case 'A': {
                                        expect(ips, `Domain ${instanceDomain} should be resolved`).not.toHaveLength(0);
                                        expect(ips, `Domain ${instanceDomain} resolved IP addresses should contain expected value`).toContain(instanceIp);
                                        break;
                                    }
                                    case 'AAAA': {
                                        expect(ips, `Domain ${instanceDomain} should not be resolved`).toHaveLength(0);
                                        break;
                                    }
                                }
                            }
                        });
                    }
                }
            });

            test('DNS: local unused domain', async () => {
                const instanceIp = await (async () => {
                    const instancesIps = await nodeDns.resolve(instanceDomain);
                    expect(instancesIps, 'Unbound DNS address resolution').toHaveLength(1);
                    return instancesIps[0];
                })();

                for (const transportVariant of ['tcp', 'udp'] as const) {
                    for (const ipVariant of ['A', 'AAAA'] as const) {
                        await test.step.soft(`Check <random>.matejhome.com via ${transportVariant.toUpperCase()} ${ipVariant}`, async () => {
                            const domain = `${faker.string.alpha(10)}.matejhome.com`;
                            const ips = await dnsLookup(domain, transportVariant, ipVariant, instanceIp);
                            if (instance.title.toLowerCase().includes('blackhole')) {
                                expect(ips, `Domain <random>.matejhome.com should be resolved`).toHaveLength(1);
                                const expectedIp = ipVariant === 'A' ? validators.network.ipv4.zero : validators.network.ipv6.zero;
                                expect(ips[0], `Domain <random>.matejhome.com resolved IP address should match expected value`).toMatch(expectedIp);
                            } else {
                                expect(ips, 'Domain <random>.matejhome.com should not be resolved').toHaveLength(0);
                            }
                        });
                    }
                }
            });

            test('DNS: Local domains lookup', async () => {
                const instanceIp = await (async () => {
                    const instanceIps = await nodeDns.resolve(instanceDomain);
                    expect(instanceIps, 'Unbound DNS address resolution').toHaveLength(1);
                    return instanceIps[0];
                })();

                const domains = await getAllHomelabDomains();

                for (const domain of domains) {
                    for (const transportVariant of ['tcp', 'udp'] as const) {
                        for (const queryType of ['A', 'AAAA'] as const) {
                            await test.step.soft(`Check domain ${domain.name} type ${queryType} via ${transportVariant.toUpperCase()}`, async () => {
                                const isBlackhole = instance.title.toLowerCase().includes('blackhole');
                                const responseEntries = (await dnsLookup(domain.name, transportVariant, queryType, instanceIp)).toSorted();
                                if (isBlackhole) {
                                    expect(responseEntries, `Domain ${domain.name} should be resolved`).toHaveLength(1);
                                    expect(responseEntries[0], `Domain ${domain.name} resolved entry should match expected value`).toMatch(queryType === 'AAAA' ? validators.network.ipv6.zero : validators.network.ipv4.zero);
                                } else {
                                    const expectedCount = domain.ips.filter((ip) => (ip.type === queryType || ip.type === 'CNAME')).length;
                                    expect(responseEntries, `Domain ${domain.name} should be resolved to exactly ${expectedCount} entries`).toHaveLength(expectedCount);
                                    expect(responseEntries.map((el) => el.replace(/\.$/, '')), `Domain ${domain.name} resolved entries should equal expected value`).toStrictEqual(
                                        domain.ips.filter((el) => el.type === queryType || el.type === 'CNAME').map((el) => el.ip).toSorted()
                                    );
                                }
                            });
                        }
                    }
                }
            });

            test('API: Prometheus metrics content', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/metrics`, {
                        auth: {
                            username: 'prometheus',
                            password: getEnv(instance.url, 'PROMETHEUS_PASSWORD'),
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
                        'unbound_answer_rcodes_total',
                        'unbound_answers_bogus',
                        'unbound_answers_secure_total',
                        'unbound_cache_hits_total',
                        'unbound_cache_misses_total',
                        'unbound_expired_total',
                        'unbound_memory_caches_bytes',
                        'unbound_memory_doh_bytes',
                        'unbound_memory_modules_bytes',
                        'unbound_msg_cache_count',
                        'unbound_prefetches_total',
                        'unbound_queries_total',
                        'unbound_query_aggressive_nsec',
                        'unbound_query_edns_DO_total',
                        'unbound_query_edns_present_total',
                        'unbound_query_flags_total',
                        'unbound_query_https_total',
                        'unbound_query_ipv6_total',
                        'unbound_query_tcp_total',
                        'unbound_query_tcpout_total',
                        'unbound_query_tls_resume_total',
                        'unbound_query_tls_total',
                        'unbound_query_udpout_total',
                        'unbound_recursion_time_seconds_avg',
                        'unbound_recursion_time_seconds_median',
                        'unbound_recursive_replies_total',
                        'unbound_request_list_current_all',
                        'unbound_request_list_current_user',
                        'unbound_request_list_exceeded_total',
                        'unbound_request_list_overwritten_total',
                        'unbound_response_time_seconds_bucket',
                        'unbound_response_time_seconds_count',
                        'unbound_response_time_seconds_sum',
                        'unbound_rrset_bogus_total',
                        'unbound_rrset_cache_count',
                        'unbound_time_elapsed_seconds',
                        'unbound_time_now_seconds',
                        'unbound_time_up_seconds_total',
                        'unbound_unwanted_queries_total',
                        'unbound_unwanted_replies_total',
                        'unbound_up',
                    ];
                    for (const metric of metrics) {
                        expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                    }
                });
            });
        });
    }
});
