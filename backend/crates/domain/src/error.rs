use std::collections::HashMap;
use thiserror::Error;

#[derive(Debug, Error)]
pub enum DomainError {
    #[error("{entity} tidak ditemukan: {id}")]
    NotFound { entity: &'static str, id: String },

    #[error("Validasi gagal: {message}")]
    Validation {
        message: String,
        fields: HashMap<String, String>,
    },

    #[error("Transisi status tidak valid: {0}")]
    InvalidState(String),

    #[error("Konflik data: {0}")]
    Conflict(String),

    #[error("Layanan eksternal tidak tersedia: {0}")]
    DependencyUnavailable(String),

    #[error("Kesalahan penyimpanan: {0}")]
    Storage(String),

    #[error("Kesalahan internal: {0}")]
    Internal(String),
}

impl DomainError {
    pub fn validation(message: impl Into<String>) -> Self {
        Self::Validation {
            message: message.into(),
            fields: HashMap::new(),
        }
    }

    pub fn validation_field(
        field: impl Into<String>,
        field_msg: impl Into<String>,
        message: impl Into<String>,
    ) -> Self {
        let mut fields = HashMap::new();
        fields.insert(field.into(), field_msg.into());
        Self::Validation {
            message: message.into(),
            fields,
        }
    }
}
