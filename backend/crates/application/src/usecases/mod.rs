use crate::{AppError, PromptBuilder, ScriptValidator};
use domain::entities::{PromptBundle, Scene};
use domain::ports::{
    AssetRepository, CharacterRepository, OutfitRepository, ProductRepository, ProjectRepository,
    SceneRepository,
};
use domain::value::{AssetKind, OutfitId, ProjectId, ProjectStatus, PromptKind, SceneId, SceneStatus};
use domain::DomainError;
use std::sync::Arc;

pub struct ApproveScene {
    scenes: Arc<dyn SceneRepository>,
}

impl ApproveScene {
    pub fn new(scenes: Arc<dyn SceneRepository>) -> Self {
        Self { scenes }
    }

    pub async fn execute(&self, id: SceneId, kind: AssetKind) -> Result<Scene, AppError> {
        let mut scene = self.scenes.get(id).await?;
        scene.approve(kind)?;
        self.scenes.save(&scene).await?;
        Ok(scene)
    }
}

pub struct RegenerateScene {
    scenes: Arc<dyn SceneRepository>,
}

impl RegenerateScene {
    pub fn new(scenes: Arc<dyn SceneRepository>) -> Self {
        Self { scenes }
    }

    pub async fn execute(&self, id: SceneId, kind: AssetKind) -> Result<Scene, AppError> {
        let mut scene = self.scenes.get(id).await?;
        scene.regenerate(kind)?;
        self.scenes.save(&scene).await?;
        Ok(scene)
    }
}

pub struct AwaitScene {
    scenes: Arc<dyn SceneRepository>,
}

impl AwaitScene {
    pub fn new(scenes: Arc<dyn SceneRepository>) -> Self {
        Self { scenes }
    }

    /// Marks one scene as awaiting. Enforces single awaiting scene per project (PRD 7.3 & DESIGN 8.1).
    pub async fn execute(
        &self,
        id: SceneId,
        kind: AssetKind,
        cancel: bool,
    ) -> Result<Scene, AppError> {
        let mut scene = self.scenes.get(id).await?;
        if cancel {
            scene.cancel_awaiting(kind);
            self.scenes.save(&scene).await?;
            return Ok(scene);
        }

        // Clear any other awaiting scene in this project first
        self.scenes
            .clear_awaiting_in_project(scene.project_id, kind)
            .await?;

        scene.mark_awaiting(kind)?;
        self.scenes.save(&scene).await?;
        Ok(scene)
    }
}

pub struct GeneratePromptBundle {
    projects: Arc<dyn ProjectRepository>,
    characters: Arc<dyn CharacterRepository>,
    products: Arc<dyn ProductRepository>,
    outfits: Arc<dyn OutfitRepository>,
    scenes: Arc<dyn SceneRepository>,
    assets: Arc<dyn AssetRepository>,
    builder: PromptBuilder,
}

impl GeneratePromptBundle {
    pub fn new(
        projects: Arc<dyn ProjectRepository>,
        characters: Arc<dyn CharacterRepository>,
        products: Arc<dyn ProductRepository>,
        outfits: Arc<dyn OutfitRepository>,
        scenes: Arc<dyn SceneRepository>,
        assets: Arc<dyn AssetRepository>,
    ) -> Self {
        Self {
            projects,
            characters,
            products,
            outfits,
            scenes,
            assets,
            builder: PromptBuilder::new(),
        }
    }

    pub async fn execute(
        &self,
        scene_id: SceneId,
        kind: PromptKind,
    ) -> Result<PromptBundle, AppError> {
        let scene = self.scenes.get(scene_id).await?;
        let project = self.projects.get(scene.project_id).await?;

        let bundle = match kind {
            PromptKind::Keyframe => {
                let character = self.characters.get(project.character_id).await?;
                let product = self.products.get(project.product_id).await?;
                let effective_outfit_id = scene.outfit_id.or(project.outfit_id);
                let outfit = match effective_outfit_id {
                    Some(oid) => Some(self.outfits.get(oid).await?),
                    None => None,
                };

                // Look for approved scene 1 keyframe
                let all_scenes = self.scenes.list_by_project(project.id).await?;
                let mut scene1_kf_path: Option<String> = None;
                if let Some(s1) = all_scenes.iter().find(|s| s.idx == 1) {
                    if s1.keyframe_status == SceneStatus::Approved {
                        if let Some(aid) = s1.active_keyframe_id {
                            if let Ok(a) = self.assets.get(aid).await {
                                scene1_kf_path = Some(a.path);
                            }
                        }
                    }
                }

                self.builder.build_keyframe_bundle(
                    &project,
                    &character,
                    &product,
                    outfit.as_ref(),
                    &scene,
                    scene1_kf_path.as_deref(),
                )
            }
            PromptKind::Motion => {
                let mut approved_kf_path: Option<String> = None;
                if let Some(aid) = scene.active_keyframe_id {
                    if let Ok(a) = self.assets.get(aid).await {
                        approved_kf_path = Some(a.path);
                    }
                }
                self.builder
                    .build_motion_bundle(&scene, approved_kf_path.as_deref())
            }
        };

        self.assets.save_prompt_bundle(&bundle).await?;
        Ok(bundle)
    }
}

pub struct ImportManualScript {
    projects: Arc<dyn ProjectRepository>,
    scenes: Arc<dyn SceneRepository>,
}

impl ImportManualScript {
    pub fn new(
        projects: Arc<dyn ProjectRepository>,
        scenes: Arc<dyn SceneRepository>,
    ) -> Self {
        Self { projects, scenes }
    }

    pub async fn execute(
        &self,
        project_id: ProjectId,
        raw_json: &str,
    ) -> Result<Vec<Scene>, AppError> {
        let mut project = self.projects.get(project_id).await?;
        let scenes = ScriptValidator::parse_and_validate(project_id, raw_json)?;
        self.scenes.replace_all(project_id, &scenes).await?;
        if matches!(project.status, ProjectStatus::Draft | ProjectStatus::Scripting) {
            project.status = ProjectStatus::Keyframes;
            project.updated_at = chrono::Utc::now();
            self.projects.update(&project).await?;
        }
        Ok(scenes)
    }
}

pub struct SetSceneOutfit {
    projects: Arc<dyn ProjectRepository>,
    scenes: Arc<dyn SceneRepository>,
    outfits: Arc<dyn OutfitRepository>,
}

impl SetSceneOutfit {
    pub fn new(
        projects: Arc<dyn ProjectRepository>,
        scenes: Arc<dyn SceneRepository>,
        outfits: Arc<dyn OutfitRepository>,
    ) -> Self {
        Self {
            projects,
            scenes,
            outfits,
        }
    }

    pub async fn execute(
        &self,
        scene_id: SceneId,
        outfit_id: Option<OutfitId>,
    ) -> Result<Scene, AppError> {
        let mut scene = self.scenes.get(scene_id).await?;
        let project = self.projects.get(scene.project_id).await?;

        if let Some(oid) = outfit_id {
            let outfit = self.outfits.get(oid).await?;
            if let Some(owner_char_id) = outfit.character_id {
                if owner_char_id != project.character_id {
                    return Err(DomainError::validation(
                        "Outfit yang dipilih bukan milik karakter proyek ini",
                    )
                    .into());
                }
            }
        }

        scene.outfit_id = outfit_id;
        self.scenes.save(&scene).await?;
        Ok(scene)
    }
}
