type AppInstance = {
    enabled?: boolean;
    title: string;
    url: string | {
        api: string;
        ui: string;
    };
};

type App = {
    forceHttps?: boolean;
    instances: AppInstance[];
    title: string;
};

export const apps = {
    actualbudget: {
        title: 'ActualBudget',
        instances: [
            { url: 'https://actualbudget.matejhome.com', title: 'Main' },
        ],
    },
    adventurelog: {
        title: 'AdventureLog',
        instances: [
            { url: 'https://adventurelog.matejhome.com', title: 'Main', },
        ],
    },
    bentopdf: {
        title: 'BentoPDF',
        instances: [
            { url: 'https://bentopdf.matejhome.com', title: 'Main' },
        ],
    },
    certbot: {
        title: 'Certbot',
        instances: [
            { url: 'https://certbot.matejhome.com', title: 'Main' },
        ],
    },
    changedetection: {
        title: 'Changedetection',
        instances: [
            { url: 'https://changedetection.matejhome.com', title: 'Main' },
        ],
    },
    crossroad: {
        title: 'Crossroad',
        instances: [
            { url: 'https://dockerstats.matejhome.com', title: 'DockerStats' },
            { url: 'https://dozzleagent.matejhome.com', title: 'DozzleAgent' },
            { url: 'https://gatus.matejhome.com', title: 'Gatus' },
            { url: 'https://kiwix.matejhome.com', title: 'Kiwix' },
            { url: 'https://nodeexporter.matejhome.com', title: 'NodeExporter' },
            { url: 'https://pihole.matejhome.com', title: 'PiHole' },
            { url: 'https://unbound.matejhome.com', title: 'Unbound' },
            { url: 'https://uptimekuma.matejhome.com', title: 'Uptime Kuma' },
            { url: 'https://vnc.matejhome.com', title: 'VNC' },
        ],
    },
    dawarich: {
        title: 'Dawarich',
        instances: [
            { url: 'https://dawarich.matejhome.com', title: 'Main' },
        ],
    },
    dockercache: {
        title: 'DockerCache',
        instances: [
            { url: 'https://dockercache-dockerhub.matejhome.com', title: 'DockerHub' },
        ],
    },
    dockerstats: {
        title: 'DockerStats',
        instances: [
            { url: 'https://dockerstats-odroid-h3.matejhome.com', title: 'Odroid H3' },
            { url: 'https://dockerstats-odroid-h4-ultra.matejhome.com', title: 'Odroid H4 Ultra' },
            { url: 'https://dockerstats-raspberry-pi-4b-2g.matejhome.com', title: 'Raspberry Pi 4B 2GB' },
            { url: 'https://dockerstats-raspberry-pi-4b-4g.matejhome.com', title: 'Raspberry Pi 4B 4GB' },
        ],
    },
    donetick: {
        title: 'DoneTick',
        instances: [
            { url: 'https://donetick.matejhome.com', title: 'Main' },
        ],
    },
    dozzle: {
        title: 'Dozzle',
        instances: [
            { url: 'https://dozzle.matejhome.com', title: 'Server' },
        ],
    },
    dozzleagent: {
        title: 'Dozzle Agent',
        instances: [
            { url: 'tcp://dozzleagent-odroid-h3.matejhome.com', title: 'Odroid H3' },
            { url: 'tcp://dozzleagent-odroid-h4-ultra.matejhome.com', title: 'Odroid H4 Ultra' },
            { url: 'tcp://dozzleagent-raspberry-pi-4b-2g.matejhome.com', title: 'Raspberry Pi 4B 2GB' },
            { url: 'tcp://dozzleagent-raspberry-pi-4b-4g.matejhome.com', title: 'Raspberry Pi 4B 4GB' },
        ],
    },
    gatus: {
        title: 'Gatus',
        instances: [
            { url: 'https://gatus-1.matejhome.com', title: '1' },
            { url: 'https://gatus-2.matejhome.com', title: '2' },
        ],
    },
    gitcache: {
        title: 'Git Cache',
        instances: [
            // TODO: Re-enable or use nexus
            { url: 'https://gitcache-github.matejhome.com', title: 'GitHub', enabled: false },
        ],
    },
    gotify: {
        title: 'Gotify',
        instances: [
            { url: 'https://gotify.matejhome.com', title: 'Main' },
        ],
    },
    grafana: {
        title: 'Grafana',
        instances: [
            { url: 'https://grafana.matejhome.com', title: 'Main' },
        ],
    },
    healthchecks: {
        title: 'Healthchecks',
        instances: [
            { url: 'https://healthchecks.matejhome.com', title: 'Main' },
        ],
    },
    homeassistant: {
        title: 'HomeAssistant',
        instances: [
            { url: 'https://homeassistant.matejhome.com', title: 'Main' },
        ],
    },
    homepage: {
        title: 'Homepage',
        instances: [
            { url: 'https://homepage.matejhome.com', title: 'Main' },
        ],
    },
    jellyfin: {
        title: 'Jellyfin',
        instances: [
            { url: 'https://jellyfin.matejhome.com', title: 'Main' },
        ],
    },
    kiwix: {
        title: 'Kiwix',
        instances: [
            { url: 'https://wikipedia.matejhome.com', title: 'Wikipedia' },
            { url: 'https://wiktionary.matejhome.com', title: 'Wiktionary' },
        ],
    },
    koffan: {
        title: 'Koffan',
        instances: [
            { url: 'https://koffan.matejhome.com', title: 'Main' },
        ],
    },
    libretranslate: {
        title: 'LibreTranslate',
        instances: [
            { url: 'https://libretranslate.matejhome.com', title: 'Main' },
        ],
    },
    minio: {
        title: 'MinIO',
        instances: [
            { url: { api: 'https://minio.matejhome.com', ui: 'https://minio.matejhome.com/ui' }, title: 'Main' },
        ],
    },
    motioneye: {
        title: 'MotionEye',
        instances: [
            // TODO: Re-enable
            { url: 'https://motioneye-kitchen.matejhome.com', title: 'Kitchen', enabled: false },
        ],
    },
    netalertx: {
        title: 'NetAlertX',
        instances: [
            { url: 'https://netalertx.matejhome.com', title: 'Main', enabled: false },
        ],
    },
    nodeexporter: {
        title: 'NodeExporter',
        instances: [
            { url: 'https://nodeexporter-odroid-h3.matejhome.com', title: 'Odroid H3' },
            { url: 'https://nodeexporter-odroid-h4-ultra.matejhome.com', title: 'Odroid H4 Ultra' },
            { url: 'https://nodeexporter-raspberry-pi-4b-2g.matejhome.com', title: 'Raspberry Pi 4B 2GB' },
            { url: 'https://nodeexporter-raspberry-pi-4b-4g.matejhome.com', title: 'Raspberry Pi 4B 4GB' },
        ],
    },
    npmcache: {
        title: 'NPM Cache',
        instances: [
            // TODO: Re-enable or use nexus
            { url: 'https://npmcache.matejhome.com', title: 'npmjs', enabled: false },
        ],
    },
    ntfy: {
        title: 'Ntfy',
        instances: [
            { url: 'https://ntfy.matejhome.com', title: 'Main' },
        ],
    },
    ollama: {
        title: 'Ollama',
        instances: [
            { url: 'https://ollama.matejhome.com', title: 'Main' },
            { url: 'https://ollama-private.matejhome.com', title: 'Private' },
        ],
    },
    omadacontroller: {
        title: 'OmadaController',
        instances: [
            { url: 'https://omadacontroller.matejhome.com', title: 'Main' },
        ],
    },
    openspeedtest: {
        title: 'Openspeedtest',
        forceHttps: false,
        instances: [
            { url: 'https://openspeedtest.matejhome.com', title: 'Main' },
        ],
    },
    openwebui: {
        title: 'OpenWebUI',
        instances: [
            { url: 'https://openwebui.matejhome.com', title: 'Main' },
            { url: 'https://openwebui-private.matejhome.com', title: 'Private' },
        ],
    },
    pihole: {
        title: 'PiHole',
        instances: [
            { url: 'https://pihole-1.matejhome.com', title: '1' },
            { url: 'https://pihole-2.matejhome.com', title: '2' },
            { url: 'https://pihole-3.matejhome.com', title: '3' },
            { url: 'https://pihole-4.matejhome.com', title: '4' },
        ],
    },
    planka: {
        title: 'Planka',
        instances: [
            { url: 'https://planka.matejhome.com', title: 'Main' },
        ],
    },
    prebudget: {
        title: 'PreBudget',
        instances: [
            { url: 'https://prebudget.matejhome.com', title: 'Main' },
        ],
    },
    prometheus: {
        title: 'Prometheus',
        instances: [
            { url: 'https://prometheus.matejhome.com', title: 'Main' },
        ],
    },
    prunemate: {
        title: 'PruneMate',
        instances: [
            { url: 'https://prunemate.matejhome.com', title: 'PruneMate' },
        ],
    },
    prunemateAgent: {
        title: 'PruneMate Agent',
        instances: [
            { url: 'https://prunemate-agent-odroid-h3.matejhome.com', title: 'Odroid H3' },
            { url: 'https://prunemate-agent-odroid-h4-ultra.matejhome.com', title: 'Odroid H4 Ultra' },
            { url: 'https://prunemate-agent-raspberry-pi-4b-2g.matejhome.com', title: 'Raspberry Pi 4B 2GB' },
            { url: 'https://prunemate-agent-raspberry-pi-4b-4g.matejhome.com', title: 'Raspberry Pi 4B 4GB' },
        ],
    },
    renovatebot: {
        title: 'Renovatebot',
        instances: [
            { url: 'https://renovatebot.matejhome.com', title: 'Main' },
        ],
    },
    reportportal: {
        title: 'ReportPortal',
        instances: [
            { url: 'https://reportportal.matejhome.com', title: 'Main' },
        ],
    },
    samba: {
        title: 'SMB',
        instances: [
            { url: 'smb://data.matejhome.com', title: 'Main' },
        ],
    },
    smokeping: {
        title: 'SmokePing',
        instances: [
            { url: 'https://smokeping.matejhome.com', title: 'Main' },
        ],
    },
    smtp4dev: {
        title: 'Smtp4dev',
        instances: [
            { url: 'https://smtp4dev.matejhome.com', title: 'Main' },
        ],
    },
    speedtesttracker: {
        title: 'SpeedtestTracker',
        instances: [
            { url: 'https://speedtesttracker.matejhome.com', title: 'Main' },
        ],
    },
    tailscale: {
        title: 'Tailscale',
        instances: [
            { url: 'https://tailscale.matejhome.com', title: 'Main' },
        ],
    },
    tvheadend: {
        title: 'Tvheadend',
        instances: [
            // TODO: Re-enable
            { url: 'https://tvheadend.matejhome.com', title: 'Main', enabled: false },
        ],
    },
    unbound: {
        title: 'Unbound',
        instances: [
            { url: 'https://unbound-blackhole-1.matejhome.com', title: 'Blackhole 1' },
            { url: 'https://unbound-blackhole-2.matejhome.com', title: 'Blackhole 2' },
            { url: 'https://unbound-default-1.matejhome.com', title: 'Default 1' },
            { url: 'https://unbound-default-2.matejhome.com', title: 'Default 2' },
            { url: 'https://unbound-guests-1.matejhome.com', title: 'Guests 1' },
            { url: 'https://unbound-guests-2.matejhome.com', title: 'Guests 2' },
            { url: 'https://unbound-internal-1.matejhome.com', title: 'Internal 1' },
            { url: 'https://unbound-internal-2.matejhome.com', title: 'Internal 2' },
            { url: 'https://unbound-iot-1.matejhome.com', title: 'IoT 1' },
            { url: 'https://unbound-iot-2.matejhome.com', title: 'IoT 2' },
            { url: 'https://unbound-matej-1.matejhome.com', title: 'Matej 1' },
            { url: 'https://unbound-matej-2.matejhome.com', title: 'Matej 2' },
            { url: 'https://unbound-monika-1.matejhome.com', title: 'Monika 1' },
            { url: 'https://unbound-monika-2.matejhome.com', title: 'Monika 2' },
        ],
    },
    unificontroller: {
        title: 'UniFiController',
        instances: [
            { url: 'https://unificontroller.matejhome.com', title: 'Main' },
        ],
    },
    uptimekuma: {
        title: 'UptimeKuma',
        instances: [
            { url: 'https://uptimekuma-1.matejhome.com', title: '1' },
            { url: 'https://uptimekuma-2.matejhome.com', title: '2' },
        ],
    },
    vaultwarden: {
        title: 'Vaultwarden',
        instances: [
            { url: 'https://vaultwarden.matejhome.com', title: 'Main' },
        ],
    },
    vikunja: {
        title: 'Vikunja',
        instances: [
            { url: 'https://vikunja.matejhome.com', title: 'Main' },
        ],
    },
    vnc: {
        title: 'VNC',
        instances: [
            { url: 'https://vnc-raspberry-pi-4b-4g.matejhome.com', title: 'Raspberry Pi 4B 4GB' },
        ],
    },
} satisfies Record<string, App>;
