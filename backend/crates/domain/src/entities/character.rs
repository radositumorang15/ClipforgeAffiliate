use crate::value::{CharacterId, CharacterRefId};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Character {
    pub id: CharacterId,
    pub name: String,
    pub identity_prompt: String,
    pub negative_notes: Option<String>,
    pub refs: Vec<CharacterRef>,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CharacterRef {
    pub id: CharacterRefId,
    pub character_id: CharacterId,
    pub path: String,
    pub label: Option<String>,
    pub sort_order: i32,
}
