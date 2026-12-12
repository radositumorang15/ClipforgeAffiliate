use chrono::Utc;
use domain::entities::{Character, Outfit, Product, Project, PromptBundle, Scene};
use domain::value::{OutfitType, PromptBundleId, PromptKind};

const SCRIPT_TEMPLATE: &str = include_str!("../../../prompts/script.txt");
const KEYFRAME_TEMPLATE: &str = include_str!("../../../prompts/keyframe.txt");
const MOTION_TEMPLATE: &str = include_str!("../../../prompts/motion.txt");

#[derive(Debug, Default, Clone)]
pub struct PromptBuilder;

impl PromptBuilder {
    pub fn new() -> Self {
        Self
    }

    pub fn build_script_prompt(&self, project: &Project, product: &Product) -> String {
        let scene_count = ((project.target_duration_sec as f64) / 6.0).round().clamp(3.0, 10.0) as i32;
        let benefits = if product.benefits.is_empty() {
            "-".to_string()
        } else {
            product
                .benefits
                .iter()
                .map(|b| format!("- {b}"))
                .collect::<Vec<_>>()
                .join("\n")
        };

        SCRIPT_TEMPLATE
            .replace("{platform}", product.platform.as_deref().unwrap_or("TikTok/Shopee Video"))
            .replace("{product_name}", &product.name)
            .replace("{benefits}", &benefits)
            .replace("{price}", product.price.as_deref().unwrap_or("tidak disebutkan"))
            .replace("{cta}", product.cta.as_deref().unwrap_or("Cek keranjang kuning sekarang"))
            .replace("{template_name}", project.template.display_name())
            .replace("{template_structure}", project.template.structure())
            .replace("{duration}", &project.target_duration_sec.to_string())
            .replace("{scene_count}", &scene_count.to_string())
    }

    pub fn build_keyframe_bundle(
        &self,
        project: &Project,
        character: &Character,
        product: &Product,
        outfit: Option<&Outfit>,
        scene: &Scene,
        scene1_approved_keyframe_path: Option<&str>,
    ) -> PromptBundle {
        let mut refs: Vec<String> = Vec::new();

        // 1. Up to 3 character refs
        for r in character.refs.iter().take(3) {
            refs.push(r.path.clone());
        }

        // 2. Outfit block & refs (PRD 6.1b & 10.4)
        let outfit_block = if product.is_wearable
            || matches!(outfit.map(|o| o.outfit_type), Some(OutfitType::FromProduct))
        {
            "Pakaian: persis seperti produk pada foto produk terlampir. Motif, warna, potongan, dan detail kain tidak boleh berubah.".to_string()
        } else if let Some(o) = outfit {
            for r in o.refs.iter().take(2) {
                refs.push(r.path.clone());
            }
            let desc = o.description.as_deref().unwrap_or(&o.name);
            format!("Pakaian: {desc}. Gunakan foto outfit terlampir sebagai acuan.")
        } else {
            "Pakaian: kasual rapi netral sesuai lokasi.".to_string()
        };

        // 3. Product photos (up to 2)
        for p in product.photos.iter().take(2) {
            refs.push(p.path.clone());
        }

        // 4. Scene 1 approved keyframe for consistency on scene 2+ (PRD 10.4 #3 & #6)
        let mut consistency_note = String::new();
        if scene.idx > 1 {
            if let Some(s1_path) = scene1_approved_keyframe_path {
                refs.push(s1_path.to_string());
                if scene.outfit_id.is_none() {
                    consistency_note =
                        "\nCatatan konsistensi: pakaian dan penampilan sama persis seperti keyframe scene 1 terlampir."
                            .to_string();
                }
            }
        }

        let expected_filename = format!("scene_{:02}_keyframe", scene.idx);
        let negative_notes = character
            .negative_notes
            .as_deref()
            .filter(|s| !s.trim().is_empty())
            .unwrap_or("distorsi wajah");

        let prompt_text = format!(
            "{}{}",
            KEYFRAME_TEMPLATE
                .replace("{identity_prompt}", &character.identity_prompt)
                .replace("{outfit_block}", &outfit_block)
                .replace("{product_name}", &product.name)
                .replace("{visual_description}", &scene.visual_description)
                .replace("{setting}", project.setting.as_deref().unwrap_or("ruangan terang alami"))
                .replace(
                    "{camera_framing}",
                    scene.camera_motion.as_deref().unwrap_or("medium close-up"),
                )
                .replace("{negative_notes}", negative_notes)
                .replace("{expected_filename}", &expected_filename),
            consistency_note
        );

        PromptBundle {
            id: PromptBundleId::new(),
            scene_id: scene.id,
            kind: PromptKind::Keyframe,
            prompt_text,
            reference_paths: refs,
            expected_filename,
            created_at: Utc::now(),
        }
    }

    pub fn build_motion_bundle(
        &self,
        scene: &Scene,
        approved_keyframe_path: Option<&str>,
    ) -> PromptBundle {
        let mut refs = Vec::new();
        if let Some(kf) = approved_keyframe_path {
            refs.push(kf.to_string());
        }
        let expected_filename = format!("scene_{:02}_clip", scene.idx);
        let raw_cam = scene
            .camera_motion
            .as_deref()
            .unwrap_or("gerakan kamera perlahan mendekat");
        let action_cue = format!(
            "Karakter bergerak natural dengan ekspresi hidup dan gestur tangan halus sesuai konteks: {}",
            scene.visual_description
        );
        let prompt_text = MOTION_TEMPLATE
            .replace("{duration}", &format!("{:.0}", scene.duration_sec))
            .replace("{camera_motion}", raw_cam)
            .replace("{action}", &action_cue);

        PromptBundle {
            id: PromptBundleId::new(),
            scene_id: scene.id,
            kind: PromptKind::Motion,
            prompt_text,
            reference_paths: refs,
            expected_filename,
            created_at: Utc::now(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use domain::value::*;

    #[test]
    fn keyframe_prompt_includes_identity_verbatim_and_from_product_for_wearable() {
        let pb = PromptBuilder::new();
        let character = Character {
            id: CharacterId::new(),
            name: "Rina".into(),
            identity_prompt: "Wanita Indonesia 25 tahun, rambut sebahu hitam lurus".into(),
            negative_notes: Some("tanpa kacamata".into()),
            refs: vec![],
            created_at: Utc::now(),
        };
        let product = Product {
            id: ProductId::new(),
            name: "Kemeja Linen Sage".into(),
            category: Some("Fashion".into()),
            is_wearable: true,
            benefits: vec!["Bahan adem".into()],
            price: Some("Rp149.000".into()),
            cta: Some("Klik keranjang".into()),
            platform: Some("tiktok".into()),
            photos: vec![],
            created_at: Utc::now(),
        };
        let project = Project {
            id: ProjectId::new(),
            title: "Promo Kemeja".into(),
            character_id: character.id,
            product_id: product.id,
            outfit_id: None,
            template: ProjectTemplate::Showcase,
            target_duration_sec: 30,
            language: "id".into(),
            setting: Some("Kamar aesthetic".into()),
            status: ProjectStatus::Keyframes,
            style_preset: None,
            ai_label: true,
            is_favorite: false,
            created_at: Utc::now(),
            updated_at: Utc::now(),
        };
        let scene = Scene {
            id: SceneId::new(),
            project_id: project.id,
            idx: 2,
            narration: Some("Lihat bahannya adem banget".into()),
            on_screen_text: Some("Bahan Linen Adem".into()),
            visual_description: "Karakter memutar badan menunjukkan potongan kemeja".into(),
            camera_motion: Some("Medium shot".into()),
            outfit_id: None,
            duration_sec: 5.0,
            keyframe_status: SceneStatus::Pending,
            clip_status: SceneStatus::Pending,
            active_keyframe_id: None,
            active_clip_id: None,
            use_ken_burns_fallback: false,
        };

        let bundle = pb.build_keyframe_bundle(
            &project,
            &character,
            &product,
            None,
            &scene,
            Some("projects/p1/keyframes/scene_01_v1.png"),
        );

        assert!(bundle.prompt_text.contains(&character.identity_prompt));
        assert!(bundle.prompt_text.contains("persis seperti produk pada foto produk terlampir"));
        assert_eq!(bundle.expected_filename, "scene_02_keyframe");
        assert!(bundle.reference_paths.contains(&"projects/p1/keyframes/scene_01_v1.png".to_string()));
    }
}
