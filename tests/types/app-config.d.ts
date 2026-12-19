declare type AppConfig = {
    app: {
        fullname: string | undefined;
        type: string | undefined;
        variant: string | undefined;
    };
    network: {
        domain: string | undefined;
        ip: string;
    };
};

declare type ComposeConfig = {
    app: {
        name: string;
    };
};

declare type ServerConfig = {
    server: {
        name: string;
    };
};
