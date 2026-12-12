use crate::DomainError;
use async_trait::async_trait;
use std::path::{Path, PathBuf};

#[async_trait]
pub trait Storage: Send + Sync {
    fn data_dir(&self) -> &PathBuf;
    async fn write_bytes(&self, relative_path: &str, bytes: &[u8]) -> Result<String, DomainError>;
    async fn copy_from(&self, source: &Path, relative_dest: &str) -> Result<(String, String), DomainError>;
    fn resolve_safe(&self, relative_path: &str) -> Result<PathBuf, DomainError>;
    async fn remove_file(&self, relative_path: &str) -> Result<(), DomainError>;
    async fn clean_tmp(&self) -> Result<(), DomainError>;
}
