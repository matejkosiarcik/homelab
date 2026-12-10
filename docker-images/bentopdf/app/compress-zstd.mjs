import { createReadStream, createWriteStream } from 'node:fs';
import { readdir, rm, stat, utimes } from 'node:fs/promises';
import path from 'node:path';
import { pipeline } from 'node:stream/promises';
import { createZstdCompress } from 'node:zlib';

const root = process.argv[2];
if (!root) {
    throw new Error('Usage: compress-zstd.mjs DIST_DIRECTORY');
}

const files = [];
async function collect(directory) {
    for (const entry of await readdir(directory, { withFileTypes: true })) {
        const entryPath = path.join(directory, entry.name);
        if (entry.isDirectory()) {
            await collect(entryPath);
        } else if (entry.isFile() && entry.name.endsWith('.br')) {
            files.push(entryPath.slice(0, -3));
        }
    }
}

await collect(root);

let written = 0;
async function worker() {
    for (let file = files.pop(); file; file = files.pop()) {
        let original;
        try {
            original = await stat(file);
        } catch (error) {
            if (error.code === 'ENOENT') continue;
            throw error;
        }
        if (!original.isFile()) continue;

        const compressed = `${file}.zst`;
        await pipeline(createReadStream(file), createZstdCompress(), createWriteStream(compressed));
        if ((await stat(compressed)).size >= original.size) {
            await rm(compressed);
        } else {
            await utimes(compressed, original.atime, original.mtime);
            written++;
        }
    }
}

await Promise.all(Array.from({ length: 4 }, worker));
if (written === 0) {
    throw new Error('No Zstandard assets were generated');
}
console.log(`Generated ${written} Zstandard assets`);
