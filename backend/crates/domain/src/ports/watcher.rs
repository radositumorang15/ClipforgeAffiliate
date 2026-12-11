use crate::DomainError;
use async_trait::async_trait;
use std::path::PathBuf;

#[async_trait]
pub trait FileWatcher: Send + Sync {
    async fn start(&self, watch_dir: PathBuf) -> Result<(), DomainError>;
    async fn stop(&self) -> Result<(), DomainError>;
    async fn current_dir(&self) -> Option<PathBuf>;
}
