use crate::entities::PromptBundle;
use crate::value::{AssetId, ProjectTemplate};
use crate::DomainError;
use async_trait::async_trait;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScriptRequest {
    pub prompt: String,
    pub product_name: String,
    pub template: ProjectTemplate,
    pub target_duration_sec: i32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GeneratedSceneSpec {
    pub idx: i32,
    pub duration_sec: f64,
    pub narration: String,
    pub on_screen_text: String,
    pub visual_description: String,
    pub camera_motion: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScriptResponse {
    pub scenes: Vec<GeneratedSceneSpec>,
}

#[derive(Debug, Clone)]
pub enum ProviderOutcome {
    Ready(AssetId),
    AwaitingManual(PromptBundle),
}

#[derive(Debug, Clone)]
pub struct KeyframeRequest {
    pub bundle: PromptBundle,
}

#[derive(Debug, Clone)]
pub struct ClipRequest {
    pub bundle: PromptBundle,
}

#[derive(Debug, Clone)]
pub struct TtsRequest {
    pub text: String,
    pub language: String,
    pub speed: f32,
    pub output_relative_path: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct WordTiming {
    pub text: String,
    pub start_sec: f64,
    pub end_sec: f64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SceneAudioTiming {
    pub scene_idx: i32,
    pub duration_sec: f64,
    #[serde(default)]
    pub words: Vec<WordTiming>,
}

#[derive(Debug, Clone)]
pub struct AudioAssetResult {
    pub relative_path: String,
    pub duration_sec: f64,
    pub words: Vec<WordTiming>,
}

#[async_trait]
pub trait ScriptProvider: Send + Sync {
    async fn generate_script(&self, req: ScriptRequest) -> Result<ScriptResponse, DomainError>;
}

#[async_trait]
pub trait ImageProvider: Send + Sync {
    async fn request_keyframe(&self, req: KeyframeRequest) -> Result<ProviderOutcome, DomainError>;
}

#[async_trait]
pub trait VideoProvider: Send + Sync {
    async fn request_clip(&self, req: ClipRequest) -> Result<ProviderOutcome, DomainError>;
}

#[async_trait]
pub trait TtsProvider: Send + Sync {
    async fn synthesize(&self, req: TtsRequest) -> Result<AudioAssetResult, DomainError>;
}

pub trait SecretStore: Send + Sync {
    fn get_secret(&self, key: &str) -> Result<Option<String>, DomainError>;
    fn set_secret(&self, key: &str, value: &str) -> Result<(), DomainError>;
    fn delete_secret(&self, key: &str) -> Result<(), DomainError>;
}
