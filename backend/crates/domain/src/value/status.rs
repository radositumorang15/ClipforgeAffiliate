use crate::DomainError;
use serde::{Deserialize, Serialize};
use std::str::FromStr;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SceneStatus {
    Pending,
    Awaiting,
    Ready,
    Approved,
    Failed,
}

impl SceneStatus {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Pending => "pending",
            Self::Awaiting => "awaiting",
            Self::Ready => "ready",
            Self::Approved => "approved",
            Self::Failed => "failed",
        }
    }
}

impl FromStr for SceneStatus {
    type Err = DomainError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "pending" => Ok(Self::Pending),
            "awaiting" => Ok(Self::Awaiting),
            "ready" => Ok(Self::Ready),
            "approved" => Ok(Self::Approved),
            "failed" => Ok(Self::Failed),
            _ => Err(DomainError::validation(format!("Status scene tidak dikenal: {s}"))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ProjectStatus {
    Draft,
    Scripting,
    Keyframes,
    Clips,
    Audio,
    Rendering,
    Done,
}

impl ProjectStatus {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Draft => "draft",
            Self::Scripting => "scripting",
            Self::Keyframes => "keyframes",
            Self::Clips => "clips",
            Self::Audio => "audio",
            Self::Rendering => "rendering",
            Self::Done => "done",
        }
    }
}

impl FromStr for ProjectStatus {
    type Err = DomainError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "draft" => Ok(Self::Draft),
            "scripting" => Ok(Self::Scripting),
            "keyframes" => Ok(Self::Keyframes),
            "clips" => Ok(Self::Clips),
            "audio" => Ok(Self::Audio),
            "rendering" => Ok(Self::Rendering),
            "done" => Ok(Self::Done),
            _ => Err(DomainError::validation(format!("Status proyek tidak dikenal: {s}"))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ProjectTemplate {
    ProblemSolution,
    Showcase,
    Review,
}

impl ProjectTemplate {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::ProblemSolution => "problem_solution",
            Self::Showcase => "showcase",
            Self::Review => "review",
        }
    }

    pub fn display_name(self) -> &'static str {
        match self {
            Self::ProblemSolution => "Problem–Solution",
            Self::Showcase => "Unboxing/Showcase",
            Self::Review => "Review Singkat",
        }
    }

    pub fn structure(self) -> &'static str {
        match self {
            Self::ProblemSolution => "Hook masalah -> solusi -> fitur -> CTA",
            Self::Showcase => "Hook -> tunjukkan produk -> detail -> CTA",
            Self::Review => "Hook -> pengalaman -> kelebihan -> CTA",
        }
    }
}

impl FromStr for ProjectTemplate {
    type Err = DomainError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "problem_solution" => Ok(Self::ProblemSolution),
            "showcase" => Ok(Self::Showcase),
            "review" => Ok(Self::Review),
            _ => Err(DomainError::validation(format!("Template tidak dikenal: {s}"))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum OutfitType {
    Wardrobe,
    FromProduct,
}

impl OutfitType {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Wardrobe => "wardrobe",
            Self::FromProduct => "from_product",
        }
    }
}

impl FromStr for OutfitType {
    type Err = DomainError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "wardrobe" => Ok(Self::Wardrobe),
            "from_product" => Ok(Self::FromProduct),
            _ => Err(DomainError::validation(format!("Jenis outfit tidak dikenal: {s}"))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AssetKind {
    Keyframe,
    Clip,
    Voiceover,
    Music,
    Subtitle,
    Render,
}

impl AssetKind {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Keyframe => "keyframe",
            Self::Clip => "clip",
            Self::Voiceover => "voiceover",
            Self::Music => "music",
            Self::Subtitle => "subtitle",
            Self::Render => "render",
        }
    }
}

impl FromStr for AssetKind {
    type Err = DomainError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "keyframe" => Ok(Self::Keyframe),
            "clip" => Ok(Self::Clip),
            "voiceover" => Ok(Self::Voiceover),
            "music" => Ok(Self::Music),
            "subtitle" => Ok(Self::Subtitle),
            "render" => Ok(Self::Render),
            _ => Err(DomainError::validation(format!("Jenis aset tidak dikenal: {s}"))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AssetSource {
    ManualImport,
    Api,
    Upload,
    GeneratedLocal,
}

impl AssetSource {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::ManualImport => "manual_import",
            Self::Api => "api",
            Self::Upload => "upload",
            Self::GeneratedLocal => "generated_local",
        }
    }
}

impl FromStr for AssetSource {
    type Err = DomainError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "manual_import" => Ok(Self::ManualImport),
            "api" => Ok(Self::Api),
            "upload" => Ok(Self::Upload),
            "generated_local" => Ok(Self::GeneratedLocal),
            _ => Err(DomainError::validation(format!("Sumber aset tidak dikenal: {s}"))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PromptKind {
    Keyframe,
    Motion,
}

impl PromptKind {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Keyframe => "keyframe",
            Self::Motion => "motion",
        }
    }
}

impl FromStr for PromptKind {
    type Err = DomainError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "keyframe" => Ok(Self::Keyframe),
            "motion" => Ok(Self::Motion),
            _ => Err(DomainError::validation(format!("Jenis prompt tidak dikenal: {s}"))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ImportStatus {
    New,
    Assigned,
    Rejected,
}

impl ImportStatus {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::New => "new",
            Self::Assigned => "assigned",
            Self::Rejected => "rejected",
        }
    }
}

impl FromStr for ImportStatus {
    type Err = DomainError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "new" => Ok(Self::New),
            "assigned" => Ok(Self::Assigned),
            "rejected" => Ok(Self::Rejected),
            _ => Err(DomainError::validation(format!("Status import tidak dikenal: {s}"))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum JobKind {
    Script,
    Tts,
    Subtitle,
    RenderPreview,
    RenderFinal,
}

impl JobKind {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Script => "script",
            Self::Tts => "tts",
            Self::Subtitle => "subtitle",
            Self::RenderPreview => "render_preview",
            Self::RenderFinal => "render_final",
        }
    }
}

impl FromStr for JobKind {
    type Err = DomainError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "script" => Ok(Self::Script),
            "tts" => Ok(Self::Tts),
            "subtitle" => Ok(Self::Subtitle),
            "render_preview" => Ok(Self::RenderPreview),
            "render_final" => Ok(Self::RenderFinal),
            _ => Err(DomainError::validation(format!("Jenis job tidak dikenal: {s}"))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum JobStatus {
    Queued,
    Running,
    Done,
    Failed,
    Cancelled,
}

impl JobStatus {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Queued => "queued",
            Self::Running => "running",
            Self::Done => "done",
            Self::Failed => "failed",
            Self::Cancelled => "cancelled",
        }
    }
}

impl FromStr for JobStatus {
    type Err = DomainError;
    fn from_str(s: &str) -> Result<Self, Self::Err> {
        match s {
            "queued" => Ok(Self::Queued),
            "running" => Ok(Self::Running),
            "done" => Ok(Self::Done),
            "failed" => Ok(Self::Failed),
            "cancelled" => Ok(Self::Cancelled),
            _ => Err(DomainError::validation(format!("Status job tidak dikenal: {s}"))),
        }
    }
}
