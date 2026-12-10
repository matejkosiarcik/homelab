import { brotliDecompressSync, gunzipSync, zstdDecompressSync } from 'node:zlib';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';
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
            createProxyTests(instance.url, { redirect: false });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createApiRootTest(instance.url);

            test('API: Miscellaneous', async () => {
                await test.step.soft('Cross-origin isolation headers', async () => {
                    const response = await axios.get(instance.url);
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    expect(response.headers['cross-origin-opener-policy'], 'Response header "Cross-Origin-Opener-Policy" should match expected value').toStrictEqual('same-origin');
                    expect(response.headers['cross-origin-embedder-policy'], 'Response header "Cross-Origin-Embedder-Policy" should match expected value').toMatch(/^(require-corp|credentialless)$/);
                });
            });

            test('API: Compressed assets', async () => {
                async function request(encoding: string): Promise<AxiosResponse> {
                    return await axios.get(instance.url, {
                        decompress: false,
                        headers: { 'Accept-Encoding': encoding },
                        responseType: 'arraybuffer',
                    });
                }

                const originalResponse = await test.step.soft('Identity', async () => {
                    const response = await request('identity');
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    expect(response.headers['content-encoding'], 'Response header "Content-Encoding" should be undefined').toBeUndefined();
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
                        expect(response.headers['content-encoding'], 'Response header "Content-Encoding" should match expected value').toStrictEqual(encoding);
                        expect(response.headers['vary'], 'Response header "Vary" should match expected value').toMatch(/accept-encoding/i);
                        expect(decompress(response.data), 'Decompressed data should be non-empty').toBeTruthy();
                        expect(decompress(response.data), 'Decompressed data should be equal to original data').toStrictEqual(originalResponse?.data);
                    });
                }

                await test.step.soft('Fallback encoding', async () => {
                    const response = await request('zstd;q=0, gzip');
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    expect(response.headers['content-encoding'], 'Response header "Content-Encoding" should match expected value').toStrictEqual('gzip');
                    expect(gunzipSync(response.data), 'Decompressed data should be non-empty').toBeTruthy();
                    expect(gunzipSync(response.data), 'Decompressed data should be equal to original data').toStrictEqual(originalResponse?.data);
                });
            });

            test('UI: Open app', async ({ page }) => {
                await test.step('Open application', async () => {
                    await page.goto(instance.url);
                });

                await test.step('Validate application opened successfully', async () => {
                    await expect(page.locator('#tool-grid').locator('a').first(), 'PDF tool link should be visible').toBeVisible({ timeout: 15000 });
                    expect(await page.evaluate(() => crossOriginIsolated), 'Page should be cross-origin isolated').toBe(true);
                });
            });

            test('UI: Open PDF merge tool', async ({ page }) => {
                await page.goto(`${instance.url}/merge-pdf`);
                await expect(page.locator('#tool-uploader'), 'Tool uploader should be visible').toBeVisible();
            });
        });
    }
});
