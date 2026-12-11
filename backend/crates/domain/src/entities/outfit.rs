use crate::value::{CharacterId, OutfitId, OutfitRefId, OutfitType};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Outfit {
    pub id: OutfitId,
    pub character_id: Option<CharacterId>,
    pub name: String,
    pub outfit_type: OutfitType,
    pub description: Option<String>,
    pub refs: Vec<OutfitRef>,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OutfitRef {
    pub id: OutfitRefId,
    pub outfit_id: OutfitId,
    pub path: String,
    pub sort_order: i32,
}
