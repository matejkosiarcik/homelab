import assert from 'node:assert/strict';
import { connect, type AddressInfo } from 'node:net';
import test, { after, before } from 'node:test';
import axios from 'axios';
import { createServer } from '../src/server.ts';

const server = createServer().listen(0, '127.0.0.1');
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
    const response = await axios.post(`${baseUrl}/v1.47/unknown-operation`, {}, {
        proxy: false,
        validateStatus: () => true,
    });
    assert.equal(response.status, 404);
    assert.deepEqual(response.data, { message: 'Not found' });
});

test('Docker Engine API operations have the expected behavior', async () => {
    for (const [method, path, status] of [
        ['get', '/_ping', 200],
        ['head', '/_ping', 200],
        ['post', '/auth', 200],
        ['post', '/build', 501],
        ['post', '/build/prune', 200],
        ['post', '/commit', 201],
        ['get', '/configs', 200],
        ['post', '/configs/create', 201],
        ['delete', '/configs/missing-id', 204],
        ['get', '/configs/missing-id', 404],
        ['post', '/configs/missing-id/update', 200],
        ['post', '/containers/create', 201],
        ['get', '/containers/json', 200],
        ['post', '/containers/prune', 200],
        ['delete', '/containers/missing-id', 204],
        ['get', '/containers/missing-id/archive', 501],
        ['head', '/containers/missing-id/archive', 404],
        ['put', '/containers/missing-id/archive', 501],
        ['post', '/containers/missing-id/attach', 501],
        ['get', '/containers/missing-id/attach/ws', 501],
        ['get', '/containers/missing-id/changes', 404],
        ['post', '/containers/missing-id/exec', 201],
        ['get', '/containers/missing-id/export', 501],
        ['get', '/containers/missing-id/json', 404],
        ['post', '/containers/missing-id/kill', 204],
        ['get', '/containers/missing-id/logs', 501],
        ['post', '/containers/missing-id/pause', 204],
        ['post', '/containers/missing-id/rename', 204],
        ['post', '/containers/missing-id/resize', 200],
        ['post', '/containers/missing-id/restart', 204],
        ['post', '/containers/missing-id/start', 204],
        ['get', '/containers/missing-id/stats', 501],
        ['post', '/containers/missing-id/stop', 204],
        ['get', '/containers/missing-id/top', 404],
        ['post', '/containers/missing-id/unpause', 204],
        ['post', '/containers/missing-id/update', 200],
        ['post', '/containers/missing-id/wait', 200],
        ['get', '/distribution/missing-name/json', 404],
        ['get', '/events', 501],
        ['get', '/exec/missing-id/json', 404],
        ['post', '/exec/missing-id/resize', 200],
        ['post', '/exec/missing-id/start', 501],
        ['post', '/images/create', 501],
        ['get', '/images/get', 501],
        ['get', '/images/json', 200],
        ['post', '/images/load', 501],
        ['post', '/images/prune', 200],
        ['get', '/images/search', 200],
        ['delete', '/images/missing-name', 200],
        ['get', '/images/missing-name/get', 501],
        ['get', '/images/missing-name/attestations', 404],
        ['get', '/images/missing-name/history', 404],
        ['get', '/images/missing-name/json', 404],
        ['post', '/images/missing-name/push', 501],
        ['post', '/images/missing-name/tag', 201],
        ['get', '/info', 200],
        ['get', '/networks', 200],
        ['post', '/networks/create', 201],
        ['post', '/networks/prune', 200],
        ['delete', '/networks/missing-id', 204],
        ['get', '/networks/missing-id', 404],
        ['post', '/networks/missing-id/connect', 200],
        ['post', '/networks/missing-id/disconnect', 200],
        ['get', '/nodes', 200],
        ['delete', '/nodes/missing-id', 200],
        ['get', '/nodes/missing-id', 404],
        ['post', '/nodes/missing-id/update', 200],
        ['get', '/plugins', 200],
        ['post', '/plugins/create', 501],
        ['get', '/plugins/privileges', 200],
        ['post', '/plugins/pull', 501],
        ['delete', '/plugins/missing-name', 200],
        ['post', '/plugins/missing-name/disable', 200],
        ['post', '/plugins/missing-name/enable', 200],
        ['get', '/plugins/missing-name/json', 404],
        ['post', '/plugins/missing-name/push', 501],
        ['post', '/plugins/missing-name/set', 204],
        ['post', '/plugins/missing-name/upgrade', 501],
        ['get', '/secrets', 200],
        ['post', '/secrets/create', 201],
        ['delete', '/secrets/missing-id', 204],
        ['get', '/secrets/missing-id', 404],
        ['post', '/secrets/missing-id/update', 200],
        ['get', '/services', 200],
        ['post', '/services/create', 201],
        ['delete', '/services/missing-id', 200],
        ['get', '/services/missing-id', 404],
        ['get', '/services/missing-id/logs', 501],
        ['post', '/services/missing-id/update', 200],
        ['post', '/session', 501],
        ['get', '/swarm', 404],
        ['post', '/swarm/init', 200],
        ['post', '/swarm/join', 200],
        ['post', '/swarm/leave', 200],
        ['post', '/swarm/unlock', 200],
        ['get', '/swarm/unlockkey', 404],
        ['post', '/swarm/update', 200],
        ['get', '/system/df', 200],
        ['get', '/tasks', 200],
        ['get', '/tasks/missing-id', 404],
        ['get', '/tasks/missing-id/logs', 501],
        ['get', '/version', 200],
        ['get', '/volumes', 200],
        ['post', '/volumes/create', 201],
        ['post', '/volumes/prune', 200],
        ['delete', '/volumes/missing-name', 204],
        ['get', '/volumes/missing-name', 404],
        ['put', '/volumes/missing-name', 200],
    ] as const) {
        const response = await axios.request({
            method,
            proxy: false,
            url: `${baseUrl}/v1.47${path}`,
            validateStatus: () => true,
        });
        assert.equal(response.status, status, `${method.toUpperCase()} ${path}`);
        if (status === 501) {
            assert.deepEqual(response.data, { message: 'Streaming is not supported' }, `${method.toUpperCase()} ${path}`);
        }

        if (status === 404 && method !== 'head') {
            assert.deepEqual(response.data, { message: 'No such resource' }, `${method.toUpperCase()} ${path}`);
        }
    }
});

test('interactive protocol upgrades return HTTP 501', async () => {
    const address = server.address() as AddressInfo;
    const response = await new Promise<string>((resolve, reject) => {
        const socket = connect(address.port, '127.0.0.1', () => {
            socket.write('GET /v1.47/containers/missing/attach/ws HTTP/1.1\r\nHost: localhost\r\nConnection: Upgrade\r\nUpgrade: websocket\r\n\r\n');
        });
        let data = '';
        socket.setEncoding('utf8');
        socket.on('data', (chunk) => {
            data += chunk;
        });
        socket.on('end', () => {
            resolve(data);
        });
        socket.on('error', reject);
    });
    assert.match(response, /^HTTP\/1\.1 501 Not Implemented\r\n/);
});

test('successful mutations do not create resources', async () => {
    const created = await axios.post(`${baseUrl}/v1.47/containers/create`, { Image: 'example' }, { proxy: false });
    assert.equal(created.status, 201);
    assert.equal(created.data.Id, '0'.repeat(64));

    const containers = await axios.get(`${baseUrl}/v1.47/containers/json`, { proxy: false });
    assert.deepEqual(containers.data, []);
    const inspected = await axios.get(`${baseUrl}/v1.47/containers/${created.data.Id}/json`, {
        proxy: false,
        validateStatus: () => true,
    });
    assert.equal(inspected.status, 404);
});
