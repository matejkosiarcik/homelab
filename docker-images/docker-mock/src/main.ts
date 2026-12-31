import { createApp } from './app.ts';

const app = createApp();

app.listen(2375, '0.0.0.0', () => {
    console.log('Docker mock listening on port 2375');
});
