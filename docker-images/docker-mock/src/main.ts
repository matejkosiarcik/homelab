import { createServer } from './server.ts';

const server = createServer();

server.listen(2375, '0.0.0.0', () => {
    console.log('Docker mock listening on port 2375');
});
