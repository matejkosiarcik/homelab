use std::{fmt::Display, io::Write, sync::Once};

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

pub struct Log;

impl Log {
    pub fn trace(&self, message: impl Display) {
        init();
        log::trace!("{message}");
    }
    pub fn debug(&self, message: impl Display) {
        init();
        log::debug!("{message}");
    }
    pub fn info(&self, message: impl Display) {
        init();
        log::info!("{message}");
    }
    pub fn warn(&self, message: impl Display) {
        init();
        log::warn!("{message}");
    }
    pub fn error(&self, message: impl Display) {
        init();
        log::error!("{message}");
    }
}

pub fn trace(message: &str) {
    Log.trace(message);
}
pub fn debug(message: &str) {
    Log.debug(message);
}
pub fn info(message: &str) {
    Log.info(message);
}
pub fn warn(message: &str) {
    Log.warn(message);
}
pub fn error(message: &str) {
    Log.error(message);
}
