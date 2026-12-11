mod bootstrap;
mod error;
mod middleware;
mod routes;
mod state;

use anyhow::Context;
use rand::RngCore;
use std::path::PathBuf;
use tokio::io::AsyncReadExt;
use tokio::net::TcpListener;
use tokio_util::sync::CancellationToken;
use tracing::info;
use tracing_subscriber::layer::SubscriberExt;
use tracing_subscriber::util::SubscriberInitExt;

fn default_app_dir() -> PathBuf {
    if let Ok(custom) = std::env::var("AFFILIATECLIP_DATA_DIR") {
        return PathBuf::from(custom);
    }
    if let Ok(local_app_data) = std::env::var("LOCALAPPDATA") {
        return PathBuf::from(local_app_data).join("AffiliateClip");
    }
    std::env::current_dir()
        .unwrap_or_else(|_| PathBuf::from("."))
        .join(".affiliateclip_data")
}

fn generate_token() -> String {
    let mut bytes = [0u8; 32];
    rand::rng().fill_bytes(&mut bytes);
    hex::encode(bytes)
}

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let args: Vec<String> = std::env::args().collect();
    let sidecar_mode = args.iter().any(|a| a == "--sidecar");
    let port: u16 = std::env::var("AFFILIATECLIP_PORT")
        .ok()
        .and_then(|p| p.parse().ok())
        .unwrap_or(0);
    let token = std::env::var("AFFILIATECLIP_TOKEN")
        .ok()
        .filter(|t| !t.trim().is_empty())
        .unwrap_or_else(generate_token);

    let app_dir = default_app_dir();
    let logs_dir = app_dir.join("logs");
    std::fs::create_dir_all(&logs_dir)?;

    let file_appender = tracing_appender::rolling::daily(&logs_dir, "backend.log");
    let (non_blocking, _guard) = tracing_appender::non_blocking(file_appender);

    tracing_subscriber::registry()
        .with(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| "info,sqlx=warn".into()),
        )
        .with(tracing_subscriber::fmt::layer().with_writer(non_blocking).with_ansi(false))
        .with(tracing_subscriber::fmt::layer().with_writer(std::io::stderr))
        .init();

    let shutdown = CancellationToken::new();
    let state = bootstrap::build_state(app_dir, token.clone(), shutdown.clone()).await?;
    let router = routes::build_router(state);

    let addr = format!("127.0.0.1:{port}");
    let listener = TcpListener::bind(&addr)
        .await
        .with_context(|| format!("Gagal bind ke {addr}"))?;
    let local_port = listener.local_addr()?.port();

    // Sidecar handshake on stdout (PRD 7.8)
    let ready_line = serde_json::json!({
        "event": "ready",
        "port": local_port,
        "token": token,
        "api_version": "1",
    });
    println!("{ready_line}");

    info!("AffiliateClip backend berjalan di 127.0.0.1:{local_port}");

    // In sidecar mode, exit automatically when parent Flutter app closes stdin (prevents orphan process)
    let shutdown_stdin = shutdown.clone();
    if sidecar_mode {
        tokio::spawn(async move {
            let mut stdin = tokio::io::stdin();
            let mut buf = [0u8; 32];
            loop {
                match stdin.read(&mut buf).await {
                    Ok(0) | Err(_) => {
                        info!("Stdin ditutup oleh proses induk, mematikan backend...");
                        shutdown_stdin.cancel();
                        break;
                    }
                    Ok(_) => {}
                }
            }
        });
    }

    let shutdown_sig = shutdown.clone();
    tokio::spawn(async move {
        let _ = tokio::signal::ctrl_c().await;
        shutdown_sig.cancel();
    });

    axum::serve(listener, router)
        .with_graceful_shutdown(async move {
            shutdown.cancelled().await;
        })
        .await?;

    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::body::Body;
    use axum::http::{Request, StatusCode};
    use tower::ServiceExt;

    #[tokio::test]
    async fn health_auth_and_origin_guards_work() {
        let tmp = tempfile::tempdir().unwrap();
        let token = "test-secret-token".to_string();
        let shutdown = CancellationToken::new();
        let state = bootstrap::build_state(tmp.path().to_path_buf(), token.clone(), shutdown.clone())
            .await
            .unwrap();
        let app = routes::build_router(state);

        // 1. Health works without token
        let res = app
            .clone()
            .oneshot(Request::builder().uri("/api/v1/health").body(Body::empty()).unwrap())
            .await
            .unwrap();
        assert_eq!(res.status(), StatusCode::OK);
        assert!(res.headers().contains_key("x-request-id"));

        // 2. Protected route without token -> 401
        let res = app
            .clone()
            .oneshot(Request::builder().uri("/api/v1/projects").body(Body::empty()).unwrap())
            .await
            .unwrap();
        assert_eq!(res.status(), StatusCode::UNAUTHORIZED);

        // 3. Request with Origin header -> 403
        let res = app
            .clone()
            .oneshot(
                Request::builder()
                    .uri("/api/v1/projects")
                    .header("authorization", format!("Bearer {token}"))
                    .header("origin", "https://evil.example")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(res.status(), StatusCode::FORBIDDEN);

        // 4. Protected route with valid token -> 200
        let res = app
            .clone()
            .oneshot(
                Request::builder()
                    .uri("/api/v1/projects")
                    .header("authorization", format!("Bearer {token}"))
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(res.status(), StatusCode::OK);

        shutdown.cancel();
    }
}
