use crate::value::{CharacterId, OutfitId, ProductId, ProjectId, ProjectStatus, ProjectTemplate};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Project {
    pub id: ProjectId,
    pub title: String,
    pub character_id: CharacterId,
    pub product_id: ProductId,
    pub outfit_id: Option<OutfitId>,
    pub template: ProjectTemplate,
    pub target_duration_sec: i32,
    pub language: String,
    pub setting: Option<String>,
    pub status: ProjectStatus,
    pub style_preset: Option<String>,
    pub ai_label: bool,
    pub is_favorite: bool,
    pub created_at: DateTime<Utc>,
    pub updated_at: DateTime<Utc>,
}
