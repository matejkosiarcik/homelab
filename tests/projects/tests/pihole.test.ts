import nodeDns from 'node:dns/promises';
import { faker } from '@faker-js/faker';
import _ from 'lodash';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createDockerSockguardTests, createFaviconTests, createHttpToHttpsRedirectTests, createHttpsRootRedirectTest, createPrometheusTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { dnsLookupWithRetry, getAllHomelabDomains, getEnv, validators } from '#/utils/utils.ts';

const app = apps.pihole;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            const domain = instance.url.replace(/^https?:\/\//, '');

            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url);
            createPrometheusTests(instance.url, { auth: 'basic' });
            createApiRootTest(instance.url);
            createTcpTests(instance.url, [53, 80, 443]);
            createFaviconTests(instance.url);
            createDockerSockguardTests(instance.url, [{ username: 'status', passwordEnv: 'PROXY_STATUS_PASSWORD' }]);
            createHttpsRootRedirectTest(instance.url, '/admin');

            test('DNS: example.com lookup', async () => {
                const instanceIp = await (async () => {
                    const instancesIps = await nodeDns.resolve(domain);
                    expect(instancesIps, 'PiHole DNS address resolution').toHaveLength(1);
                    return instancesIps[0];
                })();

                for (const transportVariant of ['tcp', 'udp'] as const) {
                    for (const ipVariant of ['A', 'AAAA'] as const) {
                        await test.step.soft(`Check example.com via ${transportVariant.toUpperCase()} ${ipVariant}`, async () => {
                            const ips = await dnsLookupWithRetry('example.com', transportVariant, ipVariant, instanceIp);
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
                        });
                    }
                }
            });

            test('DNS: self domain lookup', async () => {
                const instanceIp = await (async () => {
                    const instancesIps = await nodeDns.resolve(domain);
                    expect(instancesIps, 'PiHole DNS address resolution').toHaveLength(1);
                    return instancesIps[0];
                })();

                for (const transportVariant of ['tcp', 'udp'] as const) {
                    for (const ipVariant of ['A', 'AAAA'] as const) {
                        await test.step.soft(`Check self via ${transportVariant.toUpperCase()} ${ipVariant}`, async () => {
                            const ips = await dnsLookupWithRetry(domain, transportVariant, ipVariant, instanceIp);
                            switch (ipVariant) {
                                case 'A': {
                                    expect(ips, `Domain ${domain} should be resolved`).not.toHaveLength(0);
                                    expect(ips, `Domain ${domain} resolved IP addresses should contain expected value`).toContain(instanceIp);
                                    break;
                                }
                                case 'AAAA': {
                                    expect(ips, `Domain ${domain} should not be resolved`).toHaveLength(0);
                                    break;
                                }
                            }
                        });
                    }
                }
            });

            test('DNS: local unused domain', async () => {
                const instanceIp = await (async () => {
                    const instancesIps = await nodeDns.resolve(domain);
                    expect(instancesIps, 'PiHole DNS address resolution').toHaveLength(1);
                    return instancesIps[0];
                })();

                for (const transportVariant of ['tcp', 'udp'] as const) {
                    for (const ipVariant of ['A', 'AAAA'] as const) {
                        await test.step.soft(`Check <random>.matejhome.com via ${transportVariant.toUpperCase()} ${ipVariant}`, async () => {
                            const domain = `${faker.string.alpha(10)}.matejhome.com`;
                            const ips = await dnsLookupWithRetry(domain, transportVariant, ipVariant, instanceIp);
                            expect(ips, 'Domain <random>.matejhome.com should not be resolved').toHaveLength(0);
                        });
                    }
                }
            });

            test('DNS: Local domains lookup', async () => {
                const instanceIp = await (async () => {
                    const instanceIps = await nodeDns.resolve(domain);
                    expect(instanceIps, 'PiHole DNS address resolution').toHaveLength(1);
                    return instanceIps[0];
                })();

                const domains = await getAllHomelabDomains();

                for (const domain of domains) {
                    for (const transportVariant of ['tcp', 'udp'] as const) {
                        for (const queryType of ['A', 'AAAA'] as const) {
                            await test.step.soft(`Check domain ${domain.name} type ${queryType} via ${transportVariant.toUpperCase()}`, async () => {
                                const responseEntries = (await dnsLookupWithRetry(domain.name, transportVariant, queryType, instanceIp)).toSorted();
                                const expectedCount = domain.ips.filter((ip) => (ip.type === queryType || ip.type === 'CNAME')).length;
                                expect(responseEntries, `Domain ${domain.name} should be resolved to exactly ${expectedCount} entries`).toHaveLength(expectedCount);
                                expect(responseEntries.map((el) => el.replace(/\.$/, '')), `Domain ${domain.name} resolved entries should equal expected value`).toStrictEqual(
                                    domain.ips.filter((el) => el.type === queryType || el.type === 'CNAME').map((el) => el.ip).toSorted()
                                );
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
                        timeout: 15_000,
                    });
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const content = response.data as string;
                    await test.info().attach('metrics.txt', { contentType: 'text/plain', body: content });
                    const lines = content.split('\n');
                    const metrics = [
                        'pihole_ads_blocked_today',
                        'pihole_ads_percentage_today',
                        'pihole_clients_ever_seen',
                        'pihole_dns_queries_all_types',
                        'pihole_dns_queries_today',
                        'pihole_domains_being_blocked',
                        'pihole_forward_destinations',
                        'pihole_queries_cached',
                        'pihole_queries_forwarded',
                        'pihole_querytypes',
                        'pihole_reply',
                        'pihole_status',
                        'pihole_top_ads',
                        'pihole_top_queries',
                        'pihole_top_sources',
                        'pihole_unique_clients',
                        'pihole_unique_domains',
                    ];
                    for (const metric of metrics) {
                        expect.soft(lines.find((line) => new RegExp(`^${metric}(?:[{ ]|$)`).test(line)), `Metric ${metric} should be present`).toBeDefined();
                    }
                });
            });

            test('UI: Successful login', async ({ page }) => {
                await test.step('Open login', async () => {
                    await page.goto(instance.url);
                    await page.waitForURL(`${instance.url}/admin/login`);
                });

                await test.step('Login', async () => {
                    await page.locator('form#loginform input[type="password"]').fill(getEnv(instance.url, 'PASSWORD'));
                    await page.locator('form#loginform button[type="submit"]').click({ noWaitAfter: true, timeout: 5000 });
                });

                await test.step('Validate successful login', async () => {
                    await page.waitForURL(/\/admin(?:\/?|\/index\.php)$/);
                    await expect(page.locator('aside.main-sidebar li a:has-text("Dashboard")'), 'Dashboard link should be visible').toBeVisible();
                    await expect(page.locator('.content-wrapper #total_queries'), 'Total queries should be visible').toBeVisible();
                    await expect(page.locator('.content-wrapper #queries-over-time'), 'Queries over time should be visible').toBeVisible();
                });
            });

            test('UI: Unsuccessful login', async ({ page }) => {
                const originalUrl = await test.step('Open login', async () => {
                    await page.goto(instance.url);
                    await page.waitForURL(`${instance.url}/admin/login`);
                    return page.url();
                });

                await test.step('Attempt login', async () => {
                    await page.locator('form#loginform input[type="password"]').fill(faker.string.alpha(10));
                    await page.locator('form#loginform button[type="submit"]').click({ noWaitAfter: true });
                });

                await test.step('Validate unsuccessful login', async () => {
                    await page.waitForSelector('#error-message:has-text("Wrong password!")', { timeout: 10_000 });
                    await expect(page, 'URL should not change').toHaveURL(originalUrl);
                });
            });
        });
    }
});
