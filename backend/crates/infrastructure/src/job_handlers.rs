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
    storage: Arc<dyn Storage>,
    media: Arc<dyn MediaProcessor>,
    tts: Arc<dyn TtsProvider>,
}

impl TtsJobHandler {
    pub fn new(
        scenes: Arc<dyn SceneRepository>,
        assets: Arc<dyn AssetRepository>,
        storage: Arc<dyn Storage>,
        media: Arc<dyn MediaProcessor>,
        tts: Arc<dyn TtsProvider>,
    ) -> Self {
        Self {
            scenes,
            assets,
            storage,
            media,
            tts,
        }
    }
}

#[derive(serde::Serialize, serde::Deserialize)]
struct SceneAudioTiming {
    scene_idx: i32,
    duration_sec: f64,
}

#[async_trait]
impl JobHandler for TtsJobHandler {
    async fn handle(&self, ctx: JobContext) -> Result<Option<String>, DomainError> {
        let project_id = ctx
            .job
            .project_id
            .ok_or_else(|| DomainError::validation("Job TTS memerlukan project_id"))?;
        let mut scenes = self.scenes.list_by_project(project_id).await?;
        if scenes.is_empty() {
            return Err(DomainError::validation("Proyek belum memiliki scene"));
        }

        let tmp_dir = self
            .storage
            .data_dir()
            .join("tmp")
            .join(format!("tts_{}", uuid::Uuid::now_v7()));
        tokio::fs::create_dir_all(&tmp_dir)
            .await
            .map_err(|e| DomainError::Storage(e.to_string()))?;

        let total = scenes.len().max(1) as f64;
        let mut trimmed_wavs: Vec<std::path::PathBuf> = Vec::with_capacity(scenes.len());
        let mut timings: Vec<SceneAudioTiming> = Vec::with_capacity(scenes.len());
        let mut total_duration = 0.0;

        // Synthesize EACH scene individually, trim dead silences (>0.28s), and measure EXACT duration!
        for (i, scene) in scenes.iter_mut().enumerate() {
            let text = scene
                .narration
                .as_deref()
                .unwrap_or("")
                .trim()
                .to_string();

            let seg_wav = tmp_dir.join(format!("scene_{:02}.wav", scene.idx));
            if text.is_empty() {
                // Generate silent WAV matching scene.duration_sec
                let _ = tokio::process::Command::new("ffmpeg")
                    .args([
                        "-y",
                        "-f",
                        "lavfi",
                        "-i",
                        "anullsrc=r=44100:cl=stereo",
                        "-t",
                        &format!("{:.3}", scene.duration_sec),
                        "-c:a",
                        "pcm_s16le",
                    ])
                    .arg(&seg_wav)
                    .stdout(std::process::Stdio::null())
                    .stderr(std::process::Stdio::null())
                    .kill_on_drop(true)
                    .status()
                    .await;
            } else {
                let raw_rel = format!("tmp/tts_raw_{}_{:02}.wav", project_id, scene.idx);
                let res = self
                    .tts
                    .synthesize(TtsRequest {
                        text,
                        language: "id".into(),
                        speed: 1.05,
                        output_relative_path: raw_rel,
                    })
                    .await?;
                let raw_abs = self.storage.resolve_safe(&res.relative_path)?;

                // Trim leading/trailing silence & internal gaps > 0.28s, add 0.14s natural breath at end
                let st = tokio::process::Command::new("ffmpeg")
                    .args(["-y", "-i"])
                    .arg(&raw_abs)
                    .args([
                        "-af",
                        "silenceremove=start_periods=1:start_threshold=-40dB:stop_periods=-1:stop_duration=0.28:stop_threshold=-40dB,apad=pad_dur=0.14,aresample=44100,aformat=channel_layouts=stereo",
                        "-c:a",
                        "pcm_s16le",
                    ])
                    .arg(&seg_wav)
                    .stdout(std::process::Stdio::null())
                    .stderr(std::process::Stdio::null())
                    .kill_on_drop(true)
                    .status()
                    .await;
                let _ = self.storage.remove_file(&res.relative_path).await;
                if !matches!(st, Ok(s) if s.success()) || !seg_wav.exists() {
                    return Err(DomainError::Internal(format!(
                        "Gagal memproses audio TTS scene {}",
                        scene.idx
                    )));
                }
            }

            // Probe EXACT duration of this scene's spoken audio so video + subtitle lock 1:1!
            let exact_dur = self
                .media
                .probe(&seg_wav)
                .await
                .ok()
                .and_then(|m| m.duration_sec)
                .unwrap_or(scene.duration_sec)
                .max(0.5);

            scene.duration_sec = (exact_dur * 1000.0).round() / 1000.0;
            self.scenes.save(scene).await?;

            timings.push(SceneAudioTiming {
                scene_idx: scene.idx,
                duration_sec: exact_dur,
            });
            trimmed_wavs.push(seg_wav);
            total_duration += exact_dur;

            ctx.report_progress(0.1 + ((i + 1) as f64 / total) * 0.78)
                .await;
        }

        // Concatenate all exact per-scene WAVs into one continuous synced voiceover
        let concat_txt = tmp_dir.join("audio_concat.txt");
        let list_body = trimmed_wavs
            .iter()
            .map(|p| format!("file '{}'", p.to_string_lossy().replace('\'', "'\\''")))
            .collect::<Vec<_>>()
            .join("\n");
        tokio::fs::write(&concat_txt, list_body)
            .await
            .map_err(|e| DomainError::Storage(e.to_string()))?;

        let out_rel = format!("projects/{project_id}/audio/voiceover_synced.wav");
        let out_abs = self.storage.resolve_safe(&out_rel)?;
        if let Some(parent) = out_abs.parent() {
            tokio::fs::create_dir_all(parent)
                .await
                .map_err(|e| DomainError::Storage(e.to_string()))?;
        }

        let concat_st = tokio::process::Command::new("ffmpeg")
            .args(["-y", "-f", "concat", "-safe", "0", "-i"])
            .arg(&concat_txt)
            .args(["-c:a", "pcm_s16le"])
            .arg(&out_abs)
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .kill_on_drop(true)
            .status()
            .await
            .map_err(|e| DomainError::DependencyUnavailable(format!("FFmpeg audio concat gagal: {e}")))?;

        let _ = tokio::fs::remove_dir_all(&tmp_dir).await;
        if !concat_st.success() {
            return Err(DomainError::Internal("Gagal menggabungkan audio TTS per scene".into()));
        }

        // Persist exact per-scene timings so RenderJobHandler knows audio is pre-trimmed & synced
        let timings_rel = format!("projects/{project_id}/audio/timings.json");
        let timings_json = serde_json::to_string_pretty(&timings).unwrap_or_else(|_| "[]".into());
        self.storage
            .write_bytes(&timings_rel, timings_json.as_bytes())
            .await?;

        let asset = Asset {
            id: AssetId::new(),
            project_id,
            scene_id: None,
            kind: AssetKind::Voiceover,
            version: 1,
            path: out_rel.clone(),
            sha256: None,
            width: None,
            height: None,
            duration_sec: Some(total_duration),
            source: AssetSource::GeneratedLocal,
            created_at: Utc::now(),
        };
        self.assets.create(&asset).await?;
        ctx.report_progress(1.0).await;

        Ok(Some(
            serde_json::json!({
                "asset_id": asset.id,
                "path": asset.path,
                "duration_sec": total_duration,
                "synced_scenes": timings.len()
            })
            .to_string(),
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
        let mut scenes = self.scenes.list_by_project(project_id).await?;
        let assets = self.assets.list_by_project(project_id).await?;

        // Ensure scenes + subtitles NEVER drift from the active voiceover duration!
        // If using a legacy single-file voiceover (e.g. voiceover.mp3) or custom recording whose
        // actual duration differs from sum(scenes.duration_sec), redistribute scene durations
        // proportionally by narration character weight so video + subtitle lock to the voiceover.
        let latest_vo = assets
            .iter()
            .filter(|a| a.kind == AssetKind::Voiceover)
            .max_by_key(|a| a.created_at);

        if let Some(vo_asset) = latest_vo {
            if !vo_asset.path.ends_with("voiceover_synced.wav") {
                if let Ok(vo_abs) = self.storage.resolve_safe(&vo_asset.path) {
                    if let Ok(meta) = self.media.probe(&vo_abs).await {
                        if let Some(vo_dur) = meta.duration_sec.filter(|&d| d > 1.0) {
                            let scenes_total: f64 = scenes.iter().map(|s| s.duration_sec).sum();
                            if (vo_dur - scenes_total).abs() > 0.4 && !scenes.is_empty() {
                                let weights: Vec<f64> = scenes
                                    .iter()
                                    .map(|s| {
                                        s.narration
                                            .as_deref()
                                            .map(|t| t.trim().chars().count().max(10) as f64)
                                            .unwrap_or(20.0)
                                    })
                                    .collect();
                                let total_weight: f64 = weights.iter().sum::<f64>().max(1.0);
                                for (scene, w) in scenes.iter_mut().zip(weights.iter()) {
                                    let scaled = vo_dur * (w / total_weight);
                                    scene.duration_sec = (scaled * 1000.0).round() / 1000.0;
                                    self.scenes.save(scene).await?;
                                }
                            }
                        }
                    }
                }
            }
        }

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

        // Do NOT run global silenceremove during final render — it unpredictably shifts audio
        // timestamps relative to ASS subtitles! (Per-scene TTS already trims silences before
        // measuring exact durations; legacy/custom recordings stay locked to their probed length.)
        plan.trim_silences = false;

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
