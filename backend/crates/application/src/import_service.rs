use chrono::Utc;
use domain::entities::{Asset, ImportCandidate};
use domain::ports::{AssetRepository, ImportRepository, MediaProcessor, SceneRepository, Storage};
use domain::value::{
    AssetId, AssetKind, AssetSource, ImportCandidateId, ImportStatus, SceneId,
};
use domain::DomainError;
use regex::Regex;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use tracing::info;

pub struct ImportService {
    imports: Arc<dyn ImportRepository>,
    scenes: Arc<dyn SceneRepository>,
    assets: Arc<dyn AssetRepository>,
    storage: Arc<dyn Storage>,
    media: Arc<dyn MediaProcessor>,
    scene_regex: Regex,
}

impl ImportService {
    pub fn new(
        imports: Arc<dyn ImportRepository>,
        scenes: Arc<dyn SceneRepository>,
        assets: Arc<dyn AssetRepository>,
        storage: Arc<dyn Storage>,
        media: Arc<dyn MediaProcessor>,
    ) -> Self {
        Self {
            imports,
            scenes,
            assets,
            storage,
            media,
            scene_regex: Regex::new(r"(?i)scene[_\-\s]?(\d+)").expect("valid regex"),
        }
    }

    pub fn detect_asset_kind(path: &Path) -> Option<AssetKind> {
        let ext = path.extension()?.to_str()?.to_ascii_lowercase();
        match ext.as_str() {
            "png" | "jpg" | "jpeg" | "webp" => Some(AssetKind::Keyframe),
            "mp4" | "mov" | "webm" => Some(AssetKind::Clip),
            _ => None,
        }
    }

    pub fn detect_scene_idx(&self, path: &Path) -> Option<i32> {
        let name = path.file_name()?.to_str()?;
        self.scene_regex
            .captures(name)
            .and_then(|c| c.get(1))
            .and_then(|m| m.as_str().parse::<i32>().ok())
    }

    /// Processes a new file discovered by the folder watcher.
    pub async fn ingest_watched_file(
        &self,
        source_path: PathBuf,
        sha256: String,
    ) -> Result<Option<ImportCandidate>, DomainError> {
        let Some(kind) = Self::detect_asset_kind(&source_path) else {
            return Ok(None);
        };

        if self.imports.find_by_sha256(&sha256).await?.is_some() {
            return Ok(None);
        }

        let detected_idx = self.detect_scene_idx(&source_path);

        // Copy to inbox first so we own a stable copy even if user deletes from Downloads
        let ext = source_path
            .extension()
            .and_then(|e| e.to_str())
            .unwrap_or("bin");
        let candidate_id = ImportCandidateId::new();
        let inbox_rel = format!("inbox/{candidate_id}.{ext}");
        let (stored_rel, _) = self.storage.copy_from(&source_path, &inbox_rel).await?;

        let mut candidate = ImportCandidate {
            id: candidate_id,
            source_path: stored_rel.clone(),
            sha256: sha256.clone(),
            detected_scene_idx: detected_idx,
            assigned_scene_id: None,
            status: ImportStatus::New,
            created_at: Utc::now(),
        };

        // Try auto-assign to currently awaiting scene
        if let Some((awaiting_scene, awaiting_kind)) = self.scenes.find_awaiting().await? {
            let matches_idx = detected_idx.map(|i| i == awaiting_scene.idx).unwrap_or(true);
            if awaiting_kind == kind && matches_idx {
                self.attach_file_to_scene(
                    awaiting_scene.id,
                    kind,
                    &self.storage.resolve_safe(&stored_rel)?,
                    Some(sha256),
                    AssetSource::ManualImport,
                )
                .await?;
                candidate.assigned_scene_id = Some(awaiting_scene.id);
                candidate.status = ImportStatus::Assigned;
                info!(
                    "Auto-import {} -> scene {} ({:?})",
                    source_path.display(),
                    awaiting_scene.idx,
                    kind
                );
            }
        }

        self.imports.create(&candidate).await?;
        Ok(Some(candidate))
    }

    pub async fn assign_candidate(
        &self,
        candidate_id: ImportCandidateId,
        scene_id: SceneId,
        kind: AssetKind,
    ) -> Result<(ImportCandidate, Asset), DomainError> {
        let mut candidate = self.imports.get(candidate_id).await?;
        let full_path = self.storage.resolve_safe(&candidate.source_path)?;

        let asset = self
            .attach_file_to_scene(
                scene_id,
                kind,
                &full_path,
                Some(candidate.sha256.clone()),
                AssetSource::ManualImport,
            )
            .await?;

        candidate.assigned_scene_id = Some(scene_id);
        candidate.status = ImportStatus::Assigned;
        self.imports.update(&candidate).await?;
        Ok((candidate, asset))
    }

    pub async fn reject_candidate(
        &self,
        candidate_id: ImportCandidateId,
    ) -> Result<ImportCandidate, DomainError> {
        let mut candidate = self.imports.get(candidate_id).await?;
        candidate.status = ImportStatus::Rejected;
        self.imports.update(&candidate).await?;
        Ok(candidate)
    }

    pub async fn attach_file_to_scene(
        &self,
        scene_id: SceneId,
        kind: AssetKind,
        source_file: &PathBuf,
        sha256: Option<String>,
        source: AssetSource,
    ) -> Result<Asset, DomainError> {
        let mut scene = self.scenes.get(scene_id).await?;
        let version = self.assets.next_version(scene.id, kind).await?;

        let ext = source_file
            .extension()
            .and_then(|e| e.to_str())
            .unwrap_or(match kind {
                AssetKind::Keyframe => "png",
                AssetKind::Clip => "mp4",
                _ => "bin",
            });
        let folder = match kind {
            AssetKind::Keyframe => "keyframes",
            AssetKind::Clip => "clips",
            _ => "assets",
        };
        let dest_rel = format!(
            "projects/{}/{folder}/scene_{:02}_v{version}.{ext}",
            scene.project_id, scene.idx
        );
        let (stored_rel, computed_sha) = self.storage.copy_from(source_file, &dest_rel).await?;
        let full_dest = self.storage.resolve_safe(&stored_rel)?;

        let meta = self.media.probe(&full_dest).await.ok();

        let asset = Asset {
            id: AssetId::new(),
            project_id: scene.project_id,
            scene_id: Some(scene.id),
            kind,
            version,
            path: stored_rel,
            sha256: sha256.or(Some(computed_sha)),
            width: meta.as_ref().and_then(|m| m.width),
            height: meta.as_ref().and_then(|m| m.height),
            duration_sec: meta.as_ref().and_then(|m| m.duration_sec),
            source,
            created_at: Utc::now(),
        };

        self.assets.create(&asset).await?;
        scene.attach_asset(kind, asset.id)?;
        self.scenes.save(&scene).await?;
        Ok(asset)
    }
}
