import fs from 'node:fs';
import fsx from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { faker } from '@faker-js/faker';
import { execa } from 'execa';
import { lazy } from '#/utils/lazy.ts';
import { expect, test } from '#/playwright/test.ts';
import { apps } from '#/utils/apps.ts';
import { axios } from '#/utils/axios.ts';
import { createApiRootTest, createFaviconTests, createHttpToHttpsRedirectTests, createMetricsDeniedTest, createProxyTests, createTcpTests } from '#/utils/tests.ts';
import { extractTar, getEnv } from '#/utils/utils.ts';

const app = apps.certbot;

test.describe(app.title, () => {
    for (const instance of app.instances) {
        if ('enabled' in instance && instance.enabled === false) {
            test.skip(`Instance ${app.title} ${instance.title} is disabled`, () => {});
            continue;
        }

        test.describe(instance.title, () => {
            createHttpToHttpsRedirectTests(instance.url);
            createMetricsDeniedTest(instance.url);
            createProxyTests(instance.url, { type: 'nginx' });
            createApiRootTest(instance.url, { title: 'Unauthenticated', status: 401 });
            createApiRootTest(`${instance.url}/files`, { title: 'Unauthenticated /files', status: 401 });
            createTcpTests(instance.url, [80, 443]);
            createFaviconTests(instance.url);

            test(`API: HTTPS certificate redirects`, async () => {
                await test.step.soft(`API: HTTPS redirect for certificate`, async () => {
                    const response = await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url.replace('https://', 'http://')}/files/download/certificate.tar.xz`, { maxRedirects: 0 });
                        expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                        return response;
                    });

                    await test.step('Validate response', async () => {
                        expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(`${instance.url.replace('http://', 'https://')}/files/download/certificate.tar.xz`);
                    });
                });

                await test.step.soft(`API: HTTPS redirect for random download subpath`, async () => {
                    const randomSubpath = faker.string.alphanumeric(10);
                    const response = await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url.replace('https://', 'http://')}/files/download/${randomSubpath}`, { maxRedirects: 0 });
                        expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                        return response;
                    });

                    await test.step('Validate response', async () => {
                        expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(`${instance.url.replace('http://', 'https://')}/files/download/${randomSubpath}`);
                    });
                });
            });

            const validUsers = [
                { username: 'matej' },
                { username: 'certificator' },
                { username: 'homelab-viewer' },
                { username: 'homelab-test' },
            ];
            for (const user of validUsers) {
                test(`API: Root redirect to /files - User ${user.username}`, async () => {
                    const response = await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            maxRedirects: 0,
                            auth: {
                                username: user.username,
                                password: getEnv(instance.url, `${user.username}_PASSWORD`),
                            },
                        });
                        expect(response.status, 'Response status should equal expected value').toStrictEqual(302);
                        return response;
                    });

                    await test.step('Validate response', async () => {
                        expect(response.headers['location'], 'Response header "Location" should equal expected value').toStrictEqual(`${instance.url}/files`);
                    });
                });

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

                test(`API: Get certificate - User ${user.username})`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/files/download/certificate.tar.xz`, {
                            auth: {
                                username: user.username,
                                password: getEnv(instance.url, `${user.username}_PASSWORD`),
                            },
                        });
                        expect(response.status, 'Response status should be successful').toStrictEqual(200);
                        expect(response.headers['content-type'], 'Response header "Content-Type" should equal expected value').toStrictEqual('application/x-xz');
                    });
                });

                test(`API: Get certificate range - User ${user.username}`, async () => {
                    const response = await axios.get(`${instance.url}/files/download/certificate.tar.xz`, {
                        auth: {
                            username: user.username,
                            password: getEnv(instance.url, `${user.username}_PASSWORD`),
                        },
                        headers: { Range: 'bytes=0-9' },
                        responseType: 'arraybuffer',
                    });
                    expect(response.status, 'Response status should be successful').toStrictEqual(206);
                    expect(response.headers['content-range'], 'Response header "Content-Range" should match expected value').toMatch(/^bytes 0-9\/\d+$/);
                    expect(response.data.byteLength, 'Response length should equal expected value').toStrictEqual(10);
                });

                test(`API: Deny hidden files - User ${user.username}`, async () => {
                    const response = await axios.get(`${instance.url}/files/download/.hidden`, {
                        auth: {
                            username: user.username,
                            password: getEnv(instance.url, `${user.username}_PASSWORD`),
                        },
                    });
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(403);
                });

                test(`API: Get random download subpath - User ${user.username}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/files/download/${faker.string.alpha(10)}`, {
                            auth: {
                                username: user.username,
                                password: getEnv(instance.url, `${user.username}_PASSWORD`),
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(404);
                        expect(response.headers['content-type'], 'Response header "Content-Type" should contain expected value').toContain('text/html');
                        expect(response.data, 'Response body should contain expected value').toContain('<title>Error 404 — Not Found</title>');
                    });
                });
            }

            const invalidUsers = [
                { username: () => 'certificator', password: lazy(() => faker.string.alphanumeric(10)) },
                { username: () => 'homelab-test', password: lazy(() => faker.string.alphanumeric(10)) },
                { username: lazy(() => faker.string.alpha(10)), password: lazy(() => faker.string.alphanumeric(10)), random: true },
            ];
            for (const user of invalidUsers) {
                test(`API: Unsuccessful API Get root - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(instance.url, {
                            auth: {
                                username: user.username(),
                                password: user.password(),
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });

                test(`API: Get certificate - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/files/download/certificate.tar.xz`, {
                            auth: {
                                username: user.username(),
                                password: user.password(),
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });

                test(`API: Get random download subpath without password - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/files/download/${faker.string.alpha(10)}`, {
                            auth: {
                                username: user.username(),
                                password: '',
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });

                test(`API: Get random download subpath with bad password - ${user.random ? 'Random user' : `User ${user.username()}`}`, async () => {
                    await test.step('Request server', async () => {
                        const response = await axios.get(`${instance.url}/files/download/${faker.string.alpha(10)}`, {
                            auth: {
                                username: user.username(),
                                password: user.password(),
                            },
                        });
                        expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                    });
                });
            }

            test(`API: Get certificate - No user`, async () => {
                await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/files/download/certificate.tar.xz`);
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                });
            });

            test(`API: Get random download subpath - No user`, async () => {
                await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/files/download/${faker.string.alpha(10)}`);
                    expect(response.status, 'Response status should be unsuccessful').toStrictEqual(401);
                });
            });

            test('API: Read and validate certificate', async () => {
                const response = await test.step('Request server', async () => {
                    const response = await axios.get(`${instance.url}/files/download/certificate.tar.xz`, {
                        decompress: false,
                        responseType: 'arraybuffer',
                        auth: {
                            username: 'homelab-viewer',
                            password: getEnv(instance.url, 'HOMELAB_VIEWER_PASSWORD'),
                        },
                    });
                    expect(response.status, 'Response status should be successful').toStrictEqual(200);
                    return response;
                });

                await test.step('Validate response', async () => {
                    const randomDir = (await fsx.mkdtemp(path.join(os.tmpdir(), 'homelab-')))!;
                    try {
                        await fsx.writeFile(path.join(randomDir, 'certificate.tar.xz'), response.data, { encoding: 'binary' });

                        const certificateDir = path.join(randomDir, 'certificate');
                        await fsx.mkdir(certificateDir);
                        await extractTar(path.join(randomDir, 'certificate.tar.xz'), certificateDir);
                        const certificateFile = path.join(randomDir, 'certificate', 'fullchain.pem');

                        expect(fs.existsSync(path.join(certificateDir, 'cert.pem')), 'File cert.pem existence should equal expected value').toStrictEqual(true);
                        expect(fs.existsSync(path.join(certificateDir, 'chain.pem')), 'File chain.pem existence should equal expected value').toStrictEqual(true);
                        expect(fs.existsSync(path.join(certificateDir, 'fullchain.pem')), 'File fullchain.pem existence should equal expected value').toStrictEqual(true);
                        expect(fs.existsSync(path.join(certificateDir, 'privkey.pem')), 'File privkey.pem existence should equal expected value').toStrictEqual(true);
                        expect(fs.existsSync(path.join(certificateDir, 'README')), 'File README existence should equal expected value').toStrictEqual(true);

                        const subprocess = await execa('openssl', ['x509', '-noout', '-subject', '-in', certificateFile]);
                        expect(subprocess.exitCode, 'OpenSSL subject exit code should equal expected value').toStrictEqual(0);
                        const domain = subprocess.stdout.trim().replace(/^subject\s*=\s*CN\s*=\s*/, '');
                        expect(domain, 'Certificate domain should equal expected value').toStrictEqual('*.matejhome.com');

                        const subprocess2 = await execa('openssl', ['x509', '-noout', '-checkend', (60 * 60 * 24 * 30).toFixed(0), '-in', certificateFile]);
                        expect(subprocess2.exitCode, 'OpenSSL validity exit code should equal expected value').toStrictEqual(0);
                    } finally {
                        await fsx.rm(randomDir, { recursive: true, force: true });
                    }
                });
            });
        });
    }
});
