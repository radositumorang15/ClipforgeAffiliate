use domain::DomainError;
use sqlx::sqlite::{SqliteConnectOptions, SqliteJournalMode, SqlitePoolOptions, SqliteSynchronous};
use sqlx::SqlitePool;
use std::path::Path;
use std::str::FromStr;
use std::time::Duration;

pub async fn init_pool(db_path: &Path) -> Result<SqlitePool, DomainError> {
    if let Some(parent) = db_path.parent() {
        std::fs::create_dir_all(parent)
            .map_err(|e| DomainError::Storage(format!("Gagal membuat folder DB: {e}")))?;
    }

    // Create automatic backup before migrations if DB already exists (PRD 7.14)
    if db_path.exists() {
        let bak_path = db_path.with_extension("db.bak");
        let _ = std::fs::copy(db_path, bak_path);
    }

    let url = format!("sqlite://{}", db_path.to_string_lossy());
    let options = SqliteConnectOptions::from_str(&url)
        .map_err(|e| DomainError::Internal(format!("URL SQLite tidak valid: {e}")))?
        .create_if_missing(true)
        .journal_mode(SqliteJournalMode::Wal)
        .synchronous(SqliteSynchronous::Normal)
        .foreign_keys(true)
        .busy_timeout(Duration::from_secs(5));

    let pool = SqlitePoolOptions::new()
        .max_connections(8)
        .connect_with(options)
        .await
        .map_err(|e| DomainError::Internal(format!("Gagal membuka SQLite: {e}")))?;

    sqlx::migrate!("../../migrations")
        .run(&pool)
        .await
        .map_err(|e| DomainError::Internal(format!("Gagal menjalankan migrasi: {e}")))?;

    Ok(pool)
}
