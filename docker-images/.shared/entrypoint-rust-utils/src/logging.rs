use std::{
    env,
    fmt::Display,
    fs::File,
    io::{self, Write},
    sync::Once,
};

static INIT: Once = Once::new();

struct LogOutput {
    file: File,
}

impl Write for LogOutput {
    fn write(&mut self, buffer: &[u8]) -> io::Result<usize> {
        let stderr_result = io::stderr().lock().write_all(buffer);
        let file_result = self.file.write_all(buffer);
        stderr_result.and(file_result)?;
        Ok(buffer.len())
    }

    fn flush(&mut self) -> io::Result<()> {
        let stderr_result = io::stderr().lock().flush();
        let file_result = self.file.flush();
        stderr_result.and(file_result)
    }
}

pub fn init() {
    INIT.call_once(|| {
        let env = env_logger::Env::default().default_filter_or("info");
        let mut builder = env_logger::Builder::from_env(env);
        let path = env::var_os("LOGFILE").unwrap_or_else(|| "/homelab/logs/entrypoint/log.txt".into());
        match File::create(&path) {
            Ok(file) => {
                builder.target(env_logger::Target::Pipe(Box::new(LogOutput { file })));
            }
            Err(error) => eprintln!("Failed to create log file {}: {error}", std::path::Path::new(&path).display()),
        }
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
