use async_trait::async_trait;
use domain::ports::Storage;
use domain::DomainError;
use sha2::{Digest, Sha256};
use std::path::{Component, Path, PathBuf};
use tokio::fs;

pub struct LocalStorage {
    data_dir: PathBuf,
}

impl LocalStorage {
    pub fn new(data_dir: PathBuf) -> Result<Self, DomainError> {
        std::fs::create_dir_all(&data_dir)
            .map_err(|e| DomainError::Storage(format!("Gagal membuat data_dir: {e}")))?;
        std::fs::create_dir_all(data_dir.join("inbox"))
            .map_err(|e| DomainError::Storage(format!("Gagal membuat inbox: {e}")))?;
        std::fs::create_dir_all(data_dir.join("tmp"))
            .map_err(|e| DomainError::Storage(format!("Gagal membuat tmp: {e}")))?;
        let canonical = std::fs::canonicalize(&data_dir).unwrap_or(data_dir);
        Ok(Self {
            data_dir: canonical,
        })
    }

    fn normalize_relative(relative: &str) -> Result<PathBuf, DomainError> {
        let mut clean = PathBuf::new();
        for comp in Path::new(relative).components() {
            match comp {
                Component::Normal(c) => clean.push(c),
                Component::CurDir => {}
                Component::ParentDir | Component::RootDir | Component::Prefix(_) => {
                    return Err(DomainError::Validation {
                        message: "Path file tidak valid".into(),
                        fields: Default::default(),
                    });
                }
            }
        }
        Ok(clean)
    }

    pub fn sha256_bytes(bytes: &[u8]) -> String {
        let mut hasher = Sha256::new();
        hasher.update(bytes);
        hex::encode(hasher.finalize())
    }
}

#[async_trait]
impl Storage for LocalStorage {
    fn data_dir(&self) -> &PathBuf {
        &self.data_dir
    }

    async fn write_bytes(&self, relative_path: &str, bytes: &[u8]) -> Result<String, DomainError> {
        let rel = Self::normalize_relative(relative_path)?;
        let dest = self.data_dir.join(&rel);
        if let Some(parent) = dest.parent() {
            fs::create_dir_all(parent)
                .await
                .map_err(|e| DomainError::Storage(e.to_string()))?;
        }
        let tmp = dest.with_extension("part");
        fs::write(&tmp, bytes)
            .await
            .map_err(|e| DomainError::Storage(e.to_string()))?;
        fs::rename(&tmp, &dest)
            .await
            .map_err(|e| DomainError::Storage(e.to_string()))?;

        Ok(rel.to_string_lossy().replace('\\', "/"))
    }

    async fn copy_from(
        &self,
        source: &PathBuf,
        relative_dest: &str,
    ) -> Result<(String, String), DomainError> {
        let bytes = fs::read(source)
            .await
            .map_err(|e| DomainError::Storage(format!("Gagal membaca file sumber: {e}")))?;
        let hash = Self::sha256_bytes(&bytes);
        let stored = self.write_bytes(relative_dest, &bytes).await?;
        Ok((stored, hash))
    }

    fn resolve_safe(&self, relative_path: &str) -> Result<PathBuf, DomainError> {
        let rel = Self::normalize_relative(relative_path)?;
        let full = self.data_dir.join(rel);
        if full.exists() {
            let canon = std::fs::canonicalize(&full)
                .map_err(|e| DomainError::Storage(e.to_string()))?;
            if !canon.starts_with(&self.data_dir) {
                return Err(DomainError::Validation {
                    message: "Akses path di luar folder data ditolak".into(),
                    fields: Default::default(),
                });
            }
            Ok(canon)
        } else {
            Ok(full)
        }
    }

    async fn remove_file(&self, relative_path: &str) -> Result<(), DomainError> {
        let full = self.resolve_safe(relative_path)?;
        if full.exists() {
            fs::remove_file(full)
                .await
                .map_err(|e| DomainError::Storage(e.to_string()))?;
        }
        Ok(())
    }

    async fn clean_tmp(&self) -> Result<(), DomainError> {
        let tmp_dir = self.data_dir.join("tmp");
        if tmp_dir.exists() {
            let _ = fs::remove_dir_all(&tmp_dir).await;
            let _ = fs::create_dir_all(&tmp_dir).await;
        }
        Ok(())
    }
}
