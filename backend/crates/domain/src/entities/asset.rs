use crate::value::{AssetId, AssetKind, AssetSource, ProjectId, PromptBundleId, PromptKind, SceneId};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Asset {
    pub id: AssetId,
    pub project_id: ProjectId,
    pub scene_id: Option<SceneId>,
    pub kind: AssetKind,
    pub version: i32,
    pub path: String,
    pub sha256: Option<String>,
    pub width: Option<i32>,
    pub height: Option<i32>,
    pub duration_sec: Option<f64>,
    pub source: AssetSource,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PromptBundle {
    pub id: PromptBundleId,
    pub scene_id: SceneId,
    pub kind: PromptKind,
    pub prompt_text: String,
    pub reference_paths: Vec<String>,
    pub expected_filename: String,
    pub created_at: DateTime<Utc>,
}
