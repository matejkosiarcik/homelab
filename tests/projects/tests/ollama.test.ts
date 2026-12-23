import { faker } from '@faker-js/faker';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { getEnv } from '#/utils/utils.ts';

const app = apps.ollama;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            // TODO: add Prometheus metrics coverage with createGenericPrometheusTests
            createMetricsDeniedTest(instance.url);
            createProxyTests(instance.url, { type: 'nginx' });
            createApiRootTest(instance.url, { title: 'Unauthenticated', status: 401 });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            const validUsers = [
                { username: 'matej' },
                { username: 'homelab-viewer' },
                { username: 'homelab-test' },
            ];
            for (const user of validUsers) {
                createApiRootTest(instance.url, {
                    title: `Authenticated - User ${user.username}`,
                    headers: {
                        Authorization: `Basic ${Buffer.from(`${user.username}:${getEnv(instance.url, `${user.username}_PASSWORD`)}`).toString('base64')}`
                    },
                });

                test(`API: List models - User ${user.username}`, async () => {
                    const response = await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/api/tags`, {
                            auth: {
                                username: user.username,
                                password: getEnv(instance.url, `${user.username}_PASSWORD`),
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                        return response;
                    });

                    await test.step('Validate response', async () => {
                        const body = response.data as { models: { name: string, model: string, modified_at: string, size: number, digest: string, details: unknown, capabilities: unknown[] }[] };
                        expect(body.models, 'Response models').toBeInstanceOf(Array);
                        expect(body.models.length, 'Response models length').toBeGreaterThan(0);
                        for (const model of body.models) {
                            expect(model.name, 'Response model name should match expected value').toMatch(/^[\w.-]+:[\w.-]+$/);
                            expect(model.model, 'Response model model should match expected value').toMatch(/^[\w.-]+:[\w.-]+$/);
                            expect(model.modified_at, 'Response model modified_at should match expected value').toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d+Z$/);
                            expect(model.size, 'Response model size').toBeGreaterThan(0);
                            expect(model.digest, 'Response model digest should match expected value').toMatch(/^[\da-f]+$/);
                            expect(model.details, 'Response model details should be present').toBeDefined();
                            expect(model.capabilities, 'Response model capabilities').toBeInstanceOf(Array);
                        }
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'homelab-test', password: lazy(() => faker.string.alpha(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alpha(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`API: Unsuccessful get root - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/`, {
                            auth: {
                                username: user.username(),
                                password: user.password(),
                            },
                            validateStatus: () => true,
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });
            }

            // TODO: Add tests for API endpoints
        });
    }
});
