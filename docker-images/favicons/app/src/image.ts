import fs from 'node:fs/promises';
import { initWasm, Resvg } from '@resvg/resvg-wasm';
import { decodeIco, encodeIco } from 'icojs';
import { Jimp } from 'jimp';

let svgRenderer: Promise<void> | undefined;

async function extractLargestPngFromIco(icoImage: Buffer): Promise<Buffer> {
    const images = await decodeIco(icoImage, 'image/png');
    const largest = images.toSorted((a, b) => b.width * b.height - a.width * a.height)[0];
    if (!largest) {
        throw new Error('No image extracted from ICO');
    }

    return Buffer.from(largest.buffer);
}

export async function convertPngToPng(pngImage: Buffer): Promise<Buffer> {
    const image = await Jimp.read(pngImage);
    if (image.width > 64 || image.height > 64) {
        image.scaleToFit({ w: 64, h: 64 });
    }

    return await image.getBuffer('image/png');
}

export async function convertIcoToPng(icoImage: Buffer): Promise<Buffer> {
    return await convertPngToPng(await extractLargestPngFromIco(icoImage));
}

export async function convertPngToIco(pngImage: Buffer): Promise<Buffer> {
    const image = await Jimp.read(pngImage);
    const pngs: Buffer[] = [];
    for (const size of [32, 16]) {
        if (image.width < size || image.height < size) {
            continue;
        }

        pngs.push(await image.clone().scaleToFit({ w: size, h: size }).getBuffer('image/png'));
    }

    if (pngs.length === 0) {
        pngs.push(pngImage);
    }

    return Buffer.from(await encodeIco(pngs.map(buffer => ({ buffer }))));
}

export async function convertIcoToIco(icoImage: Buffer): Promise<Buffer> {
    return await convertPngToIco(await extractLargestPngFromIco(icoImage));
}

export async function convertSvgToPng(svgImage: Buffer): Promise<Buffer> {
    svgRenderer ??= fs.readFile('resvg.wasm').then(data => initWasm(data));
    await svgRenderer;
    const original = new Resvg(svgImage, { font: { loadSystemFonts: false } });
    const zoom = 64 / Math.min(original.width, original.height);
    original.free();
    const renderer = new Resvg(svgImage, { fitTo: { mode: 'zoom', value: zoom }, font: { loadSystemFonts: false } });
    const rendered = renderer.render();
    try {
        const image = await Jimp.read(Buffer.from(rendered.asPng()));
        image.crop({ x: Math.floor((image.width - 64) / 2), y: Math.floor((image.height - 64) / 2), w: 64, h: 64 });
        return await image.getBuffer('image/png');
    } finally {
        rendered.free();
        renderer.free();
    }
}

export async function convertSvgToIco(svgImage: Buffer): Promise<Buffer> {
    return await convertPngToIco(await convertSvgToPng(svgImage));
}
