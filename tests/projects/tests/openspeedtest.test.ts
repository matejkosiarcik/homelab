import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';

const app = apps.openspeedtest;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createMetricsDeniedTest(instance.url);
            createProxyTests(instance.url, { type: 'nginx', redirect: false });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);
            createApiRootTest(instance.url);

            test('UI: Open app', async ({ page }) => {
                await test.step('Open application', async () => {
                    await page.goto(instance.url);
                });

                await test.step('Validate application opened successfully', async () => {
                    await expect(page.locator('#OpenSpeedtest'), 'Speed test interface should be visible').toBeVisible({ timeout: 5000 });
                });
            });
        });
    }
});
