use domain::entities::{Asset, Project, Scene};
use domain::ports::{RenderPlan, RenderSegment};
use domain::value::{AssetId, AssetKind};
use domain::DomainError;
use std::collections::HashMap;

pub struct RenderPlanner;

impl RenderPlanner {
    pub fn build_plan(
        project: &Project,
        scenes: &[Scene],
        assets: &[Asset],
        is_preview: bool,
        use_nvenc: bool,
        subtitle_ass_path: Option<String>,
        output_path: String,
    ) -> Result<RenderPlan, DomainError> {
        if scenes.is_empty() {
            return Err(DomainError::validation(
                "Proyek belum memiliki scene untuk dirender",
            ));
        }

        let asset_map: HashMap<AssetId, &Asset> = assets.iter().map(|a| (a.id, a)).collect();
        let mut segments = Vec::with_capacity(scenes.len());
        let mut total_duration_sec = 0.0;

        for scene in scenes {
            // Prefer active clip unless Ken Burns fallback is forced or clip missing
            let (input_path, is_image_fallback) = if !scene.use_ken_burns_fallback {
                if let Some(clip_id) = scene.active_clip_id {
                    if let Some(clip) = asset_map.get(&clip_id) {
                        (clip.path.clone(), false)
                    } else if let Some(kf_id) = scene.active_keyframe_id {
                        let kf = asset_map.get(&kf_id).ok_or_else(|| {
                            DomainError::validation(format!(
                                "Aset keyframe scene {} tidak ditemukan",
                                scene.idx
                            ))
                        })?;
                        (kf.path.clone(), true)
                    } else {
                        return Err(DomainError::validation(format!(
                            "Scene {} belum memiliki klip maupun keyframe",
                            scene.idx
                        )));
                    }
                } else if let Some(kf_id) = scene.active_keyframe_id {
                    // Fallback to Ken Burns on keyframe (PRD 6.10 & 11)
                    let kf = asset_map.get(&kf_id).ok_or_else(|| {
                        DomainError::validation(format!(
                            "Aset keyframe scene {} tidak ditemukan",
                            scene.idx
                        ))
                    })?;
                    (kf.path.clone(), true)
                } else {
                    return Err(DomainError::validation(format!(
                        "Scene {} belum memiliki keyframe atau klip",
                        scene.idx
                    )));
                }
            } else if let Some(kf_id) = scene.active_keyframe_id {
                let kf = asset_map.get(&kf_id).ok_or_else(|| {
                    DomainError::validation(format!(
                        "Aset keyframe scene {} tidak ditemukan",
                        scene.idx
                    ))
                })?;
                (kf.path.clone(), true)
            } else {
                return Err(DomainError::validation(format!(
                    "Scene {} memakai fallback Ken Burns tetapi belum punya keyframe",
                    scene.idx
                )));
            };

            total_duration_sec += scene.duration_sec;
            segments.push(RenderSegment {
                scene_idx: scene.idx,
                input_path,
                is_image_fallback,
                duration_sec: scene.duration_sec,
                on_screen_text: scene.on_screen_text.clone(),
            });
        }

        let voiceover_path = assets
            .iter()
            .filter(|a| a.kind == AssetKind::Voiceover)
            .max_by_key(|a| a.created_at)
            .map(|a| a.path.clone());

        let music_path = assets
            .iter()
            .filter(|a| a.kind == AssetKind::Music)
            .max_by_key(|a| a.created_at)
            .map(|a| a.path.clone());

        let (width, height, crf) = if is_preview {
            (540, 960, 28)
        } else {
            (1080, 1920, 20)
        };

        Ok(RenderPlan {
            project_id: project.id.to_string(),
            width,
            height,
            fps: 30,
            crf,
            is_preview,
            use_nvenc,
            ai_label: project.ai_label,
            segments,
            voiceover_path,
            music_path,
            music_volume: 0.18,
            subtitle_ass_path,
            output_path,
            total_duration_sec,
        })
    }

    /// Generates an ASS subtitle file from scene narrations and on_screen_text overlays.
    pub fn generate_ass_subtitles(scenes: &[Scene], ai_label: bool) -> String {
        let mut ass = String::from(
            "[Script Info]\n\
             ScriptType: v4.00+\n\
             PlayResX: 1080\n\
             PlayResY: 1920\n\
             ScaledBorderAndShadow: yes\n\n\
             [V4+ Styles]\n\
             Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\n\
             Style: Subtitle,Nata Sans,56,&H00FFFFFF,&H000000FF,&H00191719,&H80191719,1,0,0,0,100,100,0,0,1,4,0,2,60,60,220,1\n\
             Style: OverlayBadge,Nata Sans,64,&H00FFFFFF,&H000000FF,&H004085F6,&H004085F6,1,0,0,0,100,100,0,0,3,18,0,8,60,60,180,1\n\
             Style: AiLabel,Nata Sans,32,&H80FFFFFF,&H000000FF,&H80191719,&H00000000,0,0,0,0,100,100,0,0,1,2,0,9,40,40,48,1\n\n\
             [Events]\n\
             Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n",
        );

        let mut cursor = 0.0;
        for scene in scenes {
            let start = cursor;
            let end = cursor + scene.duration_sec;

            if let Some(ref narration) = scene.narration {
                let words: Vec<&str> = narration.split_whitespace().collect();
                if !words.is_empty() {
                    let chunks: Vec<String> = words
                        .chunks(6)
                        .map(|c| c.join(" "))
                        .collect();
                    let chunk_dur = scene.duration_sec / (chunks.len() as f64);
                    for (idx, chunk) in chunks.into_iter().enumerate() {
                        let cs = start + (idx as f64) * chunk_dur;
                        let ce = cs + chunk_dur;
                        ass.push_str(&format!(
                            "Dialogue: 0,{},{},Subtitle,,0,0,0,,{}\n",
                            fmt_ass_time(cs),
                            fmt_ass_time(ce),
                            escape_ass(&chunk),
                        ));
                    }
                }
            }

            if let Some(ref overlay) = scene.on_screen_text {
                if !overlay.trim().is_empty() {
                    ass.push_str(&format!(
                        "Dialogue: 1,{},{},OverlayBadge,,0,0,0,,{}\n",
                        fmt_ass_time(start),
                        fmt_ass_time(end),
                        escape_ass(overlay.trim()),
                    ));
                }
            }

            cursor = end;
        }

        if ai_label && cursor > 0.0 {
            ass.push_str(&format!(
                "Dialogue: 2,{},{},AiLabel,,0,0,0,,Konten dibuat dengan AI\n",
                fmt_ass_time(0.0),
                fmt_ass_time(cursor),
            ));
        }

        ass
    }
}

fn fmt_ass_time(sec: f64) -> String {
    let total_cs = (sec * 100.0).round() as u64;
    let cs = total_cs % 100;
    let total_s = total_cs / 100;
    let s = total_s % 60;
    let total_m = total_s / 60;
    let m = total_m % 60;
    let h = total_m / 60;
    format!("{h}:{m:02}:{s:02}.{cs:02}")
}

fn escape_ass(s: &str) -> String {
    s.replace('{', "(").replace('}', ")").replace('\n', "\\N")
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::Utc;
    use domain::value::*;

    #[test]
    fn builds_plan_with_ken_burns_fallback_when_clip_missing() {
        let project_id = ProjectId::new();
        let project = Project {
            id: project_id,
            title: "Test".into(),
            character_id: CharacterId::new(),
            product_id: ProductId::new(),
            outfit_id: None,
            template: ProjectTemplate::Review,
            target_duration_sec: 15,
            language: "id".into(),
            setting: None,
            status: ProjectStatus::Rendering,
            style_preset: None,
            ai_label: true,
            is_favorite: false,
            created_at: Utc::now(),
            updated_at: Utc::now(),
        };

        let kf_id = AssetId::new();
        let scene = Scene {
            id: SceneId::new(),
            project_id,
            idx: 1,
            narration: Some("Halo ini review singkat tas ransel keren".into()),
            on_screen_text: Some("Tas Ransel Keren".into()),
            visual_description: "Karakter tersenyum".into(),
            camera_motion: None,
            outfit_id: None,
            duration_sec: 5.0,
            keyframe_status: SceneStatus::Approved,
            clip_status: SceneStatus::Pending,
            active_keyframe_id: Some(kf_id),
            active_clip_id: None,
            use_ken_burns_fallback: false,
        };

        let asset = Asset {
            id: kf_id,
            project_id,
            scene_id: Some(scene.id),
            kind: AssetKind::Keyframe,
            version: 1,
            path: "projects/test/keyframes/scene_01_v1.png".into(),
            sha256: None,
            width: Some(1080),
            height: Some(1920),
            duration_sec: None,
            source: AssetSource::ManualImport,
            created_at: Utc::now(),
        };

        let plan = RenderPlanner::build_plan(
            &project,
            &[scene.clone()],
            &[asset],
            true,
            false,
            None,
            "projects/test/renders/preview.mp4".into(),
        )
        .unwrap();

        assert_eq!(plan.width, 540);
        assert_eq!(plan.height, 960);
        assert_eq!(plan.segments.len(), 1);
        assert!(plan.segments[0].is_image_fallback);

        let ass = RenderPlanner::generate_ass_subtitles(&[scene], true);
        assert!(ass.contains("Tas Ransel Keren"));
        assert!(ass.contains("Konten dibuat dengan AI"));
    }
}
