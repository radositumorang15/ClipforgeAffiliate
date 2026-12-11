use application::usecases::{
    ApproveScene, AwaitScene, GeneratePromptBundle, ImportManualScript, RegenerateScene,
    SetSceneOutfit,
};
use application::{ImportService, JobService, PromptBuilder};
use domain::ports::*;
use infrastructure::ffmpeg::FfmpegMediaProcessor;
use std::path::PathBuf;
use std::sync::Arc;

#[derive(Clone)]
pub struct AppState {
    pub auth_token: String,
    #[allow(dead_code)]
    pub app_dir: PathBuf,
    pub characters: Arc<dyn CharacterRepository>,
    pub outfits: Arc<dyn OutfitRepository>,
    pub products: Arc<dyn ProductRepository>,
    pub projects: Arc<dyn ProjectRepository>,
    pub scenes: Arc<dyn SceneRepository>,
    pub assets: Arc<dyn AssetRepository>,
    pub imports: Arc<dyn ImportRepository>,
    pub jobs: Arc<dyn JobRepository>,
    pub settings: Arc<dyn SettingsRepository>,
    pub storage: Arc<dyn Storage>,
    pub media: Arc<FfmpegMediaProcessor>,
    pub watcher: Arc<dyn FileWatcher>,
    pub secrets: Arc<dyn SecretStore>,
    pub job_service: Arc<JobService>,
    pub import_service: Arc<ImportService>,
    pub prompt_builder: PromptBuilder,
    pub approve_scene: Arc<ApproveScene>,
    pub regenerate_scene: Arc<RegenerateScene>,
    pub await_scene: Arc<AwaitScene>,
    pub generate_prompt_bundle: Arc<GeneratePromptBundle>,
    pub import_manual_script: Arc<ImportManualScript>,
    pub set_scene_outfit: Arc<SetSceneOutfit>,
}
