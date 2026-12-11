use crate::value::{AssetId, AssetKind, OutfitId, ProjectId, SceneDuration, SceneId, SceneStatus};
use crate::DomainError;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Scene {
    pub id: SceneId,
    pub project_id: ProjectId,
    pub idx: i32,
    pub narration: Option<String>,
    pub on_screen_text: Option<String>,
    pub visual_description: String,
    pub camera_motion: Option<String>,
    pub outfit_id: Option<OutfitId>,
    pub duration_sec: f64,
    pub keyframe_status: SceneStatus,
    pub clip_status: SceneStatus,
    pub active_keyframe_id: Option<AssetId>,
    pub active_clip_id: Option<AssetId>,
    pub use_ken_burns_fallback: bool,
}

impl Scene {
    pub fn validate(&self) -> Result<(), DomainError> {
        SceneDuration::new(self.duration_sec)?;
        if let Some(ref text) = self.on_screen_text {
            let word_count = text.split_whitespace().count();
            if word_count > 5 {
                return Err(DomainError::validation_field(
                    "on_screen_text",
                    "Teks layar maksimal 5 kata",
                    format!("Scene {} memiliki teks layar lebih dari 5 kata ({word_count})", self.idx),
                ));
            }
        }
        if self.visual_description.trim().is_empty() {
            return Err(DomainError::validation_field(
                "visual_description",
                "Deskripsi visual wajib diisi",
                format!("Scene {} tidak memiliki deskripsi visual", self.idx),
            ));
        }
        Ok(())
    }

    pub fn mark_awaiting(&mut self, kind: AssetKind) -> Result<(), DomainError> {
        match kind {
            AssetKind::Keyframe => {
                if !matches!(self.keyframe_status, SceneStatus::Pending | SceneStatus::Failed) {
                    return Err(DomainError::InvalidState(format!(
                        "Keyframe scene {} tidak bisa mulai menunggu dari status {:?}",
                        self.idx, self.keyframe_status
                    )));
                }
                self.keyframe_status = SceneStatus::Awaiting;
                Ok(())
            }
            AssetKind::Clip => {
                if self.keyframe_status != SceneStatus::Approved {
                    return Err(DomainError::InvalidState(format!(
                        "Setujui keyframe scene {} dulu sebelum membuat klip",
                        self.idx
                    )));
                }
                if !matches!(self.clip_status, SceneStatus::Pending | SceneStatus::Failed) {
                    return Err(DomainError::InvalidState(format!(
                        "Klip scene {} tidak bisa mulai menunggu dari status {:?}",
                        self.idx, self.clip_status
                    )));
                }
                self.clip_status = SceneStatus::Awaiting;
                Ok(())
            }
            _ => Err(DomainError::validation("Hanya keyframe atau clip yang dapat ditandai awaiting")),
        }
    }

    pub fn cancel_awaiting(&mut self, kind: AssetKind) {
        match kind {
            AssetKind::Keyframe if self.keyframe_status == SceneStatus::Awaiting => {
                self.keyframe_status = SceneStatus::Pending;
            }
            AssetKind::Clip if self.clip_status == SceneStatus::Awaiting => {
                self.clip_status = SceneStatus::Pending;
            }
            _ => {}
        }
    }

    pub fn attach_asset(&mut self, kind: AssetKind, asset_id: AssetId) -> Result<(), DomainError> {
        match kind {
            AssetKind::Keyframe => {
                self.active_keyframe_id = Some(asset_id);
                self.keyframe_status = SceneStatus::Ready;
                Ok(())
            }
            AssetKind::Clip => {
                if self.keyframe_status != SceneStatus::Approved {
                    return Err(DomainError::InvalidState(format!(
                        "Keyframe scene {} harus disetujui sebelum menempel klip",
                        self.idx
                    )));
                }
                self.active_clip_id = Some(asset_id);
                self.clip_status = SceneStatus::Ready;
                Ok(())
            }
            _ => Err(DomainError::validation("Jenis aset tidak cocok untuk scene")),
        }
    }

    pub fn approve(&mut self, kind: AssetKind) -> Result<(), DomainError> {
        match kind {
            AssetKind::Keyframe => {
                if self.keyframe_status != SceneStatus::Ready {
                    return Err(DomainError::InvalidState(format!(
                        "Keyframe scene {} harus berstatus ready untuk disetujui (saat ini {:?})",
                        self.idx, self.keyframe_status
                    )));
                }
                if self.active_keyframe_id.is_none() {
                    return Err(DomainError::InvalidState(
                        "Tidak ada aset keyframe aktif untuk disetujui".into(),
                    ));
                }
                self.keyframe_status = SceneStatus::Approved;
                Ok(())
            }
            AssetKind::Clip => {
                if self.clip_status != SceneStatus::Ready {
                    return Err(DomainError::InvalidState(format!(
                        "Klip scene {} harus berstatus ready untuk disetujui (saat ini {:?})",
                        self.idx, self.clip_status
                    )));
                }
                if self.active_clip_id.is_none() {
                    return Err(DomainError::InvalidState(
                        "Tidak ada aset klip aktif untuk disetujui".into(),
                    ));
                }
                self.clip_status = SceneStatus::Approved;
                Ok(())
            }
            _ => Err(DomainError::validation("Hanya keyframe atau clip yang dapat disetujui")),
        }
    }

    pub fn regenerate(&mut self, kind: AssetKind) -> Result<(), DomainError> {
        match kind {
            AssetKind::Keyframe => {
                if !matches!(self.keyframe_status, SceneStatus::Ready | SceneStatus::Approved | SceneStatus::Failed) {
                    return Err(DomainError::InvalidState(format!(
                        "Keyframe scene {} belum bisa diulang dari status {:?}",
                        self.idx, self.keyframe_status
                    )));
                }
                self.keyframe_status = SceneStatus::Pending;
                self.active_keyframe_id = None;
                Ok(())
            }
            AssetKind::Clip => {
                if !matches!(self.clip_status, SceneStatus::Ready | SceneStatus::Approved | SceneStatus::Failed) {
                    return Err(DomainError::InvalidState(format!(
                        "Klip scene {} belum bisa diulang dari status {:?}",
                        self.idx, self.clip_status
                    )));
                }
                self.clip_status = SceneStatus::Pending;
                self.active_clip_id = None;
                Ok(())
            }
            _ => Err(DomainError::validation("Hanya keyframe atau clip yang dapat diulang")),
        }
    }

    pub fn mark_failed(&mut self, kind: AssetKind) {
        match kind {
            AssetKind::Keyframe => self.keyframe_status = SceneStatus::Failed,
            AssetKind::Clip => self.clip_status = SceneStatus::Failed,
            _ => {}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample_scene() -> Scene {
        Scene {
            id: SceneId::new(),
            project_id: ProjectId::new(),
            idx: 1,
            narration: Some("Tas ransel ini muat laptop 15 inci.".into()),
            on_screen_text: Some("Muat Laptop 15 Inci".into()),
            visual_description: "Karakter memegang tas ransel di kamar terang".into(),
            camera_motion: Some("Slow zoom in".into()),
            outfit_id: None,
            duration_sec: 5.0,
            keyframe_status: SceneStatus::Pending,
            clip_status: SceneStatus::Pending,
            active_keyframe_id: None,
            active_clip_id: None,
            use_ken_burns_fallback: false,
        }
    }

    #[test]
    fn valid_scene_lifecycle() {
        let mut s = sample_scene();
        assert!(s.validate().is_ok());

        // Cannot await clip before keyframe approved
        assert!(s.mark_awaiting(AssetKind::Clip).is_err());

        // Keyframe: pending -> awaiting -> ready -> approved
        s.mark_awaiting(AssetKind::Keyframe).unwrap();
        assert_eq!(s.keyframe_status, SceneStatus::Awaiting);

        let kf_id = AssetId::new();
        s.attach_asset(AssetKind::Keyframe, kf_id).unwrap();
        assert_eq!(s.keyframe_status, SceneStatus::Ready);

        s.approve(AssetKind::Keyframe).unwrap();
        assert_eq!(s.keyframe_status, SceneStatus::Approved);

        // Clip: pending -> awaiting -> ready -> approved
        s.mark_awaiting(AssetKind::Clip).unwrap();
        let clip_id = AssetId::new();
        s.attach_asset(AssetKind::Clip, clip_id).unwrap();
        s.approve(AssetKind::Clip).unwrap();
        assert_eq!(s.clip_status, SceneStatus::Approved);

        // Regenerate clears active id and returns to pending
        s.regenerate(AssetKind::Clip).unwrap();
        assert_eq!(s.clip_status, SceneStatus::Pending);
        assert!(s.active_clip_id.is_none());
    }

    #[test]
    fn rejects_invalid_duration_and_long_on_screen_text() {
        let mut s = sample_scene();
        s.duration_sec = 1.0;
        assert!(s.validate().is_err());

        s.duration_sec = 5.0;
        s.on_screen_text = Some("Satu dua tiga empat lima enam".into());
        assert!(s.validate().is_err());
    }
}
