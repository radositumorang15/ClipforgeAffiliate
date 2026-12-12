use crate::state::AppState;
use application::usecases::{
    ApproveScene, AwaitScene, GeneratePromptBundle, ImportManualScript, RegenerateScene,
    SetSceneOutfit,
};
use application::{ImportService, JobService, PromptBuilder};
use domain::ports::*;
use domain::value::JobKind;
use infrastructure::db::init_pool;
use infrastructure::ffmpeg::FfmpegMediaProcessor;
use infrastructure::job_handlers::{RenderJobHandler, ScriptJobHandler, TtsJobHandler};
use infrastructure::providers::{GeminiTextClient, KeyringSecrets, LocalTtsProvider};
use infrastructure::repositories::SqliteRepositories;
use infrastructure::storage::LocalStorage;
use infrastructure::watcher::NotifyFileWatcher;
use std::path::PathBuf;
use std::sync::Arc;
use tokio_util::sync::CancellationToken;

pub async fn build_state(
    app_dir: PathBuf,
    auth_token: String,
    shutdown: CancellationToken,
) -> anyhow::Result<AppState> {
    let db_path = app_dir.join("app.db");
    let data_dir = app_dir.join("data");

    let pool = init_pool(&db_path).await?;
    let repos = Arc::new(SqliteRepositories::new(pool));
    let storage: Arc<dyn Storage> = Arc::new(LocalStorage::new(data_dir)?);
    let _ = storage.clean_tmp().await;

    let ffmpeg_path = SettingsRepository::get(repos.as_ref(), "ffmpeg_path")
        .await
        .ok()
        .flatten()
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| "ffmpeg".to_string());
    let ffprobe_path = if ffmpeg_path.to_lowercase().ends_with("ffmpeg.exe") {
        ffmpeg_path[..ffmpeg_path.len() - "ffmpeg.exe".len()].to_string() + "ffprobe.exe"
    } else {
        "ffprobe".to_string()
    };

    let media = Arc::new(FfmpegMediaProcessor::new(
        ffmpeg_path,
        ffprobe_path,
        storage.clone(),
    ));
    let secrets: Arc<dyn SecretStore> = Arc::new(KeyringSecrets::new("AffiliateClip"));

    let script_provider: Arc<dyn ScriptProvider> =
        Arc::new(GeminiTextClient::new(secrets.clone(), repos.clone()));
    let tts_provider: Arc<dyn TtsProvider> =
        Arc::new(LocalTtsProvider::new(storage.clone(), repos.clone()));

    let import_service = Arc::new(ImportService::new(
        repos.clone(),
        repos.clone(),
        repos.clone(),
        storage.clone(),
        media.clone(),
    ));

    let watcher: Arc<dyn FileWatcher> = Arc::new(NotifyFileWatcher::new(import_service.clone()));

    // Start folder watcher if configured in settings
    if let Ok(Some(watch_dir)) = SettingsRepository::get(repos.as_ref(), "watch_folder").await {
        if !watch_dir.trim().is_empty() {
            let _ = watcher.start(PathBuf::from(watch_dir)).await;
        }
    }

    let mut job_service = JobService::new(repos.clone());
    job_service.register_handler(
        JobKind::Script,
        Arc::new(ScriptJobHandler::new(
            repos.clone(),
            repos.clone(),
            repos.clone(),
            script_provider,
        )),
    );
    job_service.register_handler(
        JobKind::Tts,
        Arc::new(TtsJobHandler::new(
            repos.clone(),
            repos.clone(),
            storage.clone(),
            media.clone(),
            tts_provider,
        )),
    );
    job_service.register_handler(
        JobKind::RenderPreview,
        Arc::new(RenderJobHandler::new(
            repos.clone(),
            repos.clone(),
            repos.clone(),
            repos.clone(),
            storage.clone(),
            media.clone(),
            true,
        )),
    );
    job_service.register_handler(
        JobKind::RenderFinal,
        Arc::new(RenderJobHandler::new(
            repos.clone(),
            repos.clone(),
            repos.clone(),
            repos.clone(),
            storage.clone(),
            media.clone(),
            false,
        )),
    );

    let job_service = Arc::new(job_service);
    job_service.clone().spawn_worker(shutdown);

    Ok(AppState {
        auth_token,
        app_dir,
        characters: repos.clone(),
        outfits: repos.clone(),
        products: repos.clone(),
        projects: repos.clone(),
        scenes: repos.clone(),
        assets: repos.clone(),
        imports: repos.clone(),
        jobs: repos.clone(),
        settings: repos.clone(),
        storage,
        media,
        watcher,
        secrets,
        job_service,
        import_service,
        prompt_builder: PromptBuilder::new(),
        approve_scene: Arc::new(ApproveScene::new(repos.clone())),
        regenerate_scene: Arc::new(RegenerateScene::new(repos.clone())),
        await_scene: Arc::new(AwaitScene::new(repos.clone())),
        generate_prompt_bundle: Arc::new(GeneratePromptBundle::new(
            repos.clone(),
            repos.clone(),
            repos.clone(),
            repos.clone(),
            repos.clone(),
            repos.clone(),
        )),
        import_manual_script: Arc::new(ImportManualScript::new(repos.clone(), repos.clone())),
        set_scene_outfit: Arc::new(SetSceneOutfit::new(
            repos.clone(),
            repos.clone(),
            repos.clone(),
        )),
    })
}
