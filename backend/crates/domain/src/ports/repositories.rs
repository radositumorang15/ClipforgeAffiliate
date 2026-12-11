use crate::entities::*;
use crate::value::*;
use crate::DomainError;
use async_trait::async_trait;
use std::collections::HashMap;

#[async_trait]
pub trait CharacterRepository: Send + Sync {
    async fn list(&self) -> Result<Vec<Character>, DomainError>;
    async fn get(&self, id: CharacterId) -> Result<Character, DomainError>;
    async fn create(&self, character: &Character) -> Result<(), DomainError>;
    async fn update(&self, character: &Character) -> Result<(), DomainError>;
    async fn delete(&self, id: CharacterId) -> Result<(), DomainError>;
    async fn add_ref(&self, character_ref: &CharacterRef) -> Result<(), DomainError>;
    async fn delete_ref(&self, id: CharacterRefId) -> Result<(), DomainError>;
}

#[async_trait]
pub trait OutfitRepository: Send + Sync {
    async fn list_by_character(&self, character_id: CharacterId) -> Result<Vec<Outfit>, DomainError>;
    async fn get(&self, id: OutfitId) -> Result<Outfit, DomainError>;
    async fn create(&self, outfit: &Outfit) -> Result<(), DomainError>;
    async fn update(&self, outfit: &Outfit) -> Result<(), DomainError>;
    async fn delete(&self, id: OutfitId) -> Result<(), DomainError>;
    async fn add_ref(&self, outfit_ref: &OutfitRef) -> Result<(), DomainError>;
}

#[async_trait]
pub trait ProductRepository: Send + Sync {
    async fn list(&self) -> Result<Vec<Product>, DomainError>;
    async fn get(&self, id: ProductId) -> Result<Product, DomainError>;
    async fn create(&self, product: &Product) -> Result<(), DomainError>;
    async fn update(&self, product: &Product) -> Result<(), DomainError>;
    async fn delete(&self, id: ProductId) -> Result<(), DomainError>;
    async fn add_photo(&self, photo: &ProductPhoto) -> Result<(), DomainError>;
}

#[async_trait]
pub trait ProjectRepository: Send + Sync {
    async fn list(&self) -> Result<Vec<Project>, DomainError>;
    async fn get(&self, id: ProjectId) -> Result<Project, DomainError>;
    async fn create(&self, project: &Project) -> Result<(), DomainError>;
    async fn update(&self, project: &Project) -> Result<(), DomainError>;
    async fn delete(&self, id: ProjectId) -> Result<(), DomainError>;
}

#[async_trait]
pub trait SceneRepository: Send + Sync {
    async fn list_by_project(&self, project_id: ProjectId) -> Result<Vec<Scene>, DomainError>;
    async fn get(&self, id: SceneId) -> Result<Scene, DomainError>;
    async fn save(&self, scene: &Scene) -> Result<(), DomainError>;
    async fn replace_all(&self, project_id: ProjectId, scenes: &[Scene]) -> Result<(), DomainError>;
    async fn find_awaiting(&self) -> Result<Option<(Scene, AssetKind)>, DomainError>;
    async fn clear_awaiting_in_project(&self, project_id: ProjectId, kind: AssetKind) -> Result<(), DomainError>;
}

#[async_trait]
pub trait AssetRepository: Send + Sync {
    async fn list_by_project(&self, project_id: ProjectId) -> Result<Vec<Asset>, DomainError>;
    async fn list_by_scene(&self, scene_id: SceneId, kind: Option<AssetKind>) -> Result<Vec<Asset>, DomainError>;
    async fn get(&self, id: AssetId) -> Result<Asset, DomainError>;
    async fn create(&self, asset: &Asset) -> Result<(), DomainError>;
    async fn next_version(&self, scene_id: SceneId, kind: AssetKind) -> Result<i32, DomainError>;
    async fn save_prompt_bundle(&self, bundle: &PromptBundle) -> Result<(), DomainError>;
    async fn latest_prompt_bundle(&self, scene_id: SceneId, kind: PromptKind) -> Result<Option<PromptBundle>, DomainError>;
}

#[async_trait]
pub trait ImportRepository: Send + Sync {
    async fn list(&self, status: Option<ImportStatus>, after: Option<&str>) -> Result<Vec<ImportCandidate>, DomainError>;
    async fn get(&self, id: ImportCandidateId) -> Result<ImportCandidate, DomainError>;
    async fn find_by_sha256(&self, sha256: &str) -> Result<Option<ImportCandidate>, DomainError>;
    async fn create(&self, candidate: &ImportCandidate) -> Result<(), DomainError>;
    async fn update(&self, candidate: &ImportCandidate) -> Result<(), DomainError>;
}

#[async_trait]
pub trait JobRepository: Send + Sync {
    async fn list(&self, limit: i64) -> Result<Vec<Job>, DomainError>;
    async fn get(&self, id: JobId) -> Result<Job, DomainError>;
    async fn create(&self, job: &Job) -> Result<(), DomainError>;
    async fn claim_next(&self) -> Result<Option<Job>, DomainError>;
    async fn update_progress(&self, id: JobId, progress: f64) -> Result<(), DomainError>;
    async fn complete(&self, id: JobId, payload: Option<String>) -> Result<(), DomainError>;
    async fn fail(&self, id: JobId, error: String) -> Result<(), DomainError>;
    async fn cancel(&self, id: JobId) -> Result<(), DomainError>;
    async fn requeue_running(&self) -> Result<u64, DomainError>;
}

#[async_trait]
pub trait SettingsRepository: Send + Sync {
    async fn get_all(&self) -> Result<HashMap<String, String>, DomainError>;
    async fn get(&self, key: &str) -> Result<Option<String>, DomainError>;
    async fn set(&self, key: &str, value: &str) -> Result<(), DomainError>;
}
