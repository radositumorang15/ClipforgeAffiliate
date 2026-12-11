use crate::value::{ProductId, ProductPhotoId};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Product {
    pub id: ProductId,
    pub name: String,
    pub category: Option<String>,
    pub is_wearable: bool,
    pub benefits: Vec<String>,
    pub price: Option<String>,
    pub cta: Option<String>,
    pub platform: Option<String>,
    pub photos: Vec<ProductPhoto>,
    pub created_at: DateTime<Utc>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProductPhoto {
    pub id: ProductPhotoId,
    pub product_id: ProductId,
    pub path: String,
    pub sort_order: i32,
}
