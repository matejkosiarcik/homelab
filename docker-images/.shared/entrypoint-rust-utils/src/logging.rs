use std::{io::Write, sync::Once};

static INIT: Once = Once::new();

pub fn init() {
    INIT.call_once(|| {
        let env = env_logger::Env::default().default_filter_or("info");
        let mut builder = env_logger::Builder::from_env(env);
        builder.format(|output, record| {
            let timestamp = chrono::Utc::now().format("%Y-%m-%dT%H:%M:%S%.3fZ");
            for line in record.args().to_string().split('\n') {
                writeln!(output, "{timestamp} [{}]: {line}", record.level())?;
            }
            Ok(())
        });
        let _ = builder.try_init();
    });
}

pub fn trace(message: &str) {
    init();
    log::trace!("{message}");
}

pub fn debug(message: &str) {
    init();
    log::debug!("{message}");
}

pub fn info(message: &str) {
    init();
    log::info!("{message}");
}

pub fn warn(message: &str) {
    init();
    log::warn!("{message}");
}

pub fn error(message: &str) {
    init();
    log::error!("{message}");
}
