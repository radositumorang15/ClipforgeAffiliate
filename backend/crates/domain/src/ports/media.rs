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

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RenderSegment {
    pub scene_idx: i32,
    pub input_path: String,
    pub is_image_fallback: bool,
    pub duration_sec: f64,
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
