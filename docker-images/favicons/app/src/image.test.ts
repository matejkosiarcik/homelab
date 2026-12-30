import assert from 'node:assert/strict';
import { copyFile, mkdtemp, readFile, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test, { after, before } from 'node:test';
import { decodeIco } from 'icojs';
import { Jimp } from 'jimp';
import { convertIcoToIco, convertIcoToPng, convertPngToIco, convertPngToPng, convertSvgToIco, convertSvgToPng } from './image.ts';

const projectDir = process.cwd();
let testDir: string;

before(async () => {
    testDir = await mkdtemp(path.join(os.tmpdir(), 'favicons-test-'));
    await copyFile(path.join(projectDir, 'node_modules/@resvg/resvg-wasm/index_bg.wasm'), path.join(testDir, 'resvg.wasm'));
    process.chdir(testDir);
});

after(async () => {
    process.chdir(projectDir);
    await rm(testDir, { recursive: true, force: true });
});

for (const [type, toPng, toIco] of [
    ['ico', convertIcoToPng, convertIcoToIco],
    ['png', convertPngToPng, convertPngToIco],
    ['svg', convertSvgToPng, convertSvgToIco],
] as const) {
    test(`${type} conversion produces readable PNG and ICO images`, async () => {
        const source = await readFile(path.join(projectDir, `test-icons/test.${type}`));
        const png = await Jimp.read(await toPng(source));
        assert.ok(png.width <= 64 && png.height <= 64);
        const frames = await decodeIco(await toIco(source));
        assert.ok(frames.length > 0);
        assert.ok(frames.every(frame => frame.width <= 32 && frame.height <= 32));
        if (type === 'svg') {
            assert.equal(png.width, 64);
            assert.equal(png.height, 64);
            assert.equal(png.getPixelColor(32, 32), 0x3877d6ff);
        }
    });
}

test('PNG conversion preserves small images and their transparency', async () => {
    const source = new Jimp({ width: 8, height: 4, color: 0xff000080 });
    const bytes = await source.getBuffer('image/png');
    const result = await Jimp.read(await convertPngToPng(bytes));
    assert.equal(result.width, 8);
    assert.equal(result.height, 4);
    assert.equal(result.getPixelColor(0, 0), 0xff000080);
    const frames = await decodeIco(await convertPngToIco(bytes));
    assert.equal(frames[0]?.width, 8);
    assert.equal(frames[0]?.height, 4);
});
