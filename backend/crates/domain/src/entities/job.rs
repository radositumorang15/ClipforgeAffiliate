use crate::value::{JobId, JobKind, JobStatus, ProjectId};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Job {
    pub id: JobId,
    pub project_id: Option<ProjectId>,
    pub kind: JobKind,
    pub status: JobStatus,
    pub progress: f64,
    pub payload: Option<String>,
    pub error: Option<String>,
    pub attempts: i32,
    pub created_at: DateTime<Utc>,
    pub updated_at: DateTime<Utc>,
}
