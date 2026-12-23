import { brotliDecompressSync, gunzipSync, zstdDecompressSync } from 'node:zlib';
import { faker } from '@faker-js/faker';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';
import { type AxiosResponse } from 'axios';

const app = apps.bentopdf;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createProxyTests(instance.url, { type: 'nginx', redirect: false });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createApiRootTest(instance.url, { title: 'Unauthenticated', status: 401 });

            const validUsers = ['matej', 'homelab-test', 'homelab-viewer'];

            test('API: Proxy protects application routes', async () => {
                for (const route of ['/merge-pdf', '/images/favicon-no-bg.svg']) {
                    await test.step(`Request ${route} without credentials`, async () => {
                        const response = await axios.get(`${instance.url}${route}`);
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });

                    await test.step(`Request ${route} with an incorrect password`, async () => {
                        const response = await axios.get(`${instance.url}${route}`, {
                            auth: { username: 'homelab-test', password: faker.string.alphanumeric(20) },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                }
            });

            test('API: Proxy denies metrics requests', async () => {
                const response = await axios.get(`${instance.url}/metrics`);
                expect(response.status, 'Response status should be forbidden').toStrictEqual(403);
            });

            test('API: Proxy restricts non-readonly requests to administrators', async () => {
                for (const username of ['homelab-viewer', 'homelab-test']) {
                    await test.step(`Request application with ${username} credentials`, async () => {
                        const response = await axios.post(`${instance.url}/`, '', {
                            auth: { username, password: getEnv(instance.url, `${username}_PASSWORD`) },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                }

                await test.step('Request application with administrator credentials', async () => {
                    const response = await axios.post(`${instance.url}/`, '', {
                        auth: { username: 'matej', password: getEnv(instance.url, 'MATEJ_PASSWORD') },
                    });
                    expect(response.status, 'Response should pass proxy authentication').not.toStrictEqual(401);
                });
            });

            for (const username of validUsers) {
                test(`API: Open application - User ${username}`, async () => {
                    await test.step('Request server with valid credentials', async () => {
                        const response = await axios.get(instance.url, {
                            auth: { username, password: getEnv(instance.url, `${username}_PASSWORD`) },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    });
                });

                test(`UI: Open app - User ${username}`, async ({ page }) => {
                    await test.step('Open application with valid credentials', async () => {
                        await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`${username}:${getEnv(instance.url, `${username}_PASSWORD`)}`).toString('base64')}` });
                        await page.goto(instance.url);
                    });

                    await test.step('Validate application opened successfully', async () => {
                        await expect(page.locator('#tool-grid').locator('a').first(), 'PDF tool link should be visible').toBeVisible({ timeout: 15000 });
                        expect(await page.evaluate(() => crossOriginIsolated), 'Page should be cross-origin isolated').toBe(true);
                    });
                });
            }

            test('API: Miscellaneous', async () => {
                await test.step.soft('Cross-origin isolation headers', async () => {
                    const response = await axios.get(instance.url, {
                        auth: { username: 'matej', password: getEnv(instance.url, 'MATEJ_PASSWORD') },
                    });
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    expect(response.headers['cross-origin-opener-policy'], 'Response header "Cross-Origin-Opener-Policy" should equal expected value').toStrictEqual('same-origin');
                    expect(response.headers['cross-origin-embedder-policy'], 'Response header "Cross-Origin-Embedder-Policy" should match expected value').toMatch(/^(require-corp|credentialless)$/);
                });
            });

            test('API: Compressed assets', async () => {
                async function request(encoding: string): Promise<AxiosResponse> {
                    return await axios.get(instance.url, {
                        decompress: false,
                        auth: { username: 'matej', password: getEnv(instance.url, 'MATEJ_PASSWORD') },
                        headers: { 'Accept-Encoding': encoding },
                        responseType: 'arraybuffer',
                    });
                }

                const originalResponse = await test.step.soft('Identity', async () => {
                    const response = await request('identity');
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    expect(response.headers['content-encoding'], 'Response header "Content-Encoding" should not be present').toBeUndefined();
                    expect(response.data, 'Response data should be non-empty').toBeTruthy();
                    return response;
                });

                for (const [encoding, decompress] of [
                    ['zstd', zstdDecompressSync],
                    ['br', brotliDecompressSync],
                    ['gzip', gunzipSync],
                ] as const) {
                    await test.step.soft(`Encoding ${encoding}`, async () => {
                        const response = await request(encoding);
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                        expect(response.headers['content-encoding'], 'Response header "Content-Encoding" should equal expected value').toStrictEqual(encoding);
                        expect(response.headers['vary'], 'Response header "Vary" should match expected value').toMatch(/accept-encoding/i);
                        expect(decompress(response.data), 'Decompressed data should be non-empty').toBeTruthy();
                        expect(decompress(response.data), 'Decompressed data should equal expected value').toStrictEqual(originalResponse?.data);
                    });
                }

                await test.step.soft('Fallback encoding', async () => {
                    const response = await request('zstd;q=0, gzip');
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    expect(response.headers['content-encoding'], 'Response header "Content-Encoding" should equal expected value').toStrictEqual('gzip');
                    expect(gunzipSync(response.data), 'Decompressed data should be non-empty').toBeTruthy();
                    expect(gunzipSync(response.data), 'Decompressed data should equal expected value').toStrictEqual(originalResponse?.data);
                });
            });

            test('UI: Open PDF merge tool', async ({ page }) => {
                await test.step('Open PDF merge tool', async () => {
                    await page.setExtraHTTPHeaders({ Authorization: `Basic ${Buffer.from(`matej:${getEnv(instance.url, 'MATEJ_PASSWORD')}`).toString('base64')}` });
                    await page.goto(`${instance.url}/merge-pdf`);
                });

                await test.step('Validate PDF merge tool', async () => {
                    await expect(page.locator('#tool-uploader'), 'Tool uploader should be visible').toBeVisible();
                });
            });
        });
    }
});
