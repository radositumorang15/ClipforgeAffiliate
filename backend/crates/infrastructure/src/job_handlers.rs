use application::{JobContext, JobHandler, PromptBuilder, RenderPlanner};
use async_trait::async_trait;
use chrono::Utc;
use domain::entities::{Asset, Scene};
use domain::ports::*;
use domain::value::*;
use domain::DomainError;
use std::sync::Arc;

pub struct ScriptJobHandler {
    projects: Arc<dyn ProjectRepository>,
    products: Arc<dyn ProductRepository>,
    scenes: Arc<dyn SceneRepository>,
    script_provider: Arc<dyn ScriptProvider>,
}

impl ScriptJobHandler {
    pub fn new(
        projects: Arc<dyn ProjectRepository>,
        products: Arc<dyn ProductRepository>,
        scenes: Arc<dyn SceneRepository>,
        script_provider: Arc<dyn ScriptProvider>,
    ) -> Self {
        Self {
            projects,
            products,
            scenes,
            script_provider,
        }
    }
}

#[async_trait]
impl JobHandler for ScriptJobHandler {
    async fn handle(&self, ctx: JobContext) -> Result<Option<String>, DomainError> {
        let project_id = ctx
            .job
            .project_id
            .ok_or_else(|| DomainError::validation("Job script memerlukan project_id"))?;
        let mut project = self.projects.get(project_id).await?;
        let product = self.products.get(project.product_id).await?;
        ctx.report_progress(0.2).await;

        let prompt = PromptBuilder::new().build_script_prompt(&project, &product);
        let resp = self
            .script_provider
            .generate_script(ScriptRequest {
                prompt,
                product_name: product.name,
                template: project.template,
                target_duration_sec: project.target_duration_sec,
            })
            .await?;

        ctx.report_progress(0.8).await;

        let mut scenes = Vec::with_capacity(resp.scenes.len());
        for (i, s) in resp.scenes.into_iter().enumerate() {
            let scene = Scene {
                id: SceneId::new(),
                project_id,
                idx: if s.idx > 0 { s.idx } else { (i + 1) as i32 },
                narration: Some(s.narration),
                on_screen_text: if s.on_screen_text.trim().is_empty() {
                    None
                } else {
                    Some(s.on_screen_text)
                },
                visual_description: s.visual_description,
                camera_motion: if s.camera_motion.trim().is_empty() {
                    None
                } else {
                    Some(s.camera_motion)
                },
                outfit_id: None,
                duration_sec: s.duration_sec.clamp(2.0, 12.0),
                keyframe_status: SceneStatus::Pending,
                clip_status: SceneStatus::Pending,
                active_keyframe_id: None,
                active_clip_id: None,
                use_ken_burns_fallback: false,
            };
            scenes.push(scene);
        }

        self.scenes.replace_all(project_id, &scenes).await?;
        project.status = ProjectStatus::Keyframes;
        project.updated_at = Utc::now();
        self.projects.update(&project).await?;
        ctx.report_progress(1.0).await;

        Ok(Some(serde_json::json!({ "scene_count": scenes.len() }).to_string()))
    }
}

pub struct TtsJobHandler {
    scenes: Arc<dyn SceneRepository>,
    assets: Arc<dyn AssetRepository>,
    tts: Arc<dyn TtsProvider>,
}

impl TtsJobHandler {
    pub fn new(
        scenes: Arc<dyn SceneRepository>,
        assets: Arc<dyn AssetRepository>,
        tts: Arc<dyn TtsProvider>,
    ) -> Self {
        Self { scenes, assets, tts }
    }
}

#[async_trait]
impl JobHandler for TtsJobHandler {
    async fn handle(&self, ctx: JobContext) -> Result<Option<String>, DomainError> {
        let project_id = ctx
            .job
            .project_id
            .ok_or_else(|| DomainError::validation("Job TTS memerlukan project_id"))?;
        let scenes = self.scenes.list_by_project(project_id).await?;
        let full_text = scenes
            .iter()
            .filter_map(|s| s.narration.as_deref())
            .collect::<Vec<_>>()
            .join(" ");

        ctx.report_progress(0.3).await;
        let result = self
            .tts
            .synthesize(TtsRequest {
                text: full_text,
                language: "id".into(),
                speed: 1.0,
                output_relative_path: format!("projects/{project_id}/audio/voiceover.wav"),
            })
            .await?;

        let asset = Asset {
            id: AssetId::new(),
            project_id,
            scene_id: None,
            kind: AssetKind::Voiceover,
            version: 1,
            path: result.relative_path.clone(),
            sha256: None,
            width: None,
            height: None,
            duration_sec: Some(result.duration_sec),
            source: AssetSource::GeneratedLocal,
            created_at: Utc::now(),
        };
        self.assets.create(&asset).await?;
        ctx.report_progress(1.0).await;

        Ok(Some(
            serde_json::json!({ "asset_id": asset.id, "path": asset.path }).to_string(),
        ))
    }
}

pub struct RenderJobHandler {
    projects: Arc<dyn ProjectRepository>,
    scenes: Arc<dyn SceneRepository>,
    assets: Arc<dyn AssetRepository>,
    settings: Arc<dyn SettingsRepository>,
    storage: Arc<dyn Storage>,
    media: Arc<dyn MediaProcessor>,
    is_preview: bool,
}

impl RenderJobHandler {
    pub fn new(
        projects: Arc<dyn ProjectRepository>,
        scenes: Arc<dyn SceneRepository>,
        assets: Arc<dyn AssetRepository>,
        settings: Arc<dyn SettingsRepository>,
        storage: Arc<dyn Storage>,
        media: Arc<dyn MediaProcessor>,
        is_preview: bool,
    ) -> Self {
        Self {
            projects,
            scenes,
            assets,
            settings,
            storage,
            media,
            is_preview,
        }
    }
}

#[async_trait]
impl JobHandler for RenderJobHandler {
    async fn handle(&self, ctx: JobContext) -> Result<Option<String>, DomainError> {
        let project_id = ctx
            .job
            .project_id
            .ok_or_else(|| DomainError::validation("Job render memerlukan project_id"))?;
        let mut project = self.projects.get(project_id).await?;
        let scenes = self.scenes.list_by_project(project_id).await?;
        let assets = self.assets.list_by_project(project_id).await?;

        let payload_json = ctx
            .job
            .payload
            .as_deref()
            .and_then(|raw| serde_json::from_str::<serde_json::Value>(raw).ok());

        let editing_preset = EditingPreset::from_str_opt(
            payload_json
                .as_ref()
                .and_then(|v| v.get("editing_preset"))
                .and_then(|v| v.as_str()),
        );

        // Generate Karaoke ASS subtitles with J-cut & animated pop-in overlay badge
        let ass_content =
            RenderPlanner::generate_ass_subtitles(&scenes, project.ai_label, editing_preset);
        let ass_rel = format!("projects/{project_id}/subtitles/final.ass");
        self.storage
            .write_bytes(&ass_rel, ass_content.as_bytes())
            .await?;

        let use_nvenc = self
            .settings
            .get("use_nvenc")
            .await?
            .map(|v| v == "true")
            .unwrap_or(false);

        let filename = if self.is_preview {
            "preview.mp4"
        } else {
            "final.mp4"
        };
        let out_rel = format!("projects/{project_id}/renders/{filename}");

        let mut plan = RenderPlanner::build_plan(
            &project,
            &scenes,
            &assets,
            self.is_preview,
            use_nvenc,
            editing_preset,
            Some(ass_rel),
            out_rel.clone(),
        )?;

        if let Some(ref val) = payload_json {
            if let Some(vol) = val.get("music_volume").and_then(|v| v.as_f64()) {
                plan.music_volume = (vol as f32).clamp(0.0, 1.0);
            }
        }

        let ctx_arc = Arc::new(ctx);
        let ctx_for_cb = ctx_arc.clone();
        let handle = tokio::runtime::Handle::current();

        let out_path = self
            .media
            .render(
                &plan,
                Box::new(move |p| {
                    let c = ctx_for_cb.clone();
                    handle.spawn(async move {
                        c.report_progress(p).await;
                    });
                }),
            )
            .await?;

        let asset = Asset {
            id: AssetId::new(),
            project_id,
            scene_id: None,
            kind: AssetKind::Render,
            version: 1,
            path: out_path.clone(),
            sha256: None,
            width: Some(plan.width),
            height: Some(plan.height),
            duration_sec: Some(plan.total_duration_sec),
            source: AssetSource::GeneratedLocal,
            created_at: Utc::now(),
        };
        self.assets.create(&asset).await?;

        if !self.is_preview {
            project.status = ProjectStatus::Done;
            project.updated_at = Utc::now();
            self.projects.update(&project).await?;
        }

        ctx_arc.report_progress(1.0).await;
        Ok(Some(
            serde_json::json!({ "asset_id": asset.id, "path": out_path }).to_string(),
        ))
    }
}
