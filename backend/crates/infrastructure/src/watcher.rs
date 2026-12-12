use crate::storage::LocalStorage;
use application::ImportService;
use async_trait::async_trait;
use domain::ports::FileWatcher;
use domain::DomainError;
use notify::RecursiveMode;
use notify_debouncer_full::{new_debouncer, DebounceEventResult};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::Mutex;
use tracing::{info, warn};

struct ActiveWatcher {
    dir: PathBuf,
    stop_tx: tokio::sync::oneshot::Sender<()>,
}

pub struct NotifyFileWatcher {
    import_service: Arc<ImportService>,
    active: Mutex<Option<ActiveWatcher>>,
}

impl NotifyFileWatcher {
    pub fn new(import_service: Arc<ImportService>) -> Self {
        Self {
            import_service,
            active: Mutex::new(None),
        }
    }

    fn is_ignored(path: &Path) -> bool {
        let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
            return true;
        };
        let lower = name.to_ascii_lowercase();
        lower.ends_with(".crdownload")
            || lower.ends_with(".tmp")
            || lower.ends_with(".part")
            || lower.starts_with('.')
    }
}

#[async_trait]
impl FileWatcher for NotifyFileWatcher {
    async fn start(&self, watch_dir: PathBuf) -> Result<(), DomainError> {
        self.stop().await?;
        if !watch_dir.exists() {
            return Err(DomainError::validation(format!(
                "Folder watch tidak ditemukan: {}",
                watch_dir.display()
            )));
        }

        let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel::<PathBuf>();
        let (stop_tx, mut stop_rx) = tokio::sync::oneshot::channel::<()>();

        let dir_clone = watch_dir.clone();
        let mut debouncer = new_debouncer(
            Duration::from_millis(1500),
            None,
            move |result: DebounceEventResult| {
                if let Ok(events) = result {
                    for event in events {
                        for path in &event.paths {
                            if path.is_file() && !Self::is_ignored(path) {
                                let _ = tx.send(path.clone());
                            }
                        }
                    }
                }
            },
        )
        .map_err(|e| DomainError::Internal(format!("Gagal memulai file watcher: {e}")))?;

        debouncer
            .watch(&watch_dir, RecursiveMode::NonRecursive)
            .map_err(|e| DomainError::Internal(format!("Gagal memantau folder: {e}")))?;

        let import_svc = self.import_service.clone();
        tokio::spawn(async move {
            let _keep_alive = debouncer;
            info!("Folder watcher aktif di {}", dir_clone.display());
            loop {
                tokio::select! {
                    _ = &mut stop_rx => {
                        info!("Folder watcher dihentikan");
                        break;
                    }
                    Some(path) = rx.recv() => {
                        if let Ok(bytes) = tokio::fs::read(&path).await {
                            if bytes.is_empty() {
                                continue;
                            }
                            let sha = LocalStorage::sha256_bytes(&bytes);
                            if let Err(e) = import_svc.ingest_watched_file(path.clone(), sha).await {
                                warn!("Gagal mengimpor {}: {e}", path.display());
                            }
                        }
                    }
                }
            }
        });

        *self.active.lock().await = Some(ActiveWatcher {
            dir: watch_dir,
            stop_tx,
        });
        Ok(())
    }

    async fn stop(&self) -> Result<(), DomainError> {
        if let Some(active) = self.active.lock().await.take() {
            let _ = active.stop_tx.send(());
        }
        Ok(())
    }

    async fn current_dir(&self) -> Option<PathBuf> {
        self.active.lock().await.as_ref().map(|a| a.dir.clone())
    }
}
