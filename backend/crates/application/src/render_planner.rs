use domain::entities::{Asset, Project, Scene};
use domain::ports::{EditingPreset, RenderPlan, RenderSegment};
use domain::value::{AssetId, AssetKind};
use domain::DomainError;
use std::collections::HashMap;

pub struct RenderPlanner;

impl RenderPlanner {
    #[allow(clippy::too_many_arguments)]
    pub fn build_plan(
        project: &Project,
        scenes: &[Scene],
        assets: &[Asset],
        is_preview: bool,
        use_nvenc: bool,
        editing_preset: EditingPreset,
        subtitle_ass_path: Option<String>,
        output_path: String,
    ) -> Result<RenderPlan, DomainError> {
        if scenes.is_empty() {
            return Err(DomainError::validation(
                "Proyek belum memiliki scene untuk dirender",
            ));
        }

        let asset_map: HashMap<AssetId, &Asset> = assets.iter().map(|a| (a.id, a)).collect();
        let mut segments = Vec::new();
        let mut total_duration_sec = 0.0;

        let max_shot = editing_preset.max_shot_sec();
        let trim_in_default = editing_preset.trim_in_sec();
        let punch_max = editing_preset.punch_in_scale();

        for (s_i, scene) in scenes.iter().enumerate() {
            let (input_path, is_image_fallback, clip_dur) = Self::resolve_scene_source(scene, &asset_map)?;
            let target_dur = scene.duration_sec.max(2.0);

            // Split scenes longer than max_shot into 2 dynamic shots (wide + punch-in close-up)
            // so composition never looks monotonous!
            if target_dur > max_shot {
                let first_dur = (target_dur * 0.52).clamp(2.0, max_shot);
                let second_dur = (target_dur - first_dur).max(1.8);
                let trim_in_a = if is_image_fallback {
                    0.0
                } else {
                    trim_in_default.min((clip_dur.unwrap_or(6.0) - first_dur).max(0.0))
                };
                let trim_in_b = if is_image_fallback {
                    0.0
                } else {
                    (trim_in_a + first_dur * 0.65)
                        .min((clip_dur.unwrap_or(6.0) - second_dur).max(0.0))
                };

                // Shot A: Normal framing with gentle movement
                segments.push(RenderSegment {
                    scene_idx: scene.idx,
                    shot_idx: 1,
                    input_path: input_path.clone(),
                    is_image_fallback,
                    trim_in_sec: trim_in_a,
                    duration_sec: first_dur,
                    punch_in_start: 1.0,
                    punch_in_end: 1.04,
                    on_screen_text: scene.on_screen_text.clone(),
                });

                // Shot B: Dynamic punch-in crop (1.06 -> 1.15) to vary composition
                segments.push(RenderSegment {
                    scene_idx: scene.idx,
                    shot_idx: 2,
                    input_path,
                    is_image_fallback,
                    trim_in_sec: trim_in_b,
                    duration_sec: second_dur,
                    punch_in_start: 1.06,
                    punch_in_end: punch_max,
                    on_screen_text: None,
                });
                total_duration_sec += first_dur + second_dur;
            } else {
                let trim_in = if is_image_fallback {
                    0.0
                } else {
                    trim_in_default.min((clip_dur.unwrap_or(6.0) - target_dur).max(0.0))
                };
                // Alternate subtle punch-in on odd scenes for visual rhythm
                let (p_start, p_end) = if s_i % 2 == 1 {
                    (1.02, punch_max)
                } else {
                    (1.0, 1.05)
                };
                segments.push(RenderSegment {
                    scene_idx: scene.idx,
                    shot_idx: 1,
                    input_path,
                    is_image_fallback,
                    trim_in_sec: trim_in,
                    duration_sec: target_dur,
                    punch_in_start: p_start,
                    punch_in_end: p_end,
                    on_screen_text: scene.on_screen_text.clone(),
                });
                total_duration_sec += target_dur;
            }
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
            editing_preset,
            trim_silences: true,
            duck_music: true,
            add_room_tone: true,
            segments,
            voiceover_path,
            music_path,
            music_volume: 0.14, // ~ -17 to -20 dB with sidechain ducking
            subtitle_ass_path,
            output_path,
            total_duration_sec,
        })
    }

    fn resolve_scene_source(
        scene: &Scene,
        asset_map: &HashMap<AssetId, &Asset>,
    ) -> Result<(String, bool, Option<f64>), DomainError> {
        if !scene.use_ken_burns_fallback {
            if let Some(clip_id) = scene.active_clip_id {
                if let Some(clip) = asset_map.get(&clip_id) {
                    return Ok((clip.path.clone(), false, clip.duration_sec));
                }
            }
        }
        if let Some(kf_id) = scene.active_keyframe_id {
            if let Some(kf) = asset_map.get(&kf_id) {
                return Ok((kf.path.clone(), true, None));
            }
        }
        Err(DomainError::validation(format!(
            "Scene {} belum memiliki keyframe atau klip",
            scene.idx
        )))
    }

    /// Generates ASS subtitles with:
    /// - 3-4 words per line with per-word karaoke highlight ({\k...})
    /// - J-cut offset (narration starts 0.25s ahead of visual cut on scene 2+)
    /// - Animated pop-in orange overlay badge (appears 1.8-2.4s then fades out!)
    pub fn generate_ass_subtitles(
        scenes: &[Scene],
        ai_label: bool,
        preset: EditingPreset,
    ) -> String {
        let mut ass = String::from(
            "[Script Info]\n\
             ScriptType: v4.00+\n\
             PlayResX: 1080\n\
             PlayResY: 1920\n\
             ScaledBorderAndShadow: yes\n\n\
             [V4+ Styles]\n\
             Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\n\
             Style: Subtitle,Nata Sans,60,&H004085F6,&H00FFFFFF,&H00191719,&H80191719,1,0,0,0,100,100,0,0,1,5,0,2,64,64,230,1\n\
             Style: OverlayBadge,Nata Sans,62,&H00FFFFFF,&H000000FF,&H004085F6,&H004085F6,1,0,0,0,100,100,0,0,3,20,0,8,64,64,190,1\n\
             Style: AiLabel,Nata Sans,30,&H80FFFFFF,&H000000FF,&H80191719,&H00000000,0,0,0,0,100,100,0,0,1,2,0,9,40,40,48,1\n\n\
             [Events]\n\
             Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n",
        );

        let j_cut = preset.j_cut_offset_sec();
        let mut cursor = 0.0;

        for (idx, scene) in scenes.iter().enumerate() {
            let start = cursor;
            let end = cursor + scene.duration_sec;

            // Narration karaoke: lead by J-cut on scene 2+ so audio bridges cuts naturally
            let speech_start = if idx > 0 {
                (start - j_cut).max(0.0)
            } else {
                start
            };
            let speech_dur = (end - speech_start).max(1.0);

            if let Some(ref narration) = scene.narration {
                let words: Vec<&str> = narration.split_whitespace().collect();
                if !words.is_empty() {
                    // 4 words per line (3-5 words max, clean phrasing)
                    let chunks: Vec<&[&str]> = words.chunks(4).collect();
                    let total_chars: usize = words.iter().map(|w| w.len().max(2)).sum();
                    let mut c_cursor = speech_start;

                    for chunk in chunks {
                        let chunk_chars: usize = chunk.iter().map(|w| w.len().max(2)).sum();
                        let chunk_dur =
                            speech_dur * (chunk_chars as f64 / total_chars.max(1) as f64);
                        let cs = c_cursor;
                        let ce = (c_cursor + chunk_dur).min(end);

                        // Build karaoke {\k<cs>} per word
                        let mut karaoke_line = String::from("{\\fad(80,80)}");
                        for (wi, word) in chunk.iter().enumerate() {
                            let w_dur = chunk_dur
                                * (word.len().max(2) as f64 / chunk_chars.max(1) as f64);
                            let cs_units = (w_dur * 100.0).round().max(10.0) as u64;
                            if wi > 0 {
                                karaoke_line.push(' ');
                            }
                            karaoke_line.push_str(&format!("{{\\k{cs_units}}}{}", escape_ass(word)));
                        }

                        ass.push_str(&format!(
                            "Dialogue: 0,{},{},Subtitle,,0,0,0,,{}\n",
                            fmt_ass_time(cs),
                            fmt_ass_time(ce),
                            karaoke_line,
                        ));
                        c_cursor = ce;
                    }
                }
            }

            // Animated pop-in orange overlay badge: visible for 1.8 - 2.3s then fades out
            if let Some(ref overlay) = scene.on_screen_text {
                if !overlay.trim().is_empty() {
                    let badge_dur = (scene.duration_sec * 0.48).clamp(1.6, 2.4);
                    let badge_start = start + 0.15;
                    let badge_end = (badge_start + badge_dur).min(end - 0.1);
                    if badge_end > badge_start {
                        ass.push_str(&format!(
                            "Dialogue: 1,{},{},OverlayBadge,,0,0,0,,{{\\fad(160,220)\\fscx85\\fscy85\\t(0,180,\\fscx100\\fscy100)}}{}\n",
                            fmt_ass_time(badge_start),
                            fmt_ass_time(badge_end),
                            escape_ass(overlay.trim()),
                        ));
                    }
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
    let total_cs = (sec.max(0.0) * 100.0).round() as u64;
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
    fn splits_long_scene_into_two_dynamic_shots_and_generates_karaoke_ass() {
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
            narration: Some("Halo ini review singkat tas ransel keren banget".into()),
            on_screen_text: Some("Tas Ransel Keren".into()),
            visual_description: "Karakter tersenyum".into(),
            camera_motion: None,
            outfit_id: None,
            duration_sec: 6.0,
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
            std::slice::from_ref(&scene),
            &[asset],
            true,
            false,
            EditingPreset::Showcase,
            None,
            "projects/test/renders/preview.mp4".into(),
        )
        .unwrap();

        assert_eq!(plan.width, 540);
        assert_eq!(plan.height, 960);
        // 6s scene > 3.8s max_shot -> automatically split into 2 dynamic shots!
        assert_eq!(plan.segments.len(), 2);
        assert!(plan.segments[1].punch_in_end > plan.segments[0].punch_in_end);

        let ass = RenderPlanner::generate_ass_subtitles(&[scene], true, EditingPreset::Showcase);
        assert!(ass.contains("{\\k"));
        assert!(ass.contains("\\fad(160,220)"));
        assert!(ass.contains("Tas Ransel Keren"));
        assert!(ass.contains("Konten dibuat dengan AI"));
    }
}
