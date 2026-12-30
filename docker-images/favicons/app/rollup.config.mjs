import { builtinModules } from 'node:module';

export default {
    input: 'node_modules/.cache/vite-entrypoint/main.js',
    external: (id) => id.startsWith('node:') || builtinModules.includes(id),
    output: {
        file: `${process.env.ENTRYPOINT_OUTPUT_DIR ?? 'dist'}/main.js`,
        format: 'es',
    },
};
