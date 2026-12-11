use crate::error::ApiError;
use crate::state::AppState;
use axum::extract::{Request, State};
use axum::http::header::{AUTHORIZATION, ORIGIN};
use axum::http::HeaderValue;
use axum::middleware::Next;
use axum::response::Response;
use uuid::Uuid;

pub async fn security_and_auth_middleware(
    State(state): State<AppState>,
    req: Request,
    next: Next,
) -> Result<Response, ApiError> {
    // Reject requests carrying browser Origin header to prevent local CSRF (PRD 7.8)
    if req.headers().contains_key(ORIGIN) {
        return Err(ApiError::forbidden("Header Origin tidak diizinkan"));
    }

    let path = req.uri().path();
    let is_health = path == "/api/v1/health" || path == "/health";

    if !is_health {
        let auth_header = req
            .headers()
            .get(AUTHORIZATION)
            .and_then(|v| v.to_str().ok());

        let expected = format!("Bearer {}", state.auth_token);
        if auth_header != Some(expected.as_str()) {
            return Err(ApiError::unauthorized("Token autentikasi tidak valid atau tidak ada"));
        }
    }

    let request_id = Uuid::now_v7().to_string();
    let mut response = next.run(req).await;
    if let Ok(hv) = HeaderValue::from_str(&request_id) {
        response.headers_mut().insert("x-request-id", hv);
    }
    Ok(response)
}
