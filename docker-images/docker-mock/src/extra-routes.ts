import type { Router } from 'express';

const emptyId = '0'.repeat(64);

export function addExtraRoutes(docker: Router) {
    // List resources on the empty daemon
    docker.get([
        '/configs',
        '/images/search',
        '/nodes',
        '/plugins',
        '/plugins/privileges',
        '/secrets',
        '/services',
        '/tasks',
    ], (_request, response) => {
        response.json([]);
    });

    docker.get('/info', (_request, response) => {
        response.json({
            Architecture: 'unknown',
            Containers: 0,
            ContainersPaused: 0,
            ContainersRunning: 0,
            ContainersStopped: 0,
            ID: emptyId,
            Images: 0,
            MemTotal: 0,
            NCPU: 0,
            Name: 'docker-mock',
            OSType: 'linux',
            ServerVersion: '27.0.0',
            Swarm: { LocalNodeState: 'inactive' },
        });
    });

    // Reject streaming requests without establishing a stream
    docker.head('/containers/:id/archive', (_request, response) => {
        response.sendStatus(404);
    });

    docker.get([
        '/containers/:id/archive',
        '/containers/:id/attach/ws',
        '/containers/:id/export',
        '/containers/:id/logs',
        '/containers/:id/stats',
        '/events',
        '/images/:name/get',
        '/images/get',
        '/services/:id/logs',
        '/tasks/:id/logs',
    ], (_request, response) => {
        response.status(501).json({ message: 'Streaming is not supported' });
    });

    docker.post([
        '/build',
        '/containers/:id/attach',
        '/exec/:id/start',
        '/images/:name/push',
        '/images/create',
        '/images/load',
        '/plugins/:name/push',
        '/plugins/:name/upgrade',
        '/plugins/create',
        '/plugins/pull',
        '/session',
    ], (_request, response) => {
        response.status(501).json({ message: 'Streaming is not supported' });
    });

    docker.put('/containers/:id/archive', (_request, response) => {
        response.status(501).json({ message: 'Streaming is not supported' });
    });

    // Report resources as absent without creating persistent state
    docker.get([
        '/configs/:id',
        '/containers/:id/changes',
        '/containers/:id/json',
        '/containers/:id/top',
        '/distribution/:name/json',
        '/exec/:id/json',
        '/images/:name/attestations',
        '/images/:name/history',
        '/images/:name/json',
        '/networks/:id',
        '/nodes/:id',
        '/plugins/:name/json',
        '/secrets/:id',
        '/services/:id',
        '/swarm',
        '/swarm/unlockkey',
        '/tasks/:id',
        '/volumes/:name',
    ], (_request, response) => {
        response.status(404).json({ message: 'No such resource' });
    });

    // Return empty successful results for no-op creation and updates
    docker.post('/containers/create', (_request, response) => {
        response.status(201).json({ Id: emptyId, Warnings: [] });
    });

    docker.post('/containers/:id/exec', (_request, response) => {
        response.status(201).json({ Id: emptyId });
    });

    docker.post('/containers/:id/update', (_request, response) => {
        response.json({ Warnings: [] });
    });

    docker.post('/containers/:id/wait', (_request, response) => {
        response.json({ Error: null, StatusCode: 0 });
    });

    docker.post('/commit', (_request, response) => {
        response.status(201).json({ Id: `sha256:${emptyId}` });
    });

    docker.post('/volumes/create', (_request, response) => {
        response.status(201).json({ Driver: 'local', Labels: {}, Mountpoint: '', Name: '', Options: {}, Scope: 'local' });
    });

    docker.post('/networks/create', (_request, response) => {
        response.status(201).json({ Id: emptyId, Warning: '' });
    });

    docker.post([
        '/configs/create',
        '/secrets/create',
    ], (_request, response) => {
        response.status(201).json({ ID: emptyId });
    });

    docker.post('/services/create', (_request, response) => {
        response.status(201).json({ ID: emptyId, Warnings: [] });
    });

    docker.post('/services/:id/update', (_request, response) => {
        response.json({ Warnings: [] });
    });

    docker.post('/swarm/init', (_request, response) => {
        response.json(emptyId);
    });

    docker.post('/auth', (_request, response) => {
        response.json({ IdentityToken: '', Status: 'Login Succeeded' });
    });

    docker.post('/images/:name/tag', (_request, response) => {
        response.sendStatus(201);
    });

    docker.delete('/images/:name', (_request, response) => {
        response.json([]);
    });

    docker.post([
        '/containers/:id/kill',
        '/containers/:id/pause',
        '/containers/:id/rename',
        '/containers/:id/restart',
        '/containers/:id/start',
        '/containers/:id/stop',
        '/containers/:id/unpause',
        '/plugins/:name/set',
    ], (_request, response) => {
        response.sendStatus(204);
    });

    docker.delete([
        '/configs/:id',
        '/containers/:id',
        '/networks/:id',
        '/secrets/:id',
        '/volumes/:name',
    ], (_request, response) => {
        response.sendStatus(204);
    });

    docker.delete([
        '/nodes/:id',
        '/plugins/:name',
        '/services/:id',
    ], (_request, response) => {
        response.status(200).end();
    });

    docker.post([
        '/configs/:id/update',
        '/containers/:id/resize',
        '/exec/:id/resize',
        '/networks/:id/connect',
        '/networks/:id/disconnect',
        '/nodes/:id/update',
        '/plugins/:name/disable',
        '/plugins/:name/enable',
        '/secrets/:id/update',
        '/swarm/join',
        '/swarm/leave',
        '/swarm/unlock',
        '/swarm/update',
    ], (_request, response) => {
        response.status(200).end();
    });

    docker.put('/volumes/:name', (_request, response) => {
        response.status(200).end();
    });
}
