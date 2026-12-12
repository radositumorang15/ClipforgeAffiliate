use crate::error::ApiError;
use crate::middleware::security_and_auth_middleware;
use crate::state::AppState;
use axum::body::Body;
use axum::extract::{DefaultBodyLimit, Multipart, Path, Query, State};
use axum::http::header::{ACCEPT_RANGES, CONTENT_LENGTH, CONTENT_RANGE, CONTENT_TYPE, RANGE};
use axum::http::{HeaderMap, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post, put};
use axum::{middleware, Json, Router};
use chrono::Utc;
use domain::entities::*;
use domain::ports::MediaProcessor;
use domain::value::*;
use domain::DomainError;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::path::PathBuf;
use std::str::FromStr;
use tokio::io::{AsyncReadExt, AsyncSeekExt};
use tower_http::trace::TraceLayer;
use uuid::Uuid;

pub fn build_router(state: AppState) -> Router {
    let api_routes = Router::new()
        .route("/health", get(health))
        // Characters & Outfits
        .route("/characters", get(list_characters).post(create_character))
        .route(
            "/characters/{id}",
            get(get_character).put(update_character).delete(delete_character),
        )
        .route("/characters/{id}/refs", post(upload_character_ref))
        .route(
            "/characters/{id}/outfits",
            get(list_outfits).post(create_outfit),
        )
        .route("/outfits/{id}", put(update_outfit).delete(delete_outfit))
        .route("/outfits/{id}/refs", post(upload_outfit_ref))
        // Products
        .route("/products", get(list_products).post(create_product))
        .route(
            "/products/{id}",
            get(get_product).put(update_product).delete(delete_product),
        )
        .route("/products/{id}/photos", post(upload_product_photo))
        // Projects & Scenes
        .route("/projects", get(list_projects).post(create_project))
        .route(
            "/projects/{id}",
            get(get_project).put(update_project).delete(delete_project),
        )
        .route("/projects/{id}/outfit", put(set_project_outfit))
        .route("/projects/{id}/script", post(generate_script))
        .route("/projects/{id}/script/import", post(import_script))
        .route("/projects/{id}/scenes", get(list_scenes).put(save_scenes))
        .route("/projects/{id}/assets", get(list_project_assets))
        .route("/projects/{id}/voiceover", post(project_voiceover))
        .route("/projects/{id}/voiceover/upload", post(upload_project_voiceover))
        .route("/projects/{id}/music", post(upload_project_music))
        .route("/projects/{id}/render", post(render_project))
        .route("/projects/{id}/duplicate", post(duplicate_project))
        .route("/projects/{id}/export-zip", get(export_project_zip))
        // Scene actions
        .route("/scenes/{id}/outfit", put(set_scene_outfit))
        .route("/scenes/{id}/fallback", put(set_scene_fallback))
        .route("/scenes/{id}/prompts", post(create_scene_prompt))
        .route("/scenes/{id}/await", post(await_scene))
        .route(
            "/scenes/{id}/assets",
            get(list_scene_assets).post(upload_scene_asset),
        )
        .route("/scenes/{id}/approve", post(approve_scene))
        .route("/scenes/{id}/regenerate", post(regenerate_scene))
        // Imports
        .route("/imports", get(list_imports))
        .route("/imports/{id}/assign", post(assign_import))
        .route("/imports/{id}/reject", post(reject_import))
        // Jobs
        .route("/jobs", get(list_jobs))
        .route("/jobs/{id}", get(get_job))
        .route("/jobs/{id}/cancel", post(cancel_job))
        // Settings, Backup & Files
        .route("/settings", get(get_settings).put(put_settings))
        .route("/settings/test-gemini", post(test_gemini_connection))
        .route("/backup/export", post(export_full_backup))
        .route("/backup/import", post(import_full_backup))
        .route("/files/{*path}", get(serve_file));

    Router::new()
        .nest("/api/v1", api_routes)
        .layer(middleware::from_fn_with_state(
            state.clone(),
            security_and_auth_middleware,
        ))
        .layer(DefaultBodyLimit::max(512 * 1024 * 1024)) // 512MB max for video uploads
        .layer(TraceLayer::new_for_http())
        .with_state(state)
}

// ---------- Health ----------

async fn health(State(s): State<AppState>) -> Json<Value> {
    let ffmpeg = s.media.check_available().await;
    let watch_dir = s.watcher.current_dir().await;
    Json(json!({
        "status": "ok",
        "api_version": "1",
        "backend_version": env!("CARGO_PKG_VERSION"),
        "ffmpeg_available": ffmpeg.is_ok(),
        "ffmpeg_version": ffmpeg.ok(),
        "watcher_active": watch_dir.is_some(),
        "watch_folder": watch_dir.map(|d| d.to_string_lossy().to_string()),
    }))
}

// ---------- Characters ----------

#[derive(Deserialize)]
struct CharacterInput {
    name: String,
    identity_prompt: String,
    negative_notes: Option<String>,
}

async fn list_characters(State(s): State<AppState>) -> Result<Json<Vec<Character>>, ApiError> {
    Ok(Json(s.characters.list().await?))
}

async fn create_character(
    State(s): State<AppState>,
    Json(body): Json<CharacterInput>,
) -> Result<(StatusCode, Json<Character>), ApiError> {
    if body.name.trim().is_empty() || body.identity_prompt.trim().is_empty() {
        return Err(ApiError::bad_request("Nama dan identity_prompt wajib diisi"));
    }
    let c = Character {
        id: CharacterId::new(),
        name: body.name.trim().to_string(),
        identity_prompt: body.identity_prompt.trim().to_string(),
        negative_notes: body.negative_notes,
        refs: vec![],
        created_at: Utc::now(),
    };
    s.characters.create(&c).await?;
    Ok((StatusCode::CREATED, Json(c)))
}

async fn get_character(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<Json<Character>, ApiError> {
    Ok(Json(s.characters.get(CharacterId(id)).await?))
}

async fn update_character(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<CharacterInput>,
) -> Result<Json<Character>, ApiError> {
    let mut c = s.characters.get(CharacterId(id)).await?;
    c.name = body.name.trim().to_string();
    c.identity_prompt = body.identity_prompt.trim().to_string();
    c.negative_notes = body.negative_notes;
    s.characters.update(&c).await?;
    Ok(Json(c))
}

async fn delete_character(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<StatusCode, ApiError> {
    s.characters.delete(CharacterId(id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn upload_character_ref(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    mut multipart: Multipart,
) -> Result<(StatusCode, Json<CharacterRef>), ApiError> {
    let char_id = CharacterId(id);
    let existing = s.characters.get(char_id).await?;
    let (filename, bytes, label) = read_multipart_file(&mut multipart, 25 * 1024 * 1024).await?;
    let ext = ext_or(&filename, "png");
    let ref_id = CharacterRefId::new();
    let rel = format!("characters/{char_id}/refs/{ref_id}.{ext}");
    let stored = s.storage.write_bytes(&rel, &bytes).await?;

    let cref = CharacterRef {
        id: ref_id,
        character_id: char_id,
        path: stored,
        label,
        sort_order: existing.refs.len() as i32,
    };
    s.characters.add_ref(&cref).await?;
    Ok((StatusCode::CREATED, Json(cref)))
}

// ---------- Outfits ----------

#[derive(Deserialize)]
struct OutfitInput {
    name: String,
    description: Option<String>,
    #[serde(default)]
    outfit_type: Option<String>,
}

async fn list_outfits(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<Json<Vec<Outfit>>, ApiError> {
    Ok(Json(s.outfits.list_by_character(CharacterId(id)).await?))
}

async fn create_outfit(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<OutfitInput>,
) -> Result<(StatusCode, Json<Outfit>), ApiError> {
    let char_id = CharacterId(id);
    let _ = s.characters.get(char_id).await?;
    let outfit_type = match body.outfit_type.as_deref() {
        Some(t) => OutfitType::from_str(t)?,
        None => OutfitType::Wardrobe,
    };
    let outfit = Outfit {
        id: OutfitId::new(),
        character_id: Some(char_id),
        name: body.name.trim().to_string(),
        outfit_type,
        description: body.description,
        refs: vec![],
        created_at: Utc::now(),
    };
    s.outfits.create(&outfit).await?;
    Ok((StatusCode::CREATED, Json(outfit)))
}

async fn update_outfit(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<OutfitInput>,
) -> Result<Json<Outfit>, ApiError> {
    let mut o = s.outfits.get(OutfitId(id)).await?;
    o.name = body.name.trim().to_string();
    o.description = body.description;
    s.outfits.update(&o).await?;
    Ok(Json(o))
}

async fn delete_outfit(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<StatusCode, ApiError> {
    s.outfits.delete(OutfitId(id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn upload_outfit_ref(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    mut multipart: Multipart,
) -> Result<(StatusCode, Json<OutfitRef>), ApiError> {
    let outfit_id = OutfitId(id);
    let outfit = s.outfits.get(outfit_id).await?;
    let (filename, bytes, _) = read_multipart_file(&mut multipart, 25 * 1024 * 1024).await?;
    let ext = ext_or(&filename, "png");
    let ref_id = OutfitRefId::new();
    let char_seg = outfit
        .character_id
        .map(|c| c.to_string())
        .unwrap_or_else(|| "shared".into());
    let rel = format!("characters/{char_seg}/outfits/{outfit_id}/{ref_id}.{ext}");
    let stored = s.storage.write_bytes(&rel, &bytes).await?;

    let oref = OutfitRef {
        id: ref_id,
        outfit_id,
        path: stored,
        sort_order: outfit.refs.len() as i32,
    };
    s.outfits.add_ref(&oref).await?;
    Ok((StatusCode::CREATED, Json(oref)))
}

// ---------- Products ----------

#[derive(Deserialize)]
struct ProductInput {
    name: String,
    category: Option<String>,
    #[serde(default)]
    is_wearable: bool,
    #[serde(default)]
    benefits: Vec<String>,
    price: Option<String>,
    cta: Option<String>,
    platform: Option<String>,
}

async fn list_products(State(s): State<AppState>) -> Result<Json<Vec<Product>>, ApiError> {
    Ok(Json(s.products.list().await?))
}

async fn create_product(
    State(s): State<AppState>,
    Json(body): Json<ProductInput>,
) -> Result<(StatusCode, Json<Product>), ApiError> {
    if body.name.trim().is_empty() {
        return Err(ApiError::bad_request("Nama produk wajib diisi"));
    }
    let p = Product {
        id: ProductId::new(),
        name: body.name.trim().to_string(),
        category: body.category,
        is_wearable: body.is_wearable,
        benefits: body.benefits,
        price: body.price,
        cta: body.cta,
        platform: body.platform,
        photos: vec![],
        created_at: Utc::now(),
    };
    s.products.create(&p).await?;
    Ok((StatusCode::CREATED, Json(p)))
}

async fn get_product(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<Json<Product>, ApiError> {
    Ok(Json(s.products.get(ProductId(id)).await?))
}

async fn update_product(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<ProductInput>,
) -> Result<Json<Product>, ApiError> {
    let mut p = s.products.get(ProductId(id)).await?;
    p.name = body.name.trim().to_string();
    p.category = body.category;
    p.is_wearable = body.is_wearable;
    p.benefits = body.benefits;
    p.price = body.price;
    p.cta = body.cta;
    p.platform = body.platform;
    s.products.update(&p).await?;
    Ok(Json(p))
}

async fn delete_product(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<StatusCode, ApiError> {
    s.products.delete(ProductId(id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn upload_product_photo(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    mut multipart: Multipart,
) -> Result<(StatusCode, Json<ProductPhoto>), ApiError> {
    let product_id = ProductId(id);
    let existing = s.products.get(product_id).await?;
    let (filename, bytes, _) = read_multipart_file(&mut multipart, 25 * 1024 * 1024).await?;
    let ext = ext_or(&filename, "jpg");
    let photo_id = ProductPhotoId::new();
    let rel = format!("products/{product_id}/photos/{photo_id}.{ext}");
    let stored = s.storage.write_bytes(&rel, &bytes).await?;

    let photo = ProductPhoto {
        id: photo_id,
        product_id,
        path: stored,
        sort_order: existing.photos.len() as i32,
    };
    s.products.add_photo(&photo).await?;
    Ok((StatusCode::CREATED, Json(photo)))
}

// ---------- Projects ----------

#[derive(Deserialize)]
struct CreateProjectInput {
    title: String,
    character_id: Uuid,
    product_id: Uuid,
    outfit_id: Option<Uuid>,
    template: ProjectTemplate,
    target_duration_sec: i32,
    #[serde(default = "default_lang")]
    language: String,
    setting: Option<String>,
    #[serde(default = "default_true")]
    ai_label: bool,
}

fn default_lang() -> String {
    "id".into()
}
fn default_true() -> bool {
    true
}

#[derive(Deserialize)]
struct UpdateProjectInput {
    title: Option<String>,
    outfit_id: Option<Uuid>,
    template: Option<ProjectTemplate>,
    target_duration_sec: Option<i32>,
    language: Option<String>,
    setting: Option<String>,
    status: Option<ProjectStatus>,
    style_preset: Option<String>,
    ai_label: Option<bool>,
    is_favorite: Option<bool>,
}

async fn list_projects(State(s): State<AppState>) -> Result<Json<Vec<Value>>, ApiError> {
    let projects = s.projects.list().await?;
    let mut out = Vec::with_capacity(projects.len());
    for p in projects {
        let mut val = serde_json::to_value(&p).unwrap_or_else(|_| json!({}));
        let mut thumb: Option<String> = None;
        if let Ok(scenes) = s.scenes.list_by_project(p.id).await {
            if let Some(first_kf_id) = scenes.iter().find_map(|sc| sc.active_keyframe_id) {
                if let Ok(asset) = s.assets.get(first_kf_id).await {
                    thumb = Some(asset.path);
                }
            }
        }
        if let Some(obj) = val.as_object_mut() {
            obj.insert("thumbnail_path".into(), json!(thumb));
        }
        out.push(val);
    }
    Ok(Json(out))
}

async fn create_project(
    State(s): State<AppState>,
    Json(body): Json<CreateProjectInput>,
) -> Result<(StatusCode, Json<Project>), ApiError> {
    if body.title.trim().is_empty() {
        return Err(ApiError::bad_request("Judul proyek wajib diisi"));
    }
    let _ = s.characters.get(CharacterId(body.character_id)).await?;
    let product = s.products.get(ProductId(body.product_id)).await?;

    // If product is wearable, outfit comes from product automatically (PRD 6.1b)
    let outfit_id = if product.is_wearable {
        None
    } else {
        body.outfit_id.map(OutfitId)
    };

    let now = Utc::now();
    let project = Project {
        id: ProjectId::new(),
        title: body.title.trim().to_string(),
        character_id: CharacterId(body.character_id),
        product_id: ProductId(body.product_id),
        outfit_id,
        template: body.template,
        target_duration_sec: body.target_duration_sec.clamp(10, 120),
        language: body.language,
        setting: body.setting,
        status: ProjectStatus::Scripting,
        style_preset: None,
        ai_label: body.ai_label,
        is_favorite: false,
        created_at: now,
        updated_at: now,
    };
    s.projects.create(&project).await?;
    Ok((StatusCode::CREATED, Json(project)))
}

async fn get_project(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<Json<Project>, ApiError> {
    Ok(Json(s.projects.get(ProjectId(id)).await?))
}

async fn update_project(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<UpdateProjectInput>,
) -> Result<Json<Project>, ApiError> {
    let mut p = s.projects.get(ProjectId(id)).await?;
    if let Some(t) = body.title {
        p.title = t;
    }
    if let Some(o) = body.outfit_id {
        p.outfit_id = Some(OutfitId(o));
    }
    if let Some(tpl) = body.template {
        p.template = tpl;
    }
    if let Some(d) = body.target_duration_sec {
        p.target_duration_sec = d;
    }
    if let Some(l) = body.language {
        p.language = l;
    }
    if let Some(st) = body.setting {
        p.setting = Some(st);
    }
    if let Some(status) = body.status {
        p.status = status;
    }
    if let Some(sp) = body.style_preset {
        p.style_preset = Some(sp);
    }
    if let Some(ai) = body.ai_label {
        p.ai_label = ai;
    }
    if let Some(fav) = body.is_favorite {
        p.is_favorite = fav;
    }
    p.updated_at = Utc::now();
    s.projects.update(&p).await?;
    Ok(Json(p))
}

async fn delete_project(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<StatusCode, ApiError> {
    s.projects.delete(ProjectId(id)).await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
struct SetOutfitBody {
    outfit_id: Option<Uuid>,
}

async fn set_project_outfit(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<SetOutfitBody>,
) -> Result<Json<Project>, ApiError> {
    let mut p = s.projects.get(ProjectId(id)).await?;
    p.outfit_id = body.outfit_id.map(OutfitId);
    p.updated_at = Utc::now();
    s.projects.update(&p).await?;
    Ok(Json(p))
}

// ---------- Script & Scenes ----------

#[derive(Deserialize)]
struct ScriptRequestBody {
    #[serde(default = "default_manual")]
    mode: String, // "manual" | "api"
}
fn default_manual() -> String {
    "manual".into()
}

async fn generate_script(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<ScriptRequestBody>,
) -> Result<Json<Value>, ApiError> {
    let project_id = ProjectId(id);
    let project = s.projects.get(project_id).await?;
    let product = s.products.get(project.product_id).await?;

    if body.mode == "api" {
        let job = s
            .job_service
            .enqueue(Some(project_id), JobKind::Script, None)
            .await?;
        Ok(Json(json!({ "mode": "api", "job": job })))
    } else {
        let prompt = s.prompt_builder.build_script_prompt(&project, &product);
        Ok(Json(json!({ "mode": "manual", "prompt": prompt })))
    }
}

#[derive(Deserialize)]
struct ImportScriptBody {
    raw_json: String,
}

async fn import_script(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<ImportScriptBody>,
) -> Result<Json<Vec<Scene>>, ApiError> {
    let scenes = s
        .import_manual_script
        .execute(ProjectId(id), &body.raw_json)
        .await?;
    Ok(Json(scenes))
}

async fn list_scenes(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<Json<Vec<Scene>>, ApiError> {
    Ok(Json(s.scenes.list_by_project(ProjectId(id)).await?))
}

#[derive(Deserialize)]
struct SaveScenesBody {
    scenes: Vec<Scene>,
}

async fn save_scenes(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<SaveScenesBody>,
) -> Result<Json<Vec<Scene>>, ApiError> {
    let project_id = ProjectId(id);
    let _ = s.projects.get(project_id).await?;
    for sc in &body.scenes {
        sc.validate()?;
    }
    s.scenes.replace_all(project_id, &body.scenes).await?;
    Ok(Json(s.scenes.list_by_project(project_id).await?))
}

async fn list_project_assets(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<Json<Vec<Asset>>, ApiError> {
    Ok(Json(s.assets.list_by_project(ProjectId(id)).await?))
}

// ---------- Scene Actions ----------

async fn set_scene_outfit(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<SetOutfitBody>,
) -> Result<Json<Scene>, ApiError> {
    let scene = s
        .set_scene_outfit
        .execute(SceneId(id), body.outfit_id.map(OutfitId))
        .await?;
    Ok(Json(scene))
}

#[derive(Deserialize)]
struct FallbackBody {
    use_ken_burns_fallback: bool,
}

async fn set_scene_fallback(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<FallbackBody>,
) -> Result<Json<Scene>, ApiError> {
    let mut scene = s.scenes.get(SceneId(id)).await?;
    scene.use_ken_burns_fallback = body.use_ken_burns_fallback;
    s.scenes.save(&scene).await?;
    Ok(Json(scene))
}

#[derive(Deserialize)]
struct PromptRequestBody {
    kind: PromptKind,
}

async fn create_scene_prompt(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<PromptRequestBody>,
) -> Result<Json<PromptBundle>, ApiError> {
    let bundle = s
        .generate_prompt_bundle
        .execute(SceneId(id), body.kind)
        .await?;
    Ok(Json(bundle))
}

#[derive(Deserialize)]
struct AwaitRequestBody {
    kind: AssetKind,
    #[serde(default)]
    cancel: bool,
}

async fn await_scene(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<AwaitRequestBody>,
) -> Result<Json<Scene>, ApiError> {
    let scene = s
        .await_scene
        .execute(SceneId(id), body.kind, body.cancel)
        .await?;
    Ok(Json(scene))
}

#[derive(Deserialize)]
struct SceneAssetsQuery {
    kind: Option<AssetKind>,
}

async fn list_scene_assets(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Query(q): Query<SceneAssetsQuery>,
) -> Result<Json<Vec<Asset>>, ApiError> {
    Ok(Json(s.assets.list_by_scene(SceneId(id), q.kind).await?))
}

async fn upload_scene_asset(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Query(q): Query<SceneAssetsQuery>,
    mut multipart: Multipart,
) -> Result<(StatusCode, Json<Asset>), ApiError> {
    let kind = q.kind.unwrap_or(AssetKind::Keyframe);
    let max_bytes = match kind {
        AssetKind::Clip => 500 * 1024 * 1024,
        _ => 25 * 1024 * 1024,
    };
    let (filename, bytes, _) = read_multipart_file(&mut multipart, max_bytes).await?;
    let ext = ext_or(&filename, if kind == AssetKind::Clip { "mp4" } else { "png" });
    let tmp_rel = format!("tmp/upload_{}.{ext}", Uuid::now_v7());
    let stored_tmp = s.storage.write_bytes(&tmp_rel, &bytes).await?;
    let tmp_abs = s.storage.resolve_safe(&stored_tmp)?;

    let asset = s
        .import_service
        .attach_file_to_scene(SceneId(id), kind, &tmp_abs, None, AssetSource::Upload)
        .await?;
    let _ = s.storage.remove_file(&stored_tmp).await;
    Ok((StatusCode::CREATED, Json(asset)))
}

#[derive(Deserialize)]
struct SceneKindBody {
    kind: AssetKind,
}

async fn approve_scene(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<SceneKindBody>,
) -> Result<Json<Scene>, ApiError> {
    let scene = s.approve_scene.execute(SceneId(id), body.kind).await?;
    Ok(Json(scene))
}

async fn regenerate_scene(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<SceneKindBody>,
) -> Result<Json<Scene>, ApiError> {
    let scene = s.regenerate_scene.execute(SceneId(id), body.kind).await?;
    Ok(Json(scene))
}

// ---------- Imports ----------

#[derive(Deserialize)]
struct ImportsQuery {
    status: Option<ImportStatus>,
    after: Option<String>,
}

async fn list_imports(
    State(s): State<AppState>,
    Query(q): Query<ImportsQuery>,
) -> Result<Json<Vec<ImportCandidate>>, ApiError> {
    Ok(Json(s.imports.list(q.status, q.after.as_deref()).await?))
}

#[derive(Deserialize)]
struct AssignImportBody {
    scene_id: Uuid,
    kind: AssetKind,
}

async fn assign_import(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<AssignImportBody>,
) -> Result<Json<Value>, ApiError> {
    let (candidate, asset) = s
        .import_service
        .assign_candidate(ImportCandidateId(id), SceneId(body.scene_id), body.kind)
        .await?;
    Ok(Json(json!({ "candidate": candidate, "asset": asset })))
}

async fn reject_import(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<Json<ImportCandidate>, ApiError> {
    Ok(Json(
        s.import_service.reject_candidate(ImportCandidateId(id)).await?,
    ))
}

// ---------- Audio & Render ----------

async fn project_voiceover(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<(StatusCode, Json<Job>), ApiError> {
    let project_id = ProjectId(id);
    let _ = s.projects.get(project_id).await?;
    let job = s
        .job_service
        .enqueue(Some(project_id), JobKind::Tts, None)
        .await?;
    Ok((StatusCode::ACCEPTED, Json(job)))
}

async fn upload_project_voiceover(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    mut multipart: Multipart,
) -> Result<(StatusCode, Json<Asset>), ApiError> {
    let project_id = ProjectId(id);
    let _ = s.projects.get(project_id).await?;
    let (filename, bytes, _) = read_multipart_file(&mut multipart, 50 * 1024 * 1024).await?;
    let ext = ext_or(&filename, "mp3");
    let asset_id = AssetId::new();
    let rel = format!("projects/{project_id}/audio/voiceover_{asset_id}.{ext}");
    let stored = s.storage.write_bytes(&rel, &bytes).await?;

    let asset = Asset {
        id: asset_id,
        project_id,
        scene_id: None,
        kind: AssetKind::Voiceover,
        version: 1,
        path: stored,
        sha256: None,
        width: None,
        height: None,
        duration_sec: None,
        source: AssetSource::Upload,
        created_at: Utc::now(),
    };
    s.assets.create(&asset).await?;
    Ok((StatusCode::CREATED, Json(asset)))
}

async fn duplicate_project(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<(StatusCode, Json<Project>), ApiError> {
    let src = s.projects.get(ProjectId(id)).await?;
    let src_scenes = s.scenes.list_by_project(src.id).await?;
    let now = Utc::now();
    let new_id = ProjectId::new();
    let cloned = Project {
        id: new_id,
        title: format!("{} (Salinan)", src.title),
        character_id: src.character_id,
        product_id: src.product_id,
        outfit_id: src.outfit_id,
        template: src.template,
        target_duration_sec: src.target_duration_sec,
        language: src.language,
        setting: src.setting,
        status: if src_scenes.is_empty() {
            ProjectStatus::Scripting
        } else {
            ProjectStatus::Keyframes
        },
        style_preset: src.style_preset,
        ai_label: src.ai_label,
        is_favorite: false,
        created_at: now,
        updated_at: now,
    };
    s.projects.create(&cloned).await?;

    if !src_scenes.is_empty() {
        let new_scenes: Vec<Scene> = src_scenes
            .into_iter()
            .map(|sc| Scene {
                id: SceneId::new(),
                project_id: new_id,
                idx: sc.idx,
                narration: sc.narration,
                on_screen_text: sc.on_screen_text,
                visual_description: sc.visual_description,
                camera_motion: sc.camera_motion,
                outfit_id: sc.outfit_id,
                duration_sec: sc.duration_sec,
                keyframe_status: SceneStatus::Pending,
                clip_status: SceneStatus::Pending,
                active_keyframe_id: None,
                active_clip_id: None,
                use_ken_burns_fallback: sc.use_ken_burns_fallback,
            })
            .collect();
        s.scenes.replace_all(new_id, &new_scenes).await?;
    }

    Ok((StatusCode::CREATED, Json(cloned)))
}

async fn export_project_zip(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<Json<Value>, ApiError> {
    let project_id = ProjectId(id);
    let project = s.projects.get(project_id).await?;
    let scenes = s.scenes.list_by_project(project_id).await?;
    let meta = json!({ "project": project, "scenes": scenes });
    let meta_rel = format!("projects/{project_id}/project.json");
    s.storage
        .write_bytes(&meta_rel, serde_json::to_string_pretty(&meta).unwrap_or_default().as_bytes())
        .await?;

    let src_dir = s.storage.resolve_safe(&format!("projects/{project_id}"))?;
    let zip_rel = format!("tmp/backup_{project_id}.zip");
    let zip_abs = s.storage.resolve_safe(&zip_rel)?;
    let ps = format!(
        "Compress-Archive -Path '{}\\*' -DestinationPath '{}' -Force",
        src_dir.to_string_lossy().replace('\'', "''"),
        zip_abs.to_string_lossy().replace('\'', "''")
    );
    let status = tokio::process::Command::new("powershell")
        .args(["-NoProfile", "-Command", &ps])
        .kill_on_drop(true)
        .status()
        .await
        .map_err(|e| DomainError::Internal(format!("Gagal membuat zip: {e}")))?;

    if !status.success() {
        return Err(DomainError::Internal("Compress-Archive gagal".into()).into());
    }

    Ok(Json(json!({
        "relative_path": zip_rel,
        "absolute_path": zip_abs.to_string_lossy(),
    })))
}

async fn upload_project_music(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    mut multipart: Multipart,
) -> Result<(StatusCode, Json<Asset>), ApiError> {
    let project_id = ProjectId(id);
    let _ = s.projects.get(project_id).await?;
    let (filename, bytes, _) = read_multipart_file(&mut multipart, 50 * 1024 * 1024).await?;
    let ext = ext_or(&filename, "mp3");
    let asset_id = AssetId::new();
    let rel = format!("projects/{project_id}/audio/music_{asset_id}.{ext}");
    let stored = s.storage.write_bytes(&rel, &bytes).await?;

    let asset = Asset {
        id: asset_id,
        project_id,
        scene_id: None,
        kind: AssetKind::Music,
        version: 1,
        path: stored,
        sha256: None,
        width: None,
        height: None,
        duration_sec: None,
        source: AssetSource::Upload,
        created_at: Utc::now(),
    };
    s.assets.create(&asset).await?;
    Ok((StatusCode::CREATED, Json(asset)))
}

#[derive(Deserialize)]
struct RenderRequestBody {
    #[serde(default = "default_preview")]
    mode: String, // "preview" | "final"
    music_volume: Option<f32>,
    editing_preset: Option<String>, // "cepat" | "showcase" | "santai"
    keep_clip_audio: Option<bool>,
}
fn default_preview() -> String {
    "preview".into()
}

async fn render_project(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<RenderRequestBody>,
) -> Result<(StatusCode, Json<Job>), ApiError> {
    let project_id = ProjectId(id);
    let _ = s.projects.get(project_id).await?;
    let kind = if body.mode == "final" {
        JobKind::RenderFinal
    } else {
        JobKind::RenderPreview
    };
    let payload = json!({
        "music_volume": body.music_volume.unwrap_or(0.14).clamp(0.0, 1.0),
        "editing_preset": body.editing_preset.unwrap_or_else(|| "showcase".into()),
        "keep_clip_audio": body.keep_clip_audio.unwrap_or(false),
    })
    .to_string();
    let job = s
        .job_service
        .enqueue(Some(project_id), kind, Some(payload))
        .await?;
    Ok((StatusCode::ACCEPTED, Json(job)))
}

// ---------- Jobs ----------

async fn list_jobs(State(s): State<AppState>) -> Result<Json<Vec<Job>>, ApiError> {
    Ok(Json(s.jobs.list(50).await?))
}

async fn get_job(State(s): State<AppState>, Path(id): Path<Uuid>) -> Result<Json<Job>, ApiError> {
    Ok(Json(s.jobs.get(JobId(id)).await?))
}

async fn cancel_job(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
) -> Result<Json<Job>, ApiError> {
    Ok(Json(s.job_service.cancel(JobId(id)).await?))
}

// ---------- Settings ----------

#[derive(Serialize)]
struct SettingsResponse {
    settings: HashMap<String, String>,
    gemini_api_key_set: bool,
    gemini_api_key_masked: Option<String>,
}

fn mask_secret(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.len() <= 8 {
        return "••••••••".to_string();
    }
    let start = &trimmed[..4];
    let end = &trimmed[trimmed.len() - 4..];
    format!("{start}••••••••••••{end}")
}

async fn get_settings(State(s): State<AppState>) -> Result<Json<SettingsResponse>, ApiError> {
    let mut all = s.settings.get_all().await?;
    all.remove("gemini_api_key"); // Never return raw API key
    let raw_key = s
        .secrets
        .get_secret("gemini_api_key")
        .ok()
        .flatten()
        .filter(|k| !k.trim().is_empty());

    let has_key = raw_key.is_some();
    let masked = raw_key.as_deref().map(mask_secret);

    Ok(Json(SettingsResponse {
        settings: all,
        gemini_api_key_set: has_key,
        gemini_api_key_masked: masked,
    }))
}

async fn put_settings(
    State(s): State<AppState>,
    Json(mut body): Json<HashMap<String, String>>,
) -> Result<Json<SettingsResponse>, ApiError> {
    if let Some(api_key) = body.remove("gemini_api_key") {
        if api_key.trim().is_empty() {
            let _ = s.secrets.delete_secret("gemini_api_key");
        } else {
            s.secrets.set_secret("gemini_api_key", api_key.trim())?;
        }
    }

    for (k, v) in &body {
        s.settings.set(k, v).await?;
        if k == "watch_folder" && !v.trim().is_empty() {
            let _ = s.watcher.start(PathBuf::from(v)).await;
        }
        if k == "ffmpeg_path" && !v.trim().is_empty() {
            s.media.set_ffmpeg_path(v.clone()).await;
        }
    }

    get_settings(State(s)).await
}

async fn test_gemini_connection(State(s): State<AppState>) -> Json<Value> {
    Json(infrastructure::providers::test_gemini_connection(s.secrets.as_ref(), s.settings.as_ref()).await)
}

// ---------- Full Workspace Backup & Restore ZIP ----------

#[derive(Serialize, Deserialize)]
struct FullBackupManifest {
    version: u32,
    exported_at: String,
    characters: Vec<Character>,
    outfits: Vec<Outfit>,
    products: Vec<Product>,
    projects: Vec<Project>,
    scenes: Vec<Scene>,
    assets: Vec<Asset>,
    settings: HashMap<String, String>,
}

#[derive(Deserialize, Default)]
struct ExportBackupRequest {
    destination_path: Option<String>,
}

#[derive(Deserialize)]
struct ImportBackupRequest {
    zip_path: String,
}

async fn export_full_backup(
    State(s): State<AppState>,
    body: Option<Json<ExportBackupRequest>>,
) -> Result<Json<Value>, ApiError> {
    let characters = s.characters.list().await?;
    let mut outfits = Vec::new();
    for ch in &characters {
        if let Ok(list) = s.outfits.list_by_character(ch.id).await {
            outfits.extend(list);
        }
    }
    let products = s.products.list().await?;
    let projects = s.projects.list().await?;
    let mut scenes = Vec::new();
    let mut assets = Vec::new();
    for proj in &projects {
        if let Ok(sc) = s.scenes.list_by_project(proj.id).await {
            scenes.extend(sc);
        }
        if let Ok(as_list) = s.assets.list_by_project(proj.id).await {
            assets.extend(as_list);
        }
    }

    let mut settings = s.settings.get_all().await?;
    // Never export secrets or machine-specific local paths
    settings.remove("gemini_api_key");
    settings.remove("watch_folder");
    settings.remove("ffmpeg_path");

    let manifest = FullBackupManifest {
        version: 1,
        exported_at: Utc::now().to_rfc3339(),
        characters: characters.clone(),
        outfits: outfits.clone(),
        products: products.clone(),
        projects: projects.clone(),
        scenes: scenes.clone(),
        assets: assets.clone(),
        settings,
    };

    let stage_dir = s
        .storage
        .data_dir()
        .join("tmp")
        .join(format!("full_backup_{}", Uuid::now_v7()));
    tokio::fs::create_dir_all(&stage_dir)
        .await
        .map_err(|e| DomainError::Storage(e.to_string()))?;

    let manifest_path = stage_dir.join("backup.json");
    let manifest_bytes = serde_json::to_vec_pretty(&manifest)
        .map_err(|e| DomainError::Internal(format!("Gagal serialisasi backup: {e}")))?;
    tokio::fs::write(&manifest_path, &manifest_bytes)
        .await
        .map_err(|e| DomainError::Storage(e.to_string()))?;

    let stamp = Utc::now().format("%Y%m%d_%H%M%S");
    let default_name = format!("affiliateclip_backup_{stamp}.zip");
    let zip_abs = if let Some(custom) = body
        .and_then(|b| b.0.destination_path)
        .map(|p| p.trim().to_string())
        .filter(|p| !p.is_empty())
    {
        std::path::PathBuf::from(custom)
    } else if let Ok(home) = std::env::var("USERPROFILE") {
        let dl = std::path::PathBuf::from(home).join("Downloads");
        if dl.exists() {
            dl.join(&default_name)
        } else {
            s.storage.data_dir().join("tmp").join(&default_name)
        }
    } else {
        s.storage.data_dir().join("tmp").join(&default_name)
    };

    if let Some(parent) = zip_abs.parent() {
        let _ = tokio::fs::create_dir_all(parent).await;
    }

    let data_dir = s.storage.data_dir().to_path_buf();
    let py_script = r#"
import json, os, sys, zipfile
manifest_path, data_dir, zip_out = sys.argv[1], sys.argv[2], sys.argv[3]
precompressed = {'.mp4', '.jpg', '.jpeg', '.png', '.webp', '.mp3', '.zip', '.mov', '.m4a'}
count = 0
with zipfile.ZipFile(zip_out, 'w', allowZip64=True) as zf:
    zf.write(manifest_path, 'backup.json', compress_type=zipfile.ZIP_DEFLATED)
    for root, dirs, files in os.walk(data_dir):
        rel_root = os.path.relpath(root, data_dir).replace('\\', '/')
        if rel_root == 'tmp' or rel_root.startswith('tmp/'):
            dirs[:] = []
            continue
        for fname in files:
            full = os.path.join(root, fname)
            rel = os.path.relpath(full, data_dir).replace('\\', '/')
            if rel.startswith('tmp/'):
                continue
            ext = os.path.splitext(fname)[1].lower()
            ctype = zipfile.ZIP_STORED if ext in precompressed else zipfile.ZIP_DEFLATED
            zf.write(full, 'files/' + rel, compress_type=ctype)
            count += 1
sys.stdout.write(json.dumps({'files_count': count, 'size_bytes': os.path.getsize(zip_out)}))
"#;

    let out = tokio::process::Command::new("python")
        .args(["-c", py_script])
        .arg(&manifest_path)
        .arg(&data_dir)
        .arg(&zip_abs)
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::piped())
        .kill_on_drop(true)
        .output()
        .await
        .map_err(|e| DomainError::Internal(format!("Gagal menjalankan pembuat ZIP: {e}")))?;

    let _ = tokio::fs::remove_dir_all(&stage_dir).await;

    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(DomainError::Internal(format!("Gagal membuat backup ZIP: {err}")).into());
    }

    let stats: Value = serde_json::from_slice(&out.stdout).unwrap_or_else(|_| json!({}));
    let filename = zip_abs
        .file_name()
        .map(|n| n.to_string_lossy().to_string())
        .unwrap_or(default_name);

    Ok(Json(json!({
        "zip_path": zip_abs.to_string_lossy(),
        "filename": filename,
        "characters": characters.len(),
        "outfits": outfits.len(),
        "products": products.len(),
        "projects": projects.len(),
        "scenes": scenes.len(),
        "assets": assets.len(),
        "files_count": stats["files_count"].as_u64().unwrap_or(0),
        "size_bytes": stats["size_bytes"].as_u64().unwrap_or(0),
    })))
}

async fn import_full_backup(
    State(s): State<AppState>,
    Json(body): Json<ImportBackupRequest>,
) -> Result<Json<Value>, ApiError> {
    let zip_abs = std::path::PathBuf::from(body.zip_path.trim());
    if !zip_abs.exists() {
        return Err(DomainError::validation("File ZIP backup tidak ditemukan").into());
    }

    let data_dir = s.storage.data_dir().to_path_buf();
    let stage_dir = data_dir
        .join("tmp")
        .join(format!("import_backup_{}", Uuid::now_v7()));
    tokio::fs::create_dir_all(&stage_dir)
        .await
        .map_err(|e| DomainError::Storage(e.to_string()))?;
    let manifest_out = stage_dir.join("backup.json");

    let py_script = r#"
import json, os, shutil, sys, zipfile
zip_in, data_dir, manifest_out = sys.argv[1], sys.argv[2], sys.argv[3]
data_real = os.path.realpath(data_dir)
restored = 0
has_manifest = False
with zipfile.ZipFile(zip_in, 'r') as zf:
    for info in zf.infolist():
        name = info.filename.replace('\\', '/')
        if info.is_dir():
            continue
        if name == 'backup.json':
            with zf.open(info, 'r') as src, open(manifest_out, 'wb') as dst:
                shutil.copyfileobj(src, dst)
            has_manifest = True
        elif name.startswith('files/'):
            rel = name[len('files/'):]
            if not rel or '..' in rel.split('/') or rel.startswith('/'):
                continue
            target = os.path.realpath(os.path.join(data_real, *rel.split('/')))
            if not target.startswith(data_real + os.sep):
                continue
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with zf.open(info, 'r') as src, open(target, 'wb') as dst:
                shutil.copyfileobj(src, dst)
            restored += 1
if not has_manifest:
    sys.stderr.write('File ZIP tidak berisi backup.json yang valid')
    sys.exit(2)
sys.stdout.write(json.dumps({'files_restored': restored}))
"#;

    let out = tokio::process::Command::new("python")
        .args(["-c", py_script])
        .arg(&zip_abs)
        .arg(&data_dir)
        .arg(&manifest_out)
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::piped())
        .kill_on_drop(true)
        .output()
        .await
        .map_err(|e| DomainError::Internal(format!("Gagal mengekstrak ZIP: {e}")))?;

    if !out.status.success() {
        let _ = tokio::fs::remove_dir_all(&stage_dir).await;
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(DomainError::validation(format!("Backup ZIP tidak valid: {err}")).into());
    }

    let stats: Value = serde_json::from_slice(&out.stdout).unwrap_or_else(|_| json!({}));
    let manifest_bytes = tokio::fs::read(&manifest_out)
        .await
        .map_err(|e| DomainError::Storage(e.to_string()))?;
    let _ = tokio::fs::remove_dir_all(&stage_dir).await;

    let manifest: FullBackupManifest = serde_json::from_slice(&manifest_bytes)
        .map_err(|e| DomainError::validation(format!("Format backup.json rusak: {e}")))?;

    // 1. Restore Characters + Refs
    for ch in &manifest.characters {
        if s.characters.get(ch.id).await.is_ok() {
            let _ = s.characters.update(ch).await;
        } else {
            s.characters.create(ch).await?;
        }
        for r in &ch.refs {
            let _ = s.characters.add_ref(r).await;
        }
    }

    // 2. Restore Outfits + Refs
    for o in &manifest.outfits {
        if s.outfits.get(o.id).await.is_ok() {
            let _ = s.outfits.update(o).await;
        } else {
            s.outfits.create(o).await?;
        }
        for r in &o.refs {
            let _ = s.outfits.add_ref(r).await;
        }
    }

    // 3. Restore Products + Photos
    for prod in &manifest.products {
        if s.products.get(prod.id).await.is_ok() {
            let _ = s.products.update(prod).await;
        } else {
            s.products.create(prod).await?;
        }
        for ph in &prod.photos {
            let _ = s.products.add_photo(ph).await;
        }
    }

    // 4. Restore Projects
    for proj in &manifest.projects {
        if s.projects.get(proj.id).await.is_ok() {
            let _ = s.projects.update(proj).await;
        } else {
            s.projects.create(proj).await?;
        }
    }

    // 5. Restore Assets (before scenes so active_keyframe_id / active_clip_id references resolve)
    for asset in &manifest.assets {
        if s.assets.get(asset.id).await.is_err() {
            let _ = s.assets.create(asset).await;
        }
    }

    // 6. Restore Scenes
    for scene in &manifest.scenes {
        s.scenes.save(scene).await?;
    }

    // 7. Restore non-secret Settings
    for (k, v) in &manifest.settings {
        if k != "gemini_api_key" && k != "watch_folder" && k != "ffmpeg_path" {
            let _ = s.settings.set(k, v).await;
        }
    }

    Ok(Json(json!({
        "status": "restored",
        "characters": manifest.characters.len(),
        "outfits": manifest.outfits.len(),
        "products": manifest.products.len(),
        "projects": manifest.projects.len(),
        "scenes": manifest.scenes.len(),
        "assets": manifest.assets.len(),
        "files_restored": stats["files_restored"].as_u64().unwrap_or(0),
    })))
}

// ---------- Safe File Serving with HTTP Range (PRD 7.7) ----------

async fn serve_file(
    State(s): State<AppState>,
    Path(rel_path): Path<String>,
    headers: HeaderMap,
) -> Result<Response, ApiError> {
    let full = s.storage.resolve_safe(&rel_path)?;
    if !full.is_file() {
        return Err(DomainError::NotFound {
            entity: "File",
            id: rel_path,
        }
        .into());
    }

    let meta = tokio::fs::metadata(&full)
        .await
        .map_err(|e| DomainError::Storage(e.to_string()))?;
    let total_len = meta.len();
    let mime = mime_guess::from_path(&full).first_or_octet_stream();

    if let Some(range_val) = headers.get(RANGE).and_then(|v| v.to_str().ok()) {
        if let Some(spec) = range_val.strip_prefix("bytes=") {
            let parts: Vec<&str> = spec.split('-').collect();
            if parts.len() == 2 {
                let start = parts[0].parse::<u64>().unwrap_or(0);
                let end = parts[1]
                    .parse::<u64>()
                    .unwrap_or_else(|_| total_len.saturating_sub(1))
                    .min(total_len.saturating_sub(1));

                if start <= end && start < total_len {
                    let chunk_len = end - start + 1;
                    let mut file = tokio::fs::File::open(&full)
                        .await
                        .map_err(|e| DomainError::Storage(e.to_string()))?;
                    file.seek(std::io::SeekFrom::Start(start))
                        .await
                        .map_err(|e| DomainError::Storage(e.to_string()))?;
                    let mut buf = vec![0u8; chunk_len as usize];
                    file.read_exact(&mut buf)
                        .await
                        .map_err(|e| DomainError::Storage(e.to_string()))?;

                    return Ok((
                        StatusCode::PARTIAL_CONTENT,
                        [
                            (CONTENT_TYPE, mime.as_ref().to_string()),
                            (ACCEPT_RANGES, "bytes".to_string()),
                            (CONTENT_LENGTH, chunk_len.to_string()),
                            (CONTENT_RANGE, format!("bytes {start}-{end}/{total_len}")),
                        ],
                        Body::from(buf),
                    )
                        .into_response());
                }
            }
        }
    }

    let bytes = tokio::fs::read(&full)
        .await
        .map_err(|e| DomainError::Storage(e.to_string()))?;
    Ok((
        StatusCode::OK,
        [
            (CONTENT_TYPE, mime.as_ref().to_string()),
            (ACCEPT_RANGES, "bytes".to_string()),
            (CONTENT_LENGTH, total_len.to_string()),
        ],
        Body::from(bytes),
    )
        .into_response())
}

// ---------- Helpers ----------

async fn read_multipart_file(
    multipart: &mut Multipart,
    max_bytes: usize,
) -> Result<(String, Vec<u8>, Option<String>), ApiError> {
    let mut file_name = String::from("upload.bin");
    let mut file_bytes: Option<Vec<u8>> = None;
    let mut label: Option<String> = None;

    while let Some(field) = multipart
        .next_field()
        .await
        .map_err(|e| ApiError::bad_request(format!("Multipart error: {e}")))?
    {
        let name = field.name().unwrap_or("").to_string();
        if name == "label" {
            if let Ok(txt) = field.text().await {
                if !txt.trim().is_empty() {
                    label = Some(txt);
                }
            }
        } else if name == "file" || file_bytes.is_none() {
            if let Some(fnm) = field.file_name() {
                file_name = fnm.to_string();
            }
            let data = field
                .bytes()
                .await
                .map_err(|e| ApiError::bad_request(format!("Gagal membaca file: {e}")))?;
            if data.len() > max_bytes {
                return Err(ApiError::bad_request("Ukuran file melebihi batas maksimum"));
            }
            file_bytes = Some(data.to_vec());
        }
    }

    let bytes = file_bytes.ok_or_else(|| ApiError::bad_request("Field file wajib dikirim"))?;
    Ok((file_name, bytes, label))
}

fn ext_or(filename: &str, fallback: &str) -> String {
    std::path::Path::new(filename)
        .extension()
        .and_then(|e| e.to_str())
        .map(|e| e.to_ascii_lowercase())
        .filter(|e| !e.is_empty() && e.len() <= 8)
        .unwrap_or_else(|| fallback.to_string())
}
