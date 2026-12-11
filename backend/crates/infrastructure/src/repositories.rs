use async_trait::async_trait;
use chrono::{DateTime, Utc};
use domain::entities::*;
use domain::ports::*;
use domain::value::*;
use domain::DomainError;
use sqlx::{Row, SqlitePool};
use std::collections::HashMap;
use std::str::FromStr;

fn db_err(e: sqlx::Error) -> DomainError {
    DomainError::Internal(format!("Kesalahan database: {e}"))
}

fn parse_dt(s: &str) -> DateTime<Utc> {
    DateTime::parse_from_rfc3339(s)
        .map(|d| d.with_timezone(&Utc))
        .unwrap_or_else(|_| Utc::now())
}

#[derive(Clone)]
pub struct SqliteRepositories {
    pool: SqlitePool,
}

impl SqliteRepositories {
    pub fn new(pool: SqlitePool) -> Self {
        Self { pool }
    }
}

#[async_trait]
impl CharacterRepository for SqliteRepositories {
    async fn list(&self) -> Result<Vec<Character>, DomainError> {
        let rows = sqlx::query(
            "SELECT id, name, identity_prompt, negative_notes, created_at FROM characters ORDER BY created_at DESC",
        )
        .fetch_all(&self.pool)
        .await
        .map_err(db_err)?;

        let mut out = Vec::with_capacity(rows.len());
        for r in rows {
            let id_str: String = r.get("id");
            let id = CharacterId::parse(&id_str).map_err(|e| DomainError::Internal(e.to_string()))?;
            let refs = self.load_char_refs(id).await?;
            out.push(Character {
                id,
                name: r.get("name"),
                identity_prompt: r.get("identity_prompt"),
                negative_notes: r.get("negative_notes"),
                refs,
                created_at: parse_dt(&r.get::<String, _>("created_at")),
            });
        }
        Ok(out)
    }

    async fn get(&self, id: CharacterId) -> Result<Character, DomainError> {
        let row = sqlx::query(
            "SELECT id, name, identity_prompt, negative_notes, created_at FROM characters WHERE id = ?",
        )
        .bind(id.to_string())
        .fetch_optional(&self.pool)
        .await
        .map_err(db_err)?
        .ok_or_else(|| DomainError::NotFound {
            entity: "Character",
            id: id.to_string(),
        })?;

        let refs = self.load_char_refs(id).await?;
        Ok(Character {
            id,
            name: row.get("name"),
            identity_prompt: row.get("identity_prompt"),
            negative_notes: row.get("negative_notes"),
            refs,
            created_at: parse_dt(&row.get::<String, _>("created_at")),
        })
    }

    async fn create(&self, c: &Character) -> Result<(), DomainError> {
        sqlx::query(
            "INSERT INTO characters (id, name, identity_prompt, negative_notes, created_at) VALUES (?, ?, ?, ?, ?)",
        )
        .bind(c.id.to_string())
        .bind(&c.name)
        .bind(&c.identity_prompt)
        .bind(&c.negative_notes)
        .bind(c.created_at.to_rfc3339())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn update(&self, c: &Character) -> Result<(), DomainError> {
        sqlx::query(
            "UPDATE characters SET name = ?, identity_prompt = ?, negative_notes = ? WHERE id = ?",
        )
        .bind(&c.name)
        .bind(&c.identity_prompt)
        .bind(&c.negative_notes)
        .bind(c.id.to_string())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn delete(&self, id: CharacterId) -> Result<(), DomainError> {
        let res = sqlx::query("DELETE FROM characters WHERE id = ?")
            .bind(id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        if res.rows_affected() == 0 {
            return Err(DomainError::NotFound {
                entity: "Character",
                id: id.to_string(),
            });
        }
        Ok(())
    }

    async fn add_ref(&self, r: &CharacterRef) -> Result<(), DomainError> {
        sqlx::query(
            "INSERT INTO character_refs (id, character_id, path, label, sort_order) VALUES (?, ?, ?, ?, ?)",
        )
        .bind(r.id.to_string())
        .bind(r.character_id.to_string())
        .bind(&r.path)
        .bind(&r.label)
        .bind(r.sort_order)
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn delete_ref(&self, id: CharacterRefId) -> Result<(), DomainError> {
        sqlx::query("DELETE FROM character_refs WHERE id = ?")
            .bind(id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(())
    }
}

impl SqliteRepositories {
    async fn load_char_refs(&self, char_id: CharacterId) -> Result<Vec<CharacterRef>, DomainError> {
        let rows = sqlx::query(
            "SELECT id, character_id, path, label, sort_order FROM character_refs WHERE character_id = ? ORDER BY sort_order ASC",
        )
        .bind(char_id.to_string())
        .fetch_all(&self.pool)
        .await
        .map_err(db_err)?;

        let mut out = Vec::with_capacity(rows.len());
        for r in rows {
            out.push(CharacterRef {
                id: CharacterRefId::parse(&r.get::<String, _>("id")).unwrap_or_default(),
                character_id: char_id,
                path: r.get("path"),
                label: r.get("label"),
                sort_order: r.get("sort_order"),
            });
        }
        Ok(out)
    }

    async fn load_outfit_refs(&self, outfit_id: OutfitId) -> Result<Vec<OutfitRef>, DomainError> {
        let rows = sqlx::query(
            "SELECT id, outfit_id, path, sort_order FROM outfit_refs WHERE outfit_id = ? ORDER BY sort_order ASC",
        )
        .bind(outfit_id.to_string())
        .fetch_all(&self.pool)
        .await
        .map_err(db_err)?;

        let mut out = Vec::with_capacity(rows.len());
        for r in rows {
            out.push(OutfitRef {
                id: OutfitRefId::parse(&r.get::<String, _>("id")).unwrap_or_default(),
                outfit_id,
                path: r.get("path"),
                sort_order: r.get("sort_order"),
            });
        }
        Ok(out)
    }

    async fn load_product_photos(&self, product_id: ProductId) -> Result<Vec<ProductPhoto>, DomainError> {
        let rows = sqlx::query(
            "SELECT id, product_id, path, sort_order FROM product_photos WHERE product_id = ? ORDER BY sort_order ASC",
        )
        .bind(product_id.to_string())
        .fetch_all(&self.pool)
        .await
        .map_err(db_err)?;

        let mut out = Vec::with_capacity(rows.len());
        for r in rows {
            out.push(ProductPhoto {
                id: ProductPhotoId::parse(&r.get::<String, _>("id")).unwrap_or_default(),
                product_id,
                path: r.get("path"),
                sort_order: r.get("sort_order"),
            });
        }
        Ok(out)
    }

    fn row_to_scene(r: &sqlx::sqlite::SqliteRow) -> Result<Scene, DomainError> {
        let id = SceneId::parse(&r.get::<String, _>("id")).map_err(|e| DomainError::Internal(e.to_string()))?;
        let project_id = ProjectId::parse(&r.get::<String, _>("project_id"))
            .map_err(|e| DomainError::Internal(e.to_string()))?;
        let outfit_id = r
            .get::<Option<String>, _>("outfit_id")
            .and_then(|s| OutfitId::parse(&s).ok());
        let active_keyframe_id = r
            .get::<Option<String>, _>("active_keyframe_id")
            .and_then(|s| AssetId::parse(&s).ok());
        let active_clip_id = r
            .get::<Option<String>, _>("active_clip_id")
            .and_then(|s| AssetId::parse(&s).ok());

        Ok(Scene {
            id,
            project_id,
            idx: r.get("idx"),
            narration: r.get("narration"),
            on_screen_text: r.get("on_screen_text"),
            visual_description: r.get("visual_description"),
            camera_motion: r.get("camera_motion"),
            outfit_id,
            duration_sec: r.get("duration_sec"),
            keyframe_status: SceneStatus::from_str(&r.get::<String, _>("keyframe_status"))?,
            clip_status: SceneStatus::from_str(&r.get::<String, _>("clip_status"))?,
            active_keyframe_id,
            active_clip_id,
            use_ken_burns_fallback: r.get::<i32, _>("use_ken_burns_fallback") != 0,
        })
    }

    fn row_to_job(r: &sqlx::sqlite::SqliteRow) -> Result<Job, DomainError> {
        Ok(Job {
            id: JobId::parse(&r.get::<String, _>("id")).map_err(|e| DomainError::Internal(e.to_string()))?,
            project_id: r
                .get::<Option<String>, _>("project_id")
                .and_then(|s| ProjectId::parse(&s).ok()),
            kind: JobKind::from_str(&r.get::<String, _>("kind"))?,
            status: JobStatus::from_str(&r.get::<String, _>("status"))?,
            progress: r.get("progress"),
            payload: r.get("payload"),
            error: r.get("error"),
            attempts: r.get("attempts"),
            created_at: parse_dt(&r.get::<String, _>("created_at")),
            updated_at: parse_dt(&r.get::<String, _>("updated_at")),
        })
    }
}

#[async_trait]
impl OutfitRepository for SqliteRepositories {
    async fn list_by_character(&self, character_id: CharacterId) -> Result<Vec<Outfit>, DomainError> {
        let rows = sqlx::query(
            "SELECT id, character_id, name, type, description, created_at FROM outfits WHERE character_id = ? ORDER BY created_at DESC",
        )
        .bind(character_id.to_string())
        .fetch_all(&self.pool)
        .await
        .map_err(db_err)?;

        let mut out = Vec::with_capacity(rows.len());
        for r in rows {
            let id = OutfitId::parse(&r.get::<String, _>("id")).unwrap_or_default();
            let refs = self.load_outfit_refs(id).await?;
            out.push(Outfit {
                id,
                character_id: Some(character_id),
                name: r.get("name"),
                outfit_type: OutfitType::from_str(&r.get::<String, _>("type"))?,
                description: r.get("description"),
                refs,
                created_at: parse_dt(&r.get::<String, _>("created_at")),
            });
        }
        Ok(out)
    }

    async fn get(&self, id: OutfitId) -> Result<Outfit, DomainError> {
        let r = sqlx::query(
            "SELECT id, character_id, name, type, description, created_at FROM outfits WHERE id = ?",
        )
        .bind(id.to_string())
        .fetch_optional(&self.pool)
        .await
        .map_err(db_err)?
        .ok_or_else(|| DomainError::NotFound {
            entity: "Outfit",
            id: id.to_string(),
        })?;

        let refs = self.load_outfit_refs(id).await?;
        Ok(Outfit {
            id,
            character_id: r
                .get::<Option<String>, _>("character_id")
                .and_then(|s| CharacterId::parse(&s).ok()),
            name: r.get("name"),
            outfit_type: OutfitType::from_str(&r.get::<String, _>("type"))?,
            description: r.get("description"),
            refs,
            created_at: parse_dt(&r.get::<String, _>("created_at")),
        })
    }

    async fn create(&self, o: &Outfit) -> Result<(), DomainError> {
        sqlx::query(
            "INSERT INTO outfits (id, character_id, name, type, description, created_at) VALUES (?, ?, ?, ?, ?, ?)",
        )
        .bind(o.id.to_string())
        .bind(o.character_id.map(|c| c.to_string()))
        .bind(&o.name)
        .bind(o.outfit_type.as_str())
        .bind(&o.description)
        .bind(o.created_at.to_rfc3339())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn update(&self, o: &Outfit) -> Result<(), DomainError> {
        sqlx::query("UPDATE outfits SET name = ?, description = ? WHERE id = ?")
            .bind(&o.name)
            .bind(&o.description)
            .bind(o.id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(())
    }

    async fn delete(&self, id: OutfitId) -> Result<(), DomainError> {
        sqlx::query("DELETE FROM outfits WHERE id = ?")
            .bind(id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(())
    }

    async fn add_ref(&self, r: &OutfitRef) -> Result<(), DomainError> {
        sqlx::query("INSERT INTO outfit_refs (id, outfit_id, path, sort_order) VALUES (?, ?, ?, ?)")
            .bind(r.id.to_string())
            .bind(r.outfit_id.to_string())
            .bind(&r.path)
            .bind(r.sort_order)
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(())
    }
}

#[async_trait]
impl ProductRepository for SqliteRepositories {
    async fn list(&self) -> Result<Vec<Product>, DomainError> {
        let rows = sqlx::query(
            "SELECT id, name, category, is_wearable, benefits, price, cta, platform, created_at FROM products ORDER BY created_at DESC",
        )
        .fetch_all(&self.pool)
        .await
        .map_err(db_err)?;

        let mut out = Vec::with_capacity(rows.len());
        for r in rows {
            let id = ProductId::parse(&r.get::<String, _>("id")).unwrap_or_default();
            let photos = self.load_product_photos(id).await?;
            let benefits: Vec<String> =
                serde_json::from_str(&r.get::<String, _>("benefits")).unwrap_or_default();
            out.push(Product {
                id,
                name: r.get("name"),
                category: r.get("category"),
                is_wearable: r.get::<i32, _>("is_wearable") != 0,
                benefits,
                price: r.get("price"),
                cta: r.get("cta"),
                platform: r.get("platform"),
                photos,
                created_at: parse_dt(&r.get::<String, _>("created_at")),
            });
        }
        Ok(out)
    }

    async fn get(&self, id: ProductId) -> Result<Product, DomainError> {
        let r = sqlx::query(
            "SELECT id, name, category, is_wearable, benefits, price, cta, platform, created_at FROM products WHERE id = ?",
        )
        .bind(id.to_string())
        .fetch_optional(&self.pool)
        .await
        .map_err(db_err)?
        .ok_or_else(|| DomainError::NotFound {
            entity: "Product",
            id: id.to_string(),
        })?;

        let photos = self.load_product_photos(id).await?;
        let benefits: Vec<String> =
            serde_json::from_str(&r.get::<String, _>("benefits")).unwrap_or_default();
        Ok(Product {
            id,
            name: r.get("name"),
            category: r.get("category"),
            is_wearable: r.get::<i32, _>("is_wearable") != 0,
            benefits,
            price: r.get("price"),
            cta: r.get("cta"),
            platform: r.get("platform"),
            photos,
            created_at: parse_dt(&r.get::<String, _>("created_at")),
        })
    }

    async fn create(&self, p: &Product) -> Result<(), DomainError> {
        let benefits_json = serde_json::to_string(&p.benefits).unwrap_or_else(|_| "[]".into());
        sqlx::query(
            "INSERT INTO products (id, name, category, is_wearable, benefits, price, cta, platform, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(p.id.to_string())
        .bind(&p.name)
        .bind(&p.category)
        .bind(if p.is_wearable { 1 } else { 0 })
        .bind(benefits_json)
        .bind(&p.price)
        .bind(&p.cta)
        .bind(&p.platform)
        .bind(p.created_at.to_rfc3339())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn update(&self, p: &Product) -> Result<(), DomainError> {
        let benefits_json = serde_json::to_string(&p.benefits).unwrap_or_else(|_| "[]".into());
        sqlx::query(
            "UPDATE products SET name = ?, category = ?, is_wearable = ?, benefits = ?, price = ?, cta = ?, platform = ? WHERE id = ?",
        )
        .bind(&p.name)
        .bind(&p.category)
        .bind(if p.is_wearable { 1 } else { 0 })
        .bind(benefits_json)
        .bind(&p.price)
        .bind(&p.cta)
        .bind(&p.platform)
        .bind(p.id.to_string())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn delete(&self, id: ProductId) -> Result<(), DomainError> {
        let res = sqlx::query("DELETE FROM products WHERE id = ?")
            .bind(id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        if res.rows_affected() == 0 {
            return Err(DomainError::NotFound {
                entity: "Product",
                id: id.to_string(),
            });
        }
        Ok(())
    }

    async fn add_photo(&self, photo: &ProductPhoto) -> Result<(), DomainError> {
        sqlx::query("INSERT INTO product_photos (id, product_id, path, sort_order) VALUES (?, ?, ?, ?)")
            .bind(photo.id.to_string())
            .bind(photo.product_id.to_string())
            .bind(&photo.path)
            .bind(photo.sort_order)
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(())
    }
}

#[async_trait]
impl ProjectRepository for SqliteRepositories {
    async fn list(&self) -> Result<Vec<Project>, DomainError> {
        let rows = sqlx::query(
            "SELECT id, title, character_id, product_id, outfit_id, template, target_duration_sec, language, setting, status, style_preset, ai_label, is_favorite, created_at, updated_at FROM projects ORDER BY updated_at DESC",
        )
        .fetch_all(&self.pool)
        .await
        .map_err(db_err)?;

        let mut out = Vec::with_capacity(rows.len());
        for r in rows {
            out.push(Project {
                id: ProjectId::parse(&r.get::<String, _>("id")).unwrap_or_default(),
                title: r.get("title"),
                character_id: CharacterId::parse(&r.get::<String, _>("character_id")).unwrap_or_default(),
                product_id: ProductId::parse(&r.get::<String, _>("product_id")).unwrap_or_default(),
                outfit_id: r
                    .get::<Option<String>, _>("outfit_id")
                    .and_then(|s| OutfitId::parse(&s).ok()),
                template: ProjectTemplate::from_str(&r.get::<String, _>("template"))?,
                target_duration_sec: r.get("target_duration_sec"),
                language: r.get("language"),
                setting: r.get("setting"),
                status: ProjectStatus::from_str(&r.get::<String, _>("status"))?,
                style_preset: r.get("style_preset"),
                ai_label: r.get::<i32, _>("ai_label") != 0,
                is_favorite: r.get::<i32, _>("is_favorite") != 0,
                created_at: parse_dt(&r.get::<String, _>("created_at")),
                updated_at: parse_dt(&r.get::<String, _>("updated_at")),
            });
        }
        Ok(out)
    }

    async fn get(&self, id: ProjectId) -> Result<Project, DomainError> {
        let r = sqlx::query(
            "SELECT id, title, character_id, product_id, outfit_id, template, target_duration_sec, language, setting, status, style_preset, ai_label, is_favorite, created_at, updated_at FROM projects WHERE id = ?",
        )
        .bind(id.to_string())
        .fetch_optional(&self.pool)
        .await
        .map_err(db_err)?
        .ok_or_else(|| DomainError::NotFound {
            entity: "Project",
            id: id.to_string(),
        })?;

        Ok(Project {
            id,
            title: r.get("title"),
            character_id: CharacterId::parse(&r.get::<String, _>("character_id")).unwrap_or_default(),
            product_id: ProductId::parse(&r.get::<String, _>("product_id")).unwrap_or_default(),
            outfit_id: r
                .get::<Option<String>, _>("outfit_id")
                .and_then(|s| OutfitId::parse(&s).ok()),
            template: ProjectTemplate::from_str(&r.get::<String, _>("template"))?,
            target_duration_sec: r.get("target_duration_sec"),
            language: r.get("language"),
            setting: r.get("setting"),
            status: ProjectStatus::from_str(&r.get::<String, _>("status"))?,
            style_preset: r.get("style_preset"),
            ai_label: r.get::<i32, _>("ai_label") != 0,
            is_favorite: r.get::<i32, _>("is_favorite") != 0,
            created_at: parse_dt(&r.get::<String, _>("created_at")),
            updated_at: parse_dt(&r.get::<String, _>("updated_at")),
        })
    }

    async fn create(&self, p: &Project) -> Result<(), DomainError> {
        sqlx::query(
            "INSERT INTO projects (id, title, character_id, product_id, outfit_id, template, target_duration_sec, language, setting, status, style_preset, ai_label, is_favorite, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(p.id.to_string())
        .bind(&p.title)
        .bind(p.character_id.to_string())
        .bind(p.product_id.to_string())
        .bind(p.outfit_id.map(|o| o.to_string()))
        .bind(p.template.as_str())
        .bind(p.target_duration_sec)
        .bind(&p.language)
        .bind(&p.setting)
        .bind(p.status.as_str())
        .bind(&p.style_preset)
        .bind(if p.ai_label { 1 } else { 0 })
        .bind(if p.is_favorite { 1 } else { 0 })
        .bind(p.created_at.to_rfc3339())
        .bind(p.updated_at.to_rfc3339())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn update(&self, p: &Project) -> Result<(), DomainError> {
        sqlx::query(
            "UPDATE projects SET title = ?, outfit_id = ?, template = ?, target_duration_sec = ?, language = ?, setting = ?, status = ?, style_preset = ?, ai_label = ?, is_favorite = ?, updated_at = ? WHERE id = ?",
        )
        .bind(&p.title)
        .bind(p.outfit_id.map(|o| o.to_string()))
        .bind(p.template.as_str())
        .bind(p.target_duration_sec)
        .bind(&p.language)
        .bind(&p.setting)
        .bind(p.status.as_str())
        .bind(&p.style_preset)
        .bind(if p.ai_label { 1 } else { 0 })
        .bind(if p.is_favorite { 1 } else { 0 })
        .bind(p.updated_at.to_rfc3339())
        .bind(p.id.to_string())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn delete(&self, id: ProjectId) -> Result<(), DomainError> {
        let res = sqlx::query("DELETE FROM projects WHERE id = ?")
            .bind(id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        if res.rows_affected() == 0 {
            return Err(DomainError::NotFound {
                entity: "Project",
                id: id.to_string(),
            });
        }
        Ok(())
    }
}

#[async_trait]
impl SceneRepository for SqliteRepositories {
    async fn list_by_project(&self, project_id: ProjectId) -> Result<Vec<Scene>, DomainError> {
        let rows = sqlx::query("SELECT * FROM scenes WHERE project_id = ? ORDER BY idx ASC")
            .bind(project_id.to_string())
            .fetch_all(&self.pool)
            .await
            .map_err(db_err)?;

        rows.iter().map(Self::row_to_scene).collect()
    }

    async fn get(&self, id: SceneId) -> Result<Scene, DomainError> {
        let row = sqlx::query("SELECT * FROM scenes WHERE id = ?")
            .bind(id.to_string())
            .fetch_optional(&self.pool)
            .await
            .map_err(db_err)?
            .ok_or_else(|| DomainError::NotFound {
                entity: "Scene",
                id: id.to_string(),
            })?;
        Self::row_to_scene(&row)
    }

    async fn save(&self, s: &Scene) -> Result<(), DomainError> {
        sqlx::query(
            "INSERT INTO scenes (id, project_id, idx, narration, on_screen_text, visual_description, camera_motion, outfit_id, duration_sec, keyframe_status, clip_status, active_keyframe_id, active_clip_id, use_ken_burns_fallback)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
             ON CONFLICT(id) DO UPDATE SET
               idx=excluded.idx,
               narration=excluded.narration,
               on_screen_text=excluded.on_screen_text,
               visual_description=excluded.visual_description,
               camera_motion=excluded.camera_motion,
               outfit_id=excluded.outfit_id,
               duration_sec=excluded.duration_sec,
               keyframe_status=excluded.keyframe_status,
               clip_status=excluded.clip_status,
               active_keyframe_id=excluded.active_keyframe_id,
               active_clip_id=excluded.active_clip_id,
               use_ken_burns_fallback=excluded.use_ken_burns_fallback",
        )
        .bind(s.id.to_string())
        .bind(s.project_id.to_string())
        .bind(s.idx)
        .bind(&s.narration)
        .bind(&s.on_screen_text)
        .bind(&s.visual_description)
        .bind(&s.camera_motion)
        .bind(s.outfit_id.map(|o| o.to_string()))
        .bind(s.duration_sec)
        .bind(s.keyframe_status.as_str())
        .bind(s.clip_status.as_str())
        .bind(s.active_keyframe_id.map(|a| a.to_string()))
        .bind(s.active_clip_id.map(|a| a.to_string()))
        .bind(if s.use_ken_burns_fallback { 1 } else { 0 })
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn replace_all(&self, project_id: ProjectId, scenes: &[Scene]) -> Result<(), DomainError> {
        let mut tx = self.pool.begin().await.map_err(db_err)?;
        sqlx::query("DELETE FROM scenes WHERE project_id = ?")
            .bind(project_id.to_string())
            .execute(&mut *tx)
            .await
            .map_err(db_err)?;

        for s in scenes {
            sqlx::query(
                "INSERT INTO scenes (id, project_id, idx, narration, on_screen_text, visual_description, camera_motion, outfit_id, duration_sec, keyframe_status, clip_status, active_keyframe_id, active_clip_id, use_ken_burns_fallback)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            )
            .bind(s.id.to_string())
            .bind(project_id.to_string())
            .bind(s.idx)
            .bind(&s.narration)
            .bind(&s.on_screen_text)
            .bind(&s.visual_description)
            .bind(&s.camera_motion)
            .bind(s.outfit_id.map(|o| o.to_string()))
            .bind(s.duration_sec)
            .bind(s.keyframe_status.as_str())
            .bind(s.clip_status.as_str())
            .bind(s.active_keyframe_id.map(|a| a.to_string()))
            .bind(s.active_clip_id.map(|a| a.to_string()))
            .bind(if s.use_ken_burns_fallback { 1 } else { 0 })
            .execute(&mut *tx)
            .await
            .map_err(db_err)?;
        }

        tx.commit().await.map_err(db_err)?;
        Ok(())
    }

    async fn find_awaiting(&self) -> Result<Option<(Scene, AssetKind)>, DomainError> {
        if let Some(row) = sqlx::query("SELECT * FROM scenes WHERE keyframe_status = 'awaiting' LIMIT 1")
            .fetch_optional(&self.pool)
            .await
            .map_err(db_err)?
        {
            return Ok(Some((Self::row_to_scene(&row)?, AssetKind::Keyframe)));
        }
        if let Some(row) = sqlx::query("SELECT * FROM scenes WHERE clip_status = 'awaiting' LIMIT 1")
            .fetch_optional(&self.pool)
            .await
            .map_err(db_err)?
        {
            return Ok(Some((Self::row_to_scene(&row)?, AssetKind::Clip)));
        }
        Ok(None)
    }

    async fn clear_awaiting_in_project(&self, project_id: ProjectId, kind: AssetKind) -> Result<(), DomainError> {
        match kind {
            AssetKind::Keyframe => {
                sqlx::query("UPDATE scenes SET keyframe_status = 'pending' WHERE project_id = ? AND keyframe_status = 'awaiting'")
                    .bind(project_id.to_string())
                    .execute(&self.pool)
                    .await
                    .map_err(db_err)?;
            }
            AssetKind::Clip => {
                sqlx::query("UPDATE scenes SET clip_status = 'pending' WHERE project_id = ? AND clip_status = 'awaiting'")
                    .bind(project_id.to_string())
                    .execute(&self.pool)
                    .await
                    .map_err(db_err)?;
            }
            _ => {}
        }
        Ok(())
    }
}

#[async_trait]
impl AssetRepository for SqliteRepositories {
    async fn list_by_project(&self, project_id: ProjectId) -> Result<Vec<Asset>, DomainError> {
        let rows = sqlx::query("SELECT * FROM assets WHERE project_id = ? ORDER BY created_at DESC")
            .bind(project_id.to_string())
            .fetch_all(&self.pool)
            .await
            .map_err(db_err)?;
        self.map_assets(rows)
    }

    async fn list_by_scene(&self, scene_id: SceneId, kind: Option<AssetKind>) -> Result<Vec<Asset>, DomainError> {
        let rows = if let Some(k) = kind {
            sqlx::query("SELECT * FROM assets WHERE scene_id = ? AND kind = ? ORDER BY version DESC")
                .bind(scene_id.to_string())
                .bind(k.as_str())
                .fetch_all(&self.pool)
                .await
                .map_err(db_err)?
        } else {
            sqlx::query("SELECT * FROM assets WHERE scene_id = ? ORDER BY version DESC")
                .bind(scene_id.to_string())
                .fetch_all(&self.pool)
                .await
                .map_err(db_err)?
        };
        self.map_assets(rows)
    }

    async fn get(&self, id: AssetId) -> Result<Asset, DomainError> {
        let row = sqlx::query("SELECT * FROM assets WHERE id = ?")
            .bind(id.to_string())
            .fetch_optional(&self.pool)
            .await
            .map_err(db_err)?
            .ok_or_else(|| DomainError::NotFound {
                entity: "Asset",
                id: id.to_string(),
            })?;
        Ok(self.map_assets(vec![row])?.remove(0))
    }

    async fn create(&self, a: &Asset) -> Result<(), DomainError> {
        sqlx::query(
            "INSERT INTO assets (id, project_id, scene_id, kind, version, path, sha256, width, height, duration_sec, source, created_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(a.id.to_string())
        .bind(a.project_id.to_string())
        .bind(a.scene_id.map(|s| s.to_string()))
        .bind(a.kind.as_str())
        .bind(a.version)
        .bind(&a.path)
        .bind(&a.sha256)
        .bind(a.width)
        .bind(a.height)
        .bind(a.duration_sec)
        .bind(a.source.as_str())
        .bind(a.created_at.to_rfc3339())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn next_version(&self, scene_id: SceneId, kind: AssetKind) -> Result<i32, DomainError> {
        let row = sqlx::query("SELECT COALESCE(MAX(version), 0) AS max_v FROM assets WHERE scene_id = ? AND kind = ?")
            .bind(scene_id.to_string())
            .bind(kind.as_str())
            .fetch_one(&self.pool)
            .await
            .map_err(db_err)?;
        let max_v: i32 = row.get("max_v");
        Ok(max_v + 1)
    }

    async fn save_prompt_bundle(&self, b: &PromptBundle) -> Result<(), DomainError> {
        let refs_json = serde_json::to_string(&b.reference_paths).unwrap_or_else(|_| "[]".into());
        sqlx::query(
            "INSERT INTO prompt_bundles (id, scene_id, kind, prompt_text, reference_paths, expected_filename, created_at)
             VALUES (?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(b.id.to_string())
        .bind(b.scene_id.to_string())
        .bind(b.kind.as_str())
        .bind(&b.prompt_text)
        .bind(refs_json)
        .bind(&b.expected_filename)
        .bind(b.created_at.to_rfc3339())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn latest_prompt_bundle(&self, scene_id: SceneId, kind: PromptKind) -> Result<Option<PromptBundle>, DomainError> {
        let row = sqlx::query(
            "SELECT * FROM prompt_bundles WHERE scene_id = ? AND kind = ? ORDER BY created_at DESC LIMIT 1",
        )
        .bind(scene_id.to_string())
        .bind(kind.as_str())
        .fetch_optional(&self.pool)
        .await
        .map_err(db_err)?;

        let Some(r) = row else { return Ok(None) };
        let reference_paths: Vec<String> =
            serde_json::from_str(&r.get::<String, _>("reference_paths")).unwrap_or_default();
        Ok(Some(PromptBundle {
            id: PromptBundleId::parse(&r.get::<String, _>("id")).unwrap_or_default(),
            scene_id,
            kind,
            prompt_text: r.get("prompt_text"),
            reference_paths,
            expected_filename: r.get("expected_filename"),
            created_at: parse_dt(&r.get::<String, _>("created_at")),
        }))
    }
}

impl SqliteRepositories {
    fn map_assets(&self, rows: Vec<sqlx::sqlite::SqliteRow>) -> Result<Vec<Asset>, DomainError> {
        let mut out = Vec::with_capacity(rows.len());
        for r in rows {
            out.push(Asset {
                id: AssetId::parse(&r.get::<String, _>("id")).unwrap_or_default(),
                project_id: ProjectId::parse(&r.get::<String, _>("project_id")).unwrap_or_default(),
                scene_id: r
                    .get::<Option<String>, _>("scene_id")
                    .and_then(|s| SceneId::parse(&s).ok()),
                kind: AssetKind::from_str(&r.get::<String, _>("kind"))?,
                version: r.get("version"),
                path: r.get("path"),
                sha256: r.get("sha256"),
                width: r.get("width"),
                height: r.get("height"),
                duration_sec: r.get("duration_sec"),
                source: AssetSource::from_str(&r.get::<String, _>("source"))?,
                created_at: parse_dt(&r.get::<String, _>("created_at")),
            });
        }
        Ok(out)
    }
}

#[async_trait]
impl ImportRepository for SqliteRepositories {
    async fn list(&self, status: Option<ImportStatus>, after: Option<&str>) -> Result<Vec<ImportCandidate>, DomainError> {
        let rows = match (status, after) {
            (Some(st), Some(aft)) => {
                sqlx::query("SELECT * FROM import_candidates WHERE status = ? AND created_at > ? ORDER BY created_at DESC")
                    .bind(st.as_str())
                    .bind(aft)
                    .fetch_all(&self.pool)
                    .await
                    .map_err(db_err)?
            }
            (Some(st), None) => {
                sqlx::query("SELECT * FROM import_candidates WHERE status = ? ORDER BY created_at DESC")
                    .bind(st.as_str())
                    .fetch_all(&self.pool)
                    .await
                    .map_err(db_err)?
            }
            (None, Some(aft)) => {
                sqlx::query("SELECT * FROM import_candidates WHERE created_at > ? ORDER BY created_at DESC")
                    .bind(aft)
                    .fetch_all(&self.pool)
                    .await
                    .map_err(db_err)?
            }
            (None, None) => {
                sqlx::query("SELECT * FROM import_candidates ORDER BY created_at DESC LIMIT 200")
                    .fetch_all(&self.pool)
                    .await
                    .map_err(db_err)?
            }
        };

        let mut out = Vec::with_capacity(rows.len());
        for r in rows {
            out.push(ImportCandidate {
                id: ImportCandidateId::parse(&r.get::<String, _>("id")).unwrap_or_default(),
                source_path: r.get("source_path"),
                sha256: r.get("sha256"),
                detected_scene_idx: r.get("detected_scene_idx"),
                assigned_scene_id: r
                    .get::<Option<String>, _>("assigned_scene_id")
                    .and_then(|s| SceneId::parse(&s).ok()),
                status: ImportStatus::from_str(&r.get::<String, _>("status"))?,
                created_at: parse_dt(&r.get::<String, _>("created_at")),
            });
        }
        Ok(out)
    }

    async fn get(&self, id: ImportCandidateId) -> Result<ImportCandidate, DomainError> {
        let r = sqlx::query("SELECT * FROM import_candidates WHERE id = ?")
            .bind(id.to_string())
            .fetch_optional(&self.pool)
            .await
            .map_err(db_err)?
            .ok_or_else(|| DomainError::NotFound {
                entity: "ImportCandidate",
                id: id.to_string(),
            })?;

        Ok(ImportCandidate {
            id,
            source_path: r.get("source_path"),
            sha256: r.get("sha256"),
            detected_scene_idx: r.get("detected_scene_idx"),
            assigned_scene_id: r
                .get::<Option<String>, _>("assigned_scene_id")
                .and_then(|s| SceneId::parse(&s).ok()),
            status: ImportStatus::from_str(&r.get::<String, _>("status"))?,
            created_at: parse_dt(&r.get::<String, _>("created_at")),
        })
    }

    async fn find_by_sha256(&self, sha256: &str) -> Result<Option<ImportCandidate>, DomainError> {
        let row = sqlx::query("SELECT * FROM import_candidates WHERE sha256 = ?")
            .bind(sha256)
            .fetch_optional(&self.pool)
            .await
            .map_err(db_err)?;

        let Some(r) = row else { return Ok(None) };
        Ok(Some(ImportCandidate {
            id: ImportCandidateId::parse(&r.get::<String, _>("id")).unwrap_or_default(),
            source_path: r.get("source_path"),
            sha256: r.get("sha256"),
            detected_scene_idx: r.get("detected_scene_idx"),
            assigned_scene_id: r
                .get::<Option<String>, _>("assigned_scene_id")
                .and_then(|s| SceneId::parse(&s).ok()),
            status: ImportStatus::from_str(&r.get::<String, _>("status"))?,
            created_at: parse_dt(&r.get::<String, _>("created_at")),
        }))
    }

    async fn create(&self, c: &ImportCandidate) -> Result<(), DomainError> {
        sqlx::query(
            "INSERT INTO import_candidates (id, source_path, sha256, detected_scene_idx, assigned_scene_id, status, created_at)
             VALUES (?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(c.id.to_string())
        .bind(&c.source_path)
        .bind(&c.sha256)
        .bind(c.detected_scene_idx)
        .bind(c.assigned_scene_id.map(|s| s.to_string()))
        .bind(c.status.as_str())
        .bind(c.created_at.to_rfc3339())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn update(&self, c: &ImportCandidate) -> Result<(), DomainError> {
        sqlx::query("UPDATE import_candidates SET assigned_scene_id = ?, status = ? WHERE id = ?")
            .bind(c.assigned_scene_id.map(|s| s.to_string()))
            .bind(c.status.as_str())
            .bind(c.id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(())
    }
}

#[async_trait]
impl JobRepository for SqliteRepositories {
    async fn list(&self, limit: i64) -> Result<Vec<Job>, DomainError> {
        let rows = sqlx::query("SELECT * FROM jobs ORDER BY created_at DESC LIMIT ?")
            .bind(limit)
            .fetch_all(&self.pool)
            .await
            .map_err(db_err)?;
        rows.iter().map(Self::row_to_job).collect()
    }

    async fn get(&self, id: JobId) -> Result<Job, DomainError> {
        let row = sqlx::query("SELECT * FROM jobs WHERE id = ?")
            .bind(id.to_string())
            .fetch_optional(&self.pool)
            .await
            .map_err(db_err)?
            .ok_or_else(|| DomainError::NotFound {
                entity: "Job",
                id: id.to_string(),
            })?;
        Self::row_to_job(&row)
    }

    async fn create(&self, j: &Job) -> Result<(), DomainError> {
        sqlx::query(
            "INSERT INTO jobs (id, project_id, kind, status, progress, payload, error, attempts, created_at, updated_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(j.id.to_string())
        .bind(j.project_id.map(|p| p.to_string()))
        .bind(j.kind.as_str())
        .bind(j.status.as_str())
        .bind(j.progress)
        .bind(&j.payload)
        .bind(&j.error)
        .bind(j.attempts)
        .bind(j.created_at.to_rfc3339())
        .bind(j.updated_at.to_rfc3339())
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }

    async fn claim_next(&self) -> Result<Option<Job>, DomainError> {
        let now = Utc::now().to_rfc3339();
        let row = sqlx::query(
            "UPDATE jobs SET status = 'running', attempts = attempts + 1, updated_at = ?
             WHERE id = (SELECT id FROM jobs WHERE status = 'queued' ORDER BY created_at ASC LIMIT 1)
             RETURNING *",
        )
        .bind(now)
        .fetch_optional(&self.pool)
        .await
        .map_err(db_err)?;

        match row {
            Some(r) => Ok(Some(Self::row_to_job(&r)?)),
            None => Ok(None),
        }
    }

    async fn update_progress(&self, id: JobId, progress: f64) -> Result<(), DomainError> {
        sqlx::query("UPDATE jobs SET progress = ?, updated_at = ? WHERE id = ?")
            .bind(progress)
            .bind(Utc::now().to_rfc3339())
            .bind(id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(())
    }

    async fn complete(&self, id: JobId, payload: Option<String>) -> Result<(), DomainError> {
        sqlx::query("UPDATE jobs SET status = 'done', progress = 1.0, payload = COALESCE(?, payload), updated_at = ? WHERE id = ?")
            .bind(payload)
            .bind(Utc::now().to_rfc3339())
            .bind(id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(())
    }

    async fn fail(&self, id: JobId, error: String) -> Result<(), DomainError> {
        sqlx::query("UPDATE jobs SET status = 'failed', error = ?, updated_at = ? WHERE id = ?")
            .bind(error)
            .bind(Utc::now().to_rfc3339())
            .bind(id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(())
    }

    async fn cancel(&self, id: JobId) -> Result<(), DomainError> {
        sqlx::query("UPDATE jobs SET status = 'cancelled', updated_at = ? WHERE id = ? AND status IN ('queued', 'running')")
            .bind(Utc::now().to_rfc3339())
            .bind(id.to_string())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(())
    }

    async fn requeue_running(&self) -> Result<u64, DomainError> {
        let res = sqlx::query("UPDATE jobs SET status = 'queued', updated_at = ? WHERE status = 'running'")
            .bind(Utc::now().to_rfc3339())
            .execute(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(res.rows_affected())
    }
}

#[async_trait]
impl SettingsRepository for SqliteRepositories {
    async fn get_all(&self) -> Result<HashMap<String, String>, DomainError> {
        let rows = sqlx::query("SELECT key, value FROM settings")
            .fetch_all(&self.pool)
            .await
            .map_err(db_err)?;
        let mut map = HashMap::new();
        for r in rows {
            map.insert(r.get("key"), r.get("value"));
        }
        Ok(map)
    }

    async fn get(&self, key: &str) -> Result<Option<String>, DomainError> {
        let row = sqlx::query("SELECT value FROM settings WHERE key = ?")
            .bind(key)
            .fetch_optional(&self.pool)
            .await
            .map_err(db_err)?;
        Ok(row.map(|r| r.get("value")))
    }

    async fn set(&self, key: &str, value: &str) -> Result<(), DomainError> {
        sqlx::query(
            "INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        )
        .bind(key)
        .bind(value)
        .execute(&self.pool)
        .await
        .map_err(db_err)?;
        Ok(())
    }
}
