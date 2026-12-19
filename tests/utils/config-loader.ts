import fsx from 'node:fs/promises';
import _ from 'lodash';
import YAML from 'yaml';

function isYamlMapping(value: unknown): value is Record<string, unknown> {
    return _.isPlainObject(value);
}

async function readYamlFile(filePath: string): Promise<Record<string, unknown>> {
    const document = YAML.parseDocument(await fsx.readFile(filePath, { encoding: 'utf8', signal: AbortSignal.timeout(5000) }));
    if (document.errors.length > 0) {
        throw new Error(`Could not parse ${filePath}: ${document.errors.map((error) => error.message).join('\n')}`);
    }

    const value: unknown = document.toJS();
    if (!isYamlMapping(value)) {
        throw new Error(`Expected a YAML mapping in ${filePath}`);
    }
    return value;
}

function readConfigString(rawConfig: Record<string, unknown>, property: string[]): string | undefined {
    if (property.length === 0) {
        throw new Error(`Expected a property path`);
    }

    let value: unknown = rawConfig;
    for (const [index, key] of property.entries()) {
        if (value === undefined || value === null) {
            return undefined;
        }
        if (!isYamlMapping(value)) {
            throw new Error(`Expected ${property.slice(0, index).join('.')} to be a mapping`);
        }
        value = value[key];
    }

    if (value === undefined || value === null || value === '' || value === 'null' || value === 'undefined') {
        return undefined;
    }
    if (typeof value !== 'string' && typeof value !== 'number' && typeof value !== 'boolean') {
        throw new Error(`Expected ${property.join('.')} to be a scalar`);
    }
    return String(value);
}

function readRequiredConfigString(rawConfig: Record<string, unknown>, property: string[]): string {
    const value = readConfigString(rawConfig, property);
    if (value === undefined) {
        throw new Error(`Missing ${property.join('.')}`);
    }
    return value;
}

export async function readAppConfig(configPath: string): Promise<AppConfig> {
    const config = await readYamlFile(configPath);
    return {
        app: {
            fullname: readConfigString(config, ['app', 'fullname']),
            type: readConfigString(config, ['app', 'type']),
            variant: readConfigString(config, ['app', 'variant']),
        },
        network: {
            domain: readConfigString(config, ['network', 'domain']),
            ip: readRequiredConfigString(config, ['network', 'ip']),
        },
    };
}

export async function readComposeConfig(configPath: string): Promise<ComposeConfig> {
    const config = await readYamlFile(configPath);
    return {
        app: {
            name: readRequiredConfigString(config, ['app', 'name']),
        },
    };
}

export async function readServerConfig(configPath: string): Promise<ServerConfig> {
    const config = await readYamlFile(configPath);
    return {
        server: {
            name: readRequiredConfigString(config, ['server', 'name']),
        },
    };
}
