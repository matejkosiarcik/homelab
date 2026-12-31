import { createServer as createHttpServer } from 'node:http';
import { createApp } from './app.ts';

export function createServer() {
    const server = createHttpServer(createApp());

    server.on('upgrade', (_request, socket) => {
        socket.end('HTTP/1.1 501 Not Implemented\r\nConnection: close\r\nContent-Length: 0\r\n\r\n');
    });

    return server;
}
