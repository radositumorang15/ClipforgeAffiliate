use crate::AppError;
use domain::entities::Scene;
use domain::ports::ScriptResponse;
use domain::value::{ProjectId, SceneId, SceneStatus};
use domain::DomainError;

pub struct ScriptValidator;

impl ScriptValidator {
    /// Extracts JSON from raw text (tolerating markdown ```json ... ``` fences) and converts to validated Scene entities.
    pub fn parse_and_validate(
        project_id: ProjectId,
        raw_json: &str,
    ) -> Result<Vec<Scene>, AppError> {
        let trimmed = raw_json.trim();
        let json_str = if let Some(start) = trimmed.find('{') {
            if let Some(end) = trimmed.rfind('}') {
                &trimmed[start..=end]
            } else {
                trimmed
            }
        } else {
            trimmed
        };

        let parsed: ScriptResponse = serde_json::from_str(json_str)
            .map_err(|e| AppError::InvalidJson(format!("Gagal membaca JSON script: {e}")))?;

        if parsed.scenes.is_empty() {
            return Err(DomainError::validation("Script harus memiliki minimal 1 scene").into());
        }

        let mut scenes = Vec::with_capacity(parsed.scenes.len());
        for (i, spec) in parsed.scenes.into_iter().enumerate() {
            let idx = if spec.idx > 0 { spec.idx } else { (i + 1) as i32 };
            let scene = Scene {
                id: SceneId::new(),
                project_id,
                idx,
                narration: Some(spec.narration.trim().to_string()),
                on_screen_text: if spec.on_screen_text.trim().is_empty() {
                    None
                } else {
                    Some(spec.on_screen_text.trim().to_string())
                },
                visual_description: spec.visual_description.trim().to_string(),
                camera_motion: if spec.camera_motion.trim().is_empty() {
                    None
                } else {
                    Some(spec.camera_motion.trim().to_string())
                },
                outfit_id: None,
                duration_sec: spec.duration_sec.clamp(2.0, 12.0),
                keyframe_status: SceneStatus::Pending,
                clip_status: SceneStatus::Pending,
                active_keyframe_id: None,
                active_clip_id: None,
                use_ken_burns_fallback: false,
            };
            scene.validate()?;
            scenes.push(scene);
        }

        scenes.sort_by_key(|s| s.idx);
        Ok(scenes)
    }
}
