use crate::DomainError;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
#[serde(transparent)]
pub struct SceneDuration(f64);

impl SceneDuration {
    pub const MIN_SEC: f64 = 2.0;
    pub const MAX_SEC: f64 = 12.0;

    pub fn new(seconds: f64) -> Result<Self, DomainError> {
        if !(Self::MIN_SEC..=Self::MAX_SEC).contains(&seconds) {
            return Err(DomainError::validation_field(
                "duration_sec",
                "Durasi scene harus antara 2 hingga 12 detik",
                "Durasi scene tidak valid",
            ));
        }
        Ok(Self(seconds))
    }

    pub fn as_secs(self) -> f64 {
        self.0
    }
}
