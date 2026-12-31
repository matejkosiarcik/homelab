import express from 'express';
import { addExtraRoutes } from './extra-routes.ts';

export function createApp() {
    const app = express();
    const docker = express.Router();

    docker.get('/', (_request, response) => {
        response.sendStatus(200);
    });

    docker.get('/version', (_request, response) => {
        response.json({
            ApiVersion: '1.47',
            MinAPIVersion: '1.24',
            Version: '27.0.0',
        });
    });

    docker.get('/_ping', (_request, response) => {
        response.type('text/plain').send('OK');
    });

    docker.get('/containers/json', (_request, response) => {
        response.json([]);
    });

    docker.get('/images/json', (_request, response) => {
        response.json([]);
    });

    docker.get('/networks', (_request, response) => {
        response.json([]);
    });

    docker.get('/volumes', (_request, response) => {
        response.json({ Volumes: [], Warnings: [] });
    });

    docker.get('/system/df', (_request, response) => {
        response.json({
            BuildCache: [],
            BuilderSize: 0,
            Containers: [],
            Images: [],
            LayersSize: 0,
            Volumes: [],
        });
    });

    docker.post('/containers/prune', (_request, response) => {
        response.json({ ContainersDeleted: [], SpaceReclaimed: 0 });
    });

    docker.post('/images/prune', (_request, response) => {
        response.json({ ImagesDeleted: [], SpaceReclaimed: 0 });
    });

    docker.post('/networks/prune', (_request, response) => {
        response.json({ NetworksDeleted: [] });
    });

    docker.post('/volumes/prune', (_request, response) => {
        response.json({ SpaceReclaimed: 0, VolumesDeleted: [] });
    });

    docker.post('/build/prune', (_request, response) => {
        response.json({ CachesDeleted: [], SpaceReclaimed: 0 });
    });

    addExtraRoutes(docker);

    app.use(/^\/v\d+\.\d+(?=\/|$)/, docker);
    app.use(docker);
    app.use((_request, response) => {
        response.status(404).json({ message: 'Not found' });
    });

    return app;
}
