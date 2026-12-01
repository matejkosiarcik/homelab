import fs from 'node:fs';
import axios, { AxiosError } from 'axios';
import dotevn from 'dotenv';
import express, { type Request, type Response } from 'express';
import sodium from 'libsodium-wrappers';
import { Log } from './log.ts';

if (fs.existsSync('.env')) {
    dotevn.config({ path: '.env', quiet: true });
}

const keyEnv = process.env['SECRET_KEY']!;
if (!keyEnv) {
    throw new Error('SECRET_KEY unset');
}

const app = express();
app.use(express.json())

// Healthcheck
app.get('/.health', (_: Request, response: Response) => {
    response.sendStatus(200);
});

type EncryptedPayload = {
    _type: 'encrypted',
    data: string,
};

async function decryptPayload(input: string): Promise<string> {
    await sodium.ready;
    const unsanitizedText = input.replaceAll('\\/', '/');
    const payload = Buffer.from(unsanitizedText, 'base64');
    if (payload.length < sodium.crypto_secretbox_NONCEBYTES) {
        throw new Error('Encrypted payload is too short');
    }
    const nonce = new Uint8Array(payload.subarray(0, sodium.crypto_secretbox_NONCEBYTES));
    const cipher = new Uint8Array(payload.subarray(sodium.crypto_secretbox_NONCEBYTES));

    // Private key - padded to 32 bytes
    const keyRawBuffer = Buffer.from(keyEnv, 'ascii');
    const key = Buffer.alloc(32);
    keyRawBuffer.copy(key, 0, 0, Math.min(keyRawBuffer.length, 32));

    const decryptedText = sodium.crypto_secretbox_open_easy(
        cipher,
        nonce,
        key,
        'text'
    );

    if (decryptedText === null) {
        throw new Error('Could not authenticate encrypted payload');
    }
    return decryptedText;
}

app.post(['/pub', '/api/v1/owntracks/points'], async (request: Request, response: Response) => {
    try {
        const body = request.body as EncryptedPayload;
        if (body._type !== 'encrypted') {
            throw new Error(`Unknown request type: ${body._type}`);
        }

        const headers: Record<string, string> = {};
        for (const [key, value] of Object.entries(request.headers)) {
            if (typeof value !== 'string') {
                continue
            }
            if (key.toLowerCase().startsWith('x-') || key.toLowerCase() === 'user-agent') {
                headers[key] = `${value}`;
            }
        }
        headers['host'] = 'dawarich.matejhome.com';

        const decryptedText = await decryptPayload(body.data);
        const decryptedData = JSON.parse(decryptedText);
        const host = (() => {
            switch (process.env['HOMELAB_APP_TYPE']) {
                case 'dawarich': return 'app:3000';
                default: throw new Error(`Unknown app ${process.env['HOMELAB_APP_TYPE']}`);
            }
        })();
        const url = `http://${host}${request.url.replace(/^https?:\/\/.+?\//, '')}`;

        const axiosResponse = await axios.post(url, decryptedData, { headers: headers, responseType: 'arraybuffer' });

        const responseData = Buffer.from(axiosResponse.data).toString('utf8');

        if (axiosResponse.status !== 200) {
            Log.error(`Error ${axiosResponse.status} from ${axiosResponse.config.method} ${axiosResponse.config.url}: ${responseData}`);
        }

        Log.info(`Forwarding value: ${JSON.stringify(decryptedData)}`);

        response.status(axiosResponse.status);
        response.send(axiosResponse.data);
    } catch (error) {
        let errorDescription = 'Server error: ' + (error instanceof Error ? error.name : `${error}`);
        if (error instanceof AxiosError) {
            errorDescription += `\nStatus: ${error.status ?? 0}\n${JSON.stringify(error.config ?? {}, null, 2)}`;
        }
        Log.error(errorDescription);
        response.sendStatus(500);
    }
});

app.listen(8080, () => {
    Log.info('Server started.');
});

process.on('SIGTERM', () => {
    process.exit(0);
});
