import express from 'express';

const app = express();

app.get('/', (_request, response) => {
    response.sendStatus(200);
});

app.listen(2375, '0.0.0.0', () => {
    console.log('Docker mock listening on port 2375');
});
