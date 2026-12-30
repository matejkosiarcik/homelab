import { defineConfig } from 'vite';

export default defineConfig({
    ssr: {
        noExternal: true,
    },
    build: {
        outDir: 'node_modules/.cache/vite-entrypoint',
        emptyOutDir: true,
        minify: false,
        rollupOptions: {
            output: {
                entryFileNames: 'main.js',
                format: 'es',
                codeSplitting: false,
            },
        },
    },
});
