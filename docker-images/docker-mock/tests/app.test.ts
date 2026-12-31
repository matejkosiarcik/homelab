import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test, { after, before } from 'node:test';
import axios from 'axios';
import { createApp } from '../src/app.ts';

const server = createApp().listen(0, '127.0.0.1');
let baseUrl: string;

before(async () => {
    await new Promise<void>((resolve) => {
        server.once('listening', resolve);
    });
    const address = server.address() as AddressInfo;
    baseUrl = `http://127.0.0.1:${address.port}`;
});

after(async () => {
    await new Promise<void>((resolve, reject) => {
        server.close((error) => {
            if (error) {
                reject(error);
            } else {
                resolve();
            }
        });
    });
});

test('Docker connection and inventory endpoints return an empty host', async () => {
    const version = await axios.get(`${baseUrl}/version`, { proxy: false });
    assert.equal(version.data.ApiVersion, '1.47');
    assert.equal((await axios.get(`${baseUrl}/v1.47/_ping`, { proxy: false })).data, 'OK');

    for (const [path, expected] of [
        ['/containers/json?all=1', []],
        ['/images/json', []],
        ['/networks', []],
        ['/volumes', { Volumes: [], Warnings: [] }],
        ['/system/df', { BuildCache: [], BuilderSize: 0, Containers: [], Images: [], LayersSize: 0, Volumes: [] }],
    ] as const) {
        const response = await axios.get(`${baseUrl}/v1.47${path}`, { proxy: false });
        assert.deepEqual(response.data, expected);
    }
});

test('prune requests return empty successful results', async () => {
    for (const [path, expected] of [
        ['/containers/prune', { ContainersDeleted: [], SpaceReclaimed: 0 }],
        ['/images/prune', { ImagesDeleted: [], SpaceReclaimed: 0 }],
        ['/networks/prune', { NetworksDeleted: [] }],
        ['/volumes/prune', { SpaceReclaimed: 0, VolumesDeleted: [] }],
        ['/build/prune', { CachesDeleted: [], SpaceReclaimed: 0 }],
    ] as const) {
        const response = await axios.post(`${baseUrl}/v1.47${path}`, null, {
            params: { filters: JSON.stringify({ until: ['24h'] }) },
            proxy: false,
        });
        assert.deepEqual(response.data, expected);
    }
});

test('unsupported Docker operations fail', async () => {
    const response = await axios.post(`${baseUrl}/v1.47/containers/create`, {}, {
        proxy: false,
        validateStatus: () => true,
    });
    assert.equal(response.status, 404);
    assert.deepEqual(response.data, { message: 'Not found' });
});
