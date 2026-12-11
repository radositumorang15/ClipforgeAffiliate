use crate::value::{ImportCandidateId, ImportStatus, SceneId};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ImportCandidate {
    pub id: ImportCandidateId,
    pub source_path: String,
    pub sha256: String,
    pub detected_scene_idx: Option<i32>,
    pub assigned_scene_id: Option<SceneId>,
    pub status: ImportStatus,
    pub created_at: DateTime<Utc>,
}
