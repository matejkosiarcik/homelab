import { defineConfig } from 'vite';

export default defineConfig({
    resolve: {
        alias: [
            {
                find: /^moment$/,
                replacement: 'moment/moment.js',
            },
        ],
    },
    ssr: {
        noExternal: true,
    },
    build: {
        outDir: 'node_modules/.cache/vite-entrypoint',
        emptyOutDir: true,
        minify: false,
        rollupOptions: {
            external: [
                '@sequelize/db2',
                '@sequelize/db2-ibmi',
                '@sequelize/mariadb',
                '@sequelize/mssql',
                '@sequelize/mysql',
                '@sequelize/oracle',
                '@sequelize/snowflake',
                '@sequelize/sqlite3',
            ],
            output: {
                entryFileNames: 'main.js',
                format: 'es',
                codeSplitting: false,
            },
        },
    },
});
