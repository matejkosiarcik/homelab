import { writeFile } from 'node:fs/promises';
import https from 'node:https';
import { setTimeout as sleep } from 'node:timers/promises';
import axios, { type AxiosRequestConfig } from 'axios';
import { Log } from './log.js';

const appUrl = 'http://app:8123';
const clientId = `${appUrl}/`;
const trustedProxyNetwork = '172.16.0.0/12';
const statusFile = '/homelab/tmpfs/status.txt';
const requestTimeout = 10_000;
const appClient = axios.create({
    baseURL: appUrl,
    timeout: requestTimeout,
    proxy: false,
    validateStatus: () => true,
});

type HttpConfig = {
    [key: string]: unknown;
    trusted_proxies?: string[];
    error?: string | null;
};

type HttpState = {
    stable: HttpConfig;
    pending: HttpConfig | null;
    active_config_type: string;
};

type User = {
    id: string;
    username: string | null;
    name: string;
    is_active: boolean;
    local_only: boolean;
    system_generated: boolean;
    group_ids: string[];
    credentials: unknown[];
};

type DesiredUser = { name: string; username: string; isAdmin: boolean; password: string };

type Socket = {
    command<T>(type: string, fields?: Record<string, unknown>): Promise<T>;
};

type PendingCommand = {
    resolve: (value: unknown) => void;
    reject: (error: Error) => void;
    timeout: NodeJS.Timeout;
    type: string;
};

class SetupError extends Error {}

async function request<T>(
    path: string,
    options: AxiosRequestConfig = {},
): Promise<T> {
    const response = await appClient.request<string>({
        url: path,
        ...options,
        signal: AbortSignal.timeout(requestTimeout),
        responseType: 'text',
    });
    if (response.status < 200 || response.status >= 300) {
        throw new SetupError(
            `Home Assistant ${path} returned HTTP ${response.status}`,
        );
    }
    return JSON.parse(response.data) as T;
}

function postJson<T>(path: string, data: unknown): Promise<T> {
    return request<T>(path, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        data: JSON.stringify(data),
    });
}

async function exchangeCode(code: string): Promise<string> {
    const result = await request<{ access_token?: string }>('/auth/token', {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        data: new URLSearchParams({
            grant_type: 'authorization_code',
            client_id: clientId,
            code,
        }),
    });
    if (!result.access_token)
        throw new SetupError('Home Assistant did not return an access token');
    return result.access_token;
}

async function login(username: string, password: string): Promise<string> {
    const flow = await postJson<{ flow_id?: string }>('/auth/login_flow', {
        client_id: clientId,
        redirect_uri: clientId,
        handler: ['homeassistant', null],
    });
    if (!flow.flow_id)
        throw new SetupError('Home Assistant did not start a login flow');
    const result = await postJson<{ type: string; result?: string }>(
        `/auth/login_flow/${encodeURIComponent(flow.flow_id)}`,
        { client_id: clientId, username, password },
    );
    if (result.type !== 'create_entry' || !result.result) {
        throw new SetupError(
            'Owner login failed or requires an additional authentication step',
        );
    }
    return exchangeCode(result.result);
}

async function waitForOnboarding(): Promise<'create_owner' | 'existing_owner'> {
    Log.info('Checking Home Assistant onboarding');
    const deadline = Date.now() + 300000;
    while (Date.now() < deadline) {
        try {
            const response = await appClient.get<string>('/api/onboarding', {
                timeout: 5000,
                signal: AbortSignal.timeout(5000),
                responseType: 'text',
            });
            if (response.status === 200) {
                const steps = JSON.parse(response.data) as {
                    step: string;
                    done: boolean;
                }[];
                if (!Array.isArray(steps))
                    throw new SetupError(
                        'Invalid Home Assistant onboarding status',
                    );
                const userStep = steps.find((step) => step.step === 'user');
                if (!userStep || typeof userStep.done !== 'boolean') {
                    throw new SetupError(
                        'Home Assistant did not report the onboarding user step',
                    );
                }
                return userStep.done ? 'existing_owner' : 'create_owner';
            }
            if (response.status === 404) {
                const providers = await appClient.get<string>(
                    '/auth/providers',
                    {
                        timeout: 5000,
                        signal: AbortSignal.timeout(5000),
                        responseType: 'text',
                    },
                );
                if (providers.status === 200) {
                    const body = JSON.parse(providers.data) as {
                        providers?: unknown[];
                    };
                    if (Array.isArray(body.providers)) return 'existing_owner';
                }
            }
        } catch (error) {
            if (error instanceof SetupError) throw error;
            // Home Assistant may still be starting
        }
        await sleep(2000);
    }
    throw new SetupError(
        'Timed out waiting for Home Assistant onboarding status',
    );
}

async function ownerToken(owner: DesiredUser): Promise<string> {
    if ((await waitForOnboarding()) === 'existing_owner') {
        Log.info('Owner onboarding is already complete');
        return login(owner.username, owner.password);
    }
    Log.info('Creating the owner account');
    const result = await postJson<{ auth_code?: string }>(
        '/api/onboarding/users',
        {
            name: owner.name,
            username: owner.username,
            password: owner.password,
            client_id: clientId,
            language: 'en',
        },
    );
    if (!result.auth_code)
        throw new SetupError(
            'Home Assistant did not return an onboarding authorization code',
        );
    return exchangeCode(result.auth_code);
}

class HomeAssistantSocket {
    private readonly socket: WebSocket;
    private nextId = 0;
    private readonly pending = new Map<number, PendingCommand>();
    private readonly ready: Promise<void>;

    constructor(token: string) {
        this.socket = new WebSocket(
            `${appUrl.replace('http:', 'ws:')}/api/websocket`,
        );
        this.ready = new Promise<void>((resolve, reject) => {
            const timeout = setTimeout(
                () =>
                    reject(
                        new SetupError('WebSocket authentication timed out'),
                    ),
                requestTimeout,
            );
            this.socket.addEventListener('message', (event) => {
                let message;
                try {
                    message = JSON.parse(event.data);
                } catch {
                    reject(
                        new SetupError(
                            'Invalid Home Assistant WebSocket response',
                        ),
                    );
                    return;
                }
                if (message.type === 'auth_required')
                    this.socket.send(
                        JSON.stringify({ type: 'auth', access_token: token }),
                    );
                if (message.type === 'auth_ok') {
                    clearTimeout(timeout);
                    resolve();
                }
                if (message.type === 'auth_invalid') {
                    clearTimeout(timeout);
                    reject(
                        new SetupError(
                            'Home Assistant rejected the owner access token',
                        ),
                    );
                }
                const pending = this.pending.get(message.id);
                if (message.type === 'result' && pending) {
                    this.pending.delete(message.id);
                    clearTimeout(pending.timeout);
                    if (message.success) pending.resolve(message.result);
                    else
                        pending.reject(
                            new SetupError(
                                `WebSocket ${pending.type} failed: ${message.error?.code || 'unknown error'}`,
                            ),
                        );
                }
            });
            this.socket.addEventListener('close', () => {
                clearTimeout(timeout);
                const error = new Error(
                    'Home Assistant WebSocket disconnected',
                );
                reject(error);
                for (const pending of this.pending.values()) {
                    clearTimeout(pending.timeout);
                    pending.reject(error);
                }
                this.pending.clear();
            });
            this.socket.addEventListener('error', () =>
                reject(new Error('Home Assistant WebSocket connection failed')),
            );
        });
    }

    async command<T>(
        type: string,
        fields: Record<string, unknown> = {},
    ): Promise<T> {
        await this.ready;
        const id = ++this.nextId;
        return new Promise<T>((resolve, reject) => {
            const timeout = setTimeout(() => {
                this.pending.delete(id);
                reject(new Error(`WebSocket ${type} timed out`));
            }, requestTimeout);
            this.pending.set(id, {
                resolve: (value) => resolve(value as T),
                reject,
                timeout,
                type,
            });
            try {
                this.socket.send(JSON.stringify({ id, type, ...fields }));
            } catch (error) {
                clearTimeout(timeout);
                this.pending.delete(id);
                reject(error);
            }
        });
    }

    close() {
        this.socket.close();
    }
}

function configValues(config: HttpConfig): HttpConfig {
    const { created_at, error, error_message, ...values } = config;
    return values;
}

function sameConfig(left: HttpConfig, right: HttpConfig): boolean {
    const canonical = (value: unknown): unknown => {
        if (Array.isArray(value)) return value.map(canonical);
        if (value && typeof value === 'object')
            return Object.fromEntries(
                Object.entries(value)
                    .sort(([a], [b]) => a.localeCompare(b))
                    .map(([key, item]) => [key, canonical(item)]),
            );
        return value;
    };
    return (
        JSON.stringify(canonical(configValues(left))) ===
        JSON.stringify(canonical(configValues(right)))
    );
}

function planProxyConfig(
    state: HttpState,
):
    | { action: 'wait' | 'confirm' | 'none' }
    | { action: 'configure'; config: HttpConfig } {
    const stable = configValues(state.stable);
    const desired = {
        ...stable,
        use_x_forwarded_for: true,
        trusted_proxies: [
            ...new Set([...(stable.trusted_proxies || []), trustedProxyNetwork]),
        ],
    };
    if (state.pending && !state.pending.error) {
        if (!sameConfig(state.pending, desired))
            throw new SetupError(
                'A different HTTP configuration is pending; resolve it in Home Assistant first',
            );
        if (state.active_config_type !== 'pending') return { action: 'wait' };
        return { action: 'confirm' };
    }
    if (sameConfig(stable, desired)) return { action: 'none' };
    return { action: 'configure', config: desired };
}

async function verifyProxy() {
    const domain = process.env['HOMELAB_APP_EXTERNAL_DOMAIN'];
    if (!domain) throw new SetupError('HOMELAB_APP_EXTERNAL_DOMAIN is unset');
    // This routing check sends no credentials and does not rely on the proxy certificate
    const agent = new https.Agent({
        servername: domain,
        rejectUnauthorized: false,
    });
    const deadline = Date.now() + 120000;
    try {
        while (Date.now() < deadline) {
            try {
                const response = await axios.get<string>(
                    'https://apache/auth/providers',
                    {
                        headers: { Host: domain },
                        httpsAgent: agent,
                        timeout: 5000,
                        signal: AbortSignal.timeout(5000),
                        maxRedirects: 0,
                        proxy: false,
                        responseType: 'text',
                        validateStatus: () => true,
                    },
                );
                const data = JSON.parse(response.data) as {
                    providers?: { type: string }[];
                };
                if (
                    response.status === 200 &&
                    data.providers?.some(
                        (provider) => provider.type === 'homeassistant',
                    )
                )
                    return;
            } catch {
                // Apache and its certificate may still be starting
            }
            await sleep(2000);
        }
    } finally {
        agent.destroy();
    }
    throw new SetupError(
        'Could not verify access through Apache; the pending HTTP configuration was not confirmed',
    );
}

async function setupProxy(socket: Socket): Promise<boolean> {
    const state = await socket.command<HttpState>('http/config');
    const plan = planProxyConfig(state);
    if (plan.action === 'wait') return false;
    if (plan.action === 'configure') {
        Log.info('Applying trusted proxy settings');
        await socket.command('http/config/configure', { config: plan.config });
        return false;
    }
    if (plan.action === 'confirm') {
        Log.info('Verifying Apache before confirming HTTP settings');
        await verifyProxy();
        await socket.command('http/config/promote');
    }
    return true;
}

async function setupUsers(socket: Socket, users: DesiredUser[], ownerId: string): Promise<void> {
    const existing = await socket.command<User[]>('config/auth/list');
    for (const account of existing) {
        if (account.system_generated || account.local_only) continue;
        Log.info(`Enabling local access only for ${account.name}`);
        await socket.command('config/auth/update', {
            user_id: account.id,
            local_only: true,
        });
        account.local_only = true;
    }
    for (const user of users) {
        const matches = existing.filter(
            (item) => item.username === user.username,
        );
        if (matches.length > 1)
            throw new SetupError(
                `Multiple users have username ${user.username}`,
            );
        if (matches.length === 1) {
            if (
                !matches[0].is_active ||
                matches[0].group_ids.includes('system-admin') !== user.isAdmin
            ) {
                throw new SetupError(
                    `Existing user ${user.username} has an unexpected role or is inactive`,
                );
            }
            if (matches[0].name !== user.name) {
                Log.info(`Updating display name for ${user.username}`);
                await socket.command('config/auth/update', {
                    user_id: matches[0].id,
                    name: user.name,
                });
                matches[0].name = user.name;
            }
            if (matches[0].id !== ownerId) {
                Log.info(`Updating password for ${user.username}`);
                await socket.command('config/auth_provider/homeassistant/admin_change_password', {
                    user_id: matches[0].id,
                    password: user.password,
                });
            }
            Log.info(`User ${user.username} already exists`);
            continue;
        }
        const incomplete = existing.filter(
            (item) =>
                !item.username &&
                !item.system_generated &&
                (item.name === user.name || item.name === user.username) &&
                item.credentials.length === 0,
        );
        const conflicts = existing.filter(
            (item) =>
                (item.name === user.name || item.name === user.username) &&
                !incomplete.includes(item),
        );
        if (incomplete.length > 1 || conflicts.length)
            throw new SetupError(
                `Cannot safely identify user ${user.username}`,
            );
        let account = incomplete[0];
        if (!account) {
            Log.info(`Creating user ${user.username}`);
            const result = await socket.command<{ user: User }>(
                'config/auth/create',
                {
                    name: user.name,
                    group_ids: [user.isAdmin ? 'system-admin' : 'system-users'],
                    local_only: true,
                },
            );
            account = result.user;
            existing.push(account);
        } else if (
            !account.is_active ||
            account.group_ids.includes('system-admin') !== user.isAdmin
        ) {
            throw new SetupError(
                `Incomplete user ${user.username} has an unexpected role or is inactive`,
            );
        }
        if (account.name !== user.name) {
            await socket.command('config/auth/update', {
                user_id: account.id,
                name: user.name,
            });
            account.name = user.name;
        }
        await socket.command('config/auth_provider/homeassistant/create', {
            user_id: account.id,
            username: user.username,
            password: user.password,
        });
        account.username = user.username;
    }
}

async function waitForCore(token: string): Promise<void> {
    const deadline = Date.now() + 180000;
    while (Date.now() < deadline) {
        try {
            const result = await request<{ state: string }>('/api/core/state', {
                headers: { Authorization: `Bearer ${token}` },
            });
            if (result.state === 'RUNNING') return;
        } catch (error) {
            if (
                error instanceof SetupError &&
                error.message.includes('HTTP 401')
            )
                throw error;
        }
        await sleep(2000);
    }
    throw new SetupError(
        'Timed out waiting for Home Assistant to finish starting',
    );
}

async function waitForApp(): Promise<void> {
    Log.info('Waiting for the Home Assistant app');
    const deadline = Date.now() + 300000;
    while (Date.now() < deadline) {
        try {
            const response = await appClient.get('/', {
                maxRedirects: 0,
                timeout: 5000,
                signal: AbortSignal.timeout(5000),
                responseType: 'text',
            });
            if (
                response.status === 200 ||
                (response.status === 302 &&
                    response.headers['location'] === '/onboarding.html')
            ) {
                Log.info('Home Assistant app is ready');
                return;
            }
        } catch {
            // Home Assistant may still be starting
        }
        await sleep(2000);
    }
    throw new SetupError('Timed out waiting for Home Assistant');
}

async function main(): Promise<void> {
    await writeFile(statusFile, 'starting\n', { mode: 0o644 });
    const userConfigs = [
        ['Matej', 'matej', true, 'USER_MATEJ_PASSWORD'],
        ['Homelab Admin', 'homelab-admin', true, 'USER_HOMELAB_ADMIN_PASSWORD'],
        ['Homelab Viewer', 'homelab-viewer', false, 'USER_HOMELAB_VIEWER_PASSWORD'],
        ['Homelab Test', 'homelab-test', false, 'USER_HOMELAB_TEST_PASSWORD'],
        ['Monika', 'monika', false, 'USER_MONIKA_PASSWORD'],
    ] as const;
    const users = userConfigs.map(([name, username, isAdmin, variable]) => {
        const password = process.env[variable];
        if (!password) throw new SetupError(`${variable} is unset`);
        return { name, username, isAdmin, password };
    });
    const token = await ownerToken(users[0]);
    await waitForCore(token);
    const deadline = Date.now() + 180000;
    while (Date.now() < deadline) {
        const socket = new HomeAssistantSocket(token);
        try {
            const currentUser = await socket.command<{ id: string; is_owner: boolean }>(
                'auth/current_user',
            );
            if (!currentUser.is_owner)
                throw new SetupError(
                    'The configured matej account is not the Home Assistant owner',
                );
            if (!(await setupProxy(socket))) {
                socket.close();
                await sleep(5000);
                await waitForApp();
                await waitForCore(token);
                continue;
            }
            await setupUsers(socket, users, currentUser.id);
            await writeFile(statusFile, 'started\n', { mode: 0o644 });
            Log.info('Setup successful');
            return;
        } catch (error) {
            if (error instanceof SetupError) throw error;
            Log.info('Waiting for Home Assistant to reconnect');
            await sleep(2000);
        } finally {
            socket.close();
        }
    }
    throw new SetupError('HTTP configuration was not active after restart');
}

(async () => {
    try {
        await main();

    } catch (error) {
        Log.error(error instanceof Error ? error.message : String(error));
    }

    // Sleep forever
    while (true) {
        await sleep(Math.pow(2, 31) - 1);
    }
})();
