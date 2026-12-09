import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createProxyTests, createTcpTests } from '#/utils/tests.ts';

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
                    expect(response.status, 'Response Status').toStrictEqual(200);
                    expect(response.headers['cross-origin-opener-policy']).toBe('same-origin');
                    expect(response.headers['cross-origin-embedder-policy']).toMatch(/^(require-corp|credentialless)$/);
                });
            });

            test('UI: Open app', async ({ page }) => {
                await test.step('Open application', async () => {
                    await page.goto(instance.url);
                });

                await test.step('Validate application opened successfully', async () => {
                    await expect(page.locator('#tool-grid').locator('a').first()).toBeVisible({ timeout: 15000 });
                    expect(await page.evaluate(() => crossOriginIsolated)).toBe(true);
                });
            });

            test('UI: Open PDF merge tool', async ({ page }) => {
                await page.goto(`${instance.url}/merge-pdf`);
                await expect(page.locator('#tool-uploader')).toBeVisible();
            });
        });
    }
});
