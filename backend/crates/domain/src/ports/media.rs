use crate::DomainError;
use async_trait::async_trait;
use serde::{Deserialize, Serialize};
use std::path::Path;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MediaMetadata {
    pub width: Option<i32>,
    pub height: Option<i32>,
    pub duration_sec: Option<f64>,
    pub codec: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum EditingPreset {
    Cepat,
    #[default]
    Showcase,
    Santai,
}

impl EditingPreset {
    pub fn from_str_opt(s: Option<&str>) -> Self {
        match s {
            Some("cepat") => Self::Cepat,
            Some("santai") => Self::Santai,
            _ => Self::Showcase,
        }
    }

    pub fn trim_in_sec(self) -> f64 {
        match self {
            Self::Cepat => 0.35,
            Self::Showcase => 0.35,
            Self::Santai => 0.25,
        }
    }

    pub fn max_shot_sec(self) -> f64 {
        match self {
            Self::Cepat => 3.0,
            Self::Showcase => 3.8,
            Self::Santai => 5.0,
        }
    }

    pub fn punch_in_scale(self) -> f64 {
        match self {
            Self::Cepat => 1.15,
            Self::Showcase => 1.14,
            Self::Santai => 1.10,
        }
    }

    pub fn j_cut_offset_sec(self) -> f64 {
        match self {
            Self::Cepat => 0.25,
            Self::Showcase => 0.25,
            Self::Santai => 0.20,
        }
    }

    pub fn crossfade_sec(self) -> f64 {
        match self {
            Self::Cepat => 0.08,
            Self::Showcase => 0.10,
            Self::Santai => 0.14,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RenderSegment {
    pub scene_idx: i32,
    pub shot_idx: i32,
    pub input_path: String,
    pub is_image_fallback: bool,
    pub trim_in_sec: f64,
    pub duration_sec: f64,
    pub punch_in_start: f64,
    pub punch_in_end: f64,
    pub on_screen_text: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RenderPlan {
    pub project_id: String,
    pub width: i32,
    pub height: i32,
    pub fps: i32,
    pub crf: i32,
    pub is_preview: bool,
    pub use_nvenc: bool,
    pub ai_label: bool,
    pub editing_preset: EditingPreset,
    pub trim_silences: bool,
    pub duck_music: bool,
    pub add_room_tone: bool,
    pub keep_clip_audio: bool,
    pub segments: Vec<RenderSegment>,
    pub voiceover_path: Option<String>,
    pub music_path: Option<String>,
    pub music_volume: f32,
    pub subtitle_ass_path: Option<String>,
    pub output_path: String,
    pub total_duration_sec: f64,
}

#[async_trait]
pub trait MediaProcessor: Send + Sync {
    async fn check_available(&self) -> Result<String, DomainError>;
    async fn probe(&self, path: &Path) -> Result<MediaMetadata, DomainError>;
    async fn render(
        &self,
        plan: &RenderPlan,
        progress_cb: Box<dyn Fn(f64) + Send + Sync>,
    ) -> Result<String, DomainError>;
}
