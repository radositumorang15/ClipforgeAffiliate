use async_trait::async_trait;
use domain::ports::*;
use domain::DomainError;
use reqwest::Client;
use serde_json::{json, Value};
use std::sync::Arc;

pub struct KeyringSecrets {
    service: String,
}

impl KeyringSecrets {
    pub fn new(service: impl Into<String>) -> Self {
        Self {
            service: service.into(),
        }
    }
}

impl SecretStore for KeyringSecrets {
    fn get_secret(&self, key: &str) -> Result<Option<String>, DomainError> {
        let entry = keyring::Entry::new(&self.service, key)
            .map_err(|e| DomainError::Internal(format!("Keyring error: {e}")))?;
        match entry.get_password() {
            Ok(val) => Ok(Some(val)),
            Err(keyring::Error::NoEntry) => Ok(None),
            Err(e) => Err(DomainError::Internal(format!("Gagal membaca secret: {e}"))),
        }
    }

    fn set_secret(&self, key: &str, value: &str) -> Result<(), DomainError> {
        let entry = keyring::Entry::new(&self.service, key)
            .map_err(|e| DomainError::Internal(format!("Keyring error: {e}")))?;
        entry
            .set_password(value)
            .map_err(|e| DomainError::Internal(format!("Gagal menyimpan secret: {e}")))
    }

    fn delete_secret(&self, key: &str) -> Result<(), DomainError> {
        let entry = keyring::Entry::new(&self.service, key)
            .map_err(|e| DomainError::Internal(format!("Keyring error: {e}")))?;
        match entry.delete_credential() {
            Ok(()) | Err(keyring::Error::NoEntry) => Ok(()),
            Err(e) => Err(DomainError::Internal(format!("Gagal menghapus secret: {e}"))),
        }
    }
}

pub struct GeminiTextClient {
    http: Client,
    secrets: Arc<dyn SecretStore>,
    settings: Arc<dyn SettingsRepository>,
}

impl GeminiTextClient {
    pub fn new(secrets: Arc<dyn SecretStore>, settings: Arc<dyn SettingsRepository>) -> Self {
        Self {
            http: Client::new(),
            secrets,
            settings,
        }
    }
}

#[async_trait]
impl ScriptProvider for GeminiTextClient {
    async fn generate_script(&self, req: ScriptRequest) -> Result<ScriptResponse, DomainError> {
        let api_key = self
            .secrets
            .get_secret("gemini_api_key")?
            .map(|k| k.trim().to_string())
            .filter(|k| !k.is_empty())
            .ok_or_else(|| {
                DomainError::DependencyUnavailable(
                    "API key Gemini belum diatur. Gunakan mode Manual atau isi API key di Pengaturan."
                        .into(),
                )
            })?;

        let configured_model = self
            .settings
            .get("gemini_model")
            .await?
            .map(|m| m.trim().trim_start_matches("models/").to_string())
            .filter(|m| !m.is_empty())
            .unwrap_or_else(|| "gemini-3.8-flash".to_string());

        // Match Clipforge config/models.toml free-tier chain
        let mut candidate_models: Vec<String> = vec![configured_model.clone()];
        for fallback in [
            "gemini-3.8-flash",
            "gemini-3.6-flash",
            "gemini-3.5-flash-lite",
            "gemini-3.1-flash-lite",
            "gemini-2.5-flash",
        ] {
            if !candidate_models.iter().any(|m| m == fallback) {
                candidate_models.push(fallback.to_string());
            }
        }

        let body = json!({
            "contents": [{ "role": "user", "parts": [{ "text": req.prompt }] }],
            "generationConfig": { "responseMimeType": "application/json" }
        });

        // 1. Always try Google AI Studio (generativelanguage.googleapis.com) FIRST using x-goog-api-key header
        //    (works for BOTH AIza... and new AQ.... Google AI Studio free-tier keys!).
        let mut last_err = String::new();
        let mut ok_payload: Option<Value> = None;
        let mut saw_404 = false;

        for model in &candidate_models {
            let url = format!(
                "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
            );
            let resp = self
                .http
                .post(&url)
                .header("x-goog-api-key", &api_key)
                .json(&body)
                .send()
                .await
                .map_err(|e| {
                    DomainError::DependencyUnavailable(format!("Gagal menghubungi Gemini: {e}"))
                })?;

            let status = resp.status();
            if status.is_success() {
                let payload: Value = resp
                    .json()
                    .await
                    .map_err(|e| DomainError::Internal(format!("Respons Gemini tidak valid: {e}")))?;
                ok_payload = Some(payload);
                break;
            }

            let err_body = resp.text().await.unwrap_or_default();
            let err_msg = serde_json::from_str::<Value>(&err_body)
                .ok()
                .and_then(|v| v["error"]["message"].as_str().map(|s| s.to_string()))
                .unwrap_or_else(|| err_body.chars().take(180).collect());
            last_err = format!("Gemini API ({model}) status {status}: {err_msg}");

            if status.as_u16() == 404 {
                saw_404 = true;
            } else {
                break;
            }
        }

        // 2. If all default model names returned 404 on AI Studio, query /v1beta/models to auto-discover
        //    an active flash model for this key!
        if ok_payload.is_none() && saw_404 {
            if let Ok(list_resp) = self
                .http
                .get("https://generativelanguage.googleapis.com/v1beta/models")
                .header("x-goog-api-key", &api_key)
                .send()
                .await
            {
                if list_resp.status().is_success() {
                    if let Ok(list_json) = list_resp.json::<Value>().await {
                        if let Some(arr) = list_json["models"].as_array() {
                            let discovered = arr.iter().find_map(|m| {
                                let name = m["name"].as_str()?;
                                let methods = m["supportedGenerationMethods"].as_array()?;
                                let can_gen = methods
                                    .iter()
                                    .any(|x| x.as_str() == Some("generateContent"));
                                if can_gen && name.contains("gemini") && name.contains("flash") {
                                    Some(name.trim_start_matches("models/").to_string())
                                } else {
                                    None
                                }
                            });
                            if let Some(model) = discovered {
                                let url = format!(
                                    "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
                                );
                                if let Ok(resp) = self
                                    .http
                                    .post(&url)
                                    .header("x-goog-api-key", &api_key)
                                    .json(&body)
                                    .send()
                                    .await
                                {
                                    if resp.status().is_success() {
                                        if let Ok(payload) = resp.json::<Value>().await {
                                            let _ = self.settings.set("gemini_model", &model).await;
                                            ok_payload = Some(payload);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // 3. Last fallback: Vertex AI Express Mode (only if key starts with AQ. and AI Studio failed)
        if ok_payload.is_none() && api_key.starts_with("AQ.") {
            let url = format!(
                "https://aiplatform.googleapis.com/v1/publishers/google/models/{configured_model}:generateContent?key={api_key}"
            );
            if let Ok(resp) = self.http.post(&url).json(&body).send().await {
                if resp.status().is_success() {
                    if let Ok(payload) = resp.json::<Value>().await {
                        ok_payload = Some(payload);
                    }
                }
            }
        }

        let payload = ok_payload.ok_or(DomainError::DependencyUnavailable(last_err))?;

        let text = payload["candidates"][0]["content"]["parts"][0]["text"]
            .as_str()
            .ok_or_else(|| DomainError::Internal("Respons Gemini kosong".into()))?;

        let parsed: ScriptResponse = serde_json::from_str(text)
            .map_err(|e| DomainError::validation(format!("JSON script dari Gemini tidak valid: {e}")))?;

        Ok(parsed)
    }
}

/// Tests the currently configured Gemini API key & model against Google AI Studio.
pub async fn test_gemini_connection(
    secrets: &dyn SecretStore,
    settings: &dyn SettingsRepository,
) -> Value {
    let api_key = match secrets.get_secret("gemini_api_key") {
        Ok(Some(k)) if !k.trim().is_empty() => k.trim().to_string(),
        _ => {
            return json!({
                "status": "error",
                "error": "API key Gemini belum diatur. Simpan API key terlebih dahulu."
            });
        }
    };

    let configured_model = settings
        .get("gemini_model")
        .await
        .ok()
        .flatten()
        .map(|m| m.trim().trim_start_matches("models/").to_string())
        .filter(|m| !m.is_empty())
        .unwrap_or_else(|| "gemini-3.8-flash".to_string());

    let client = Client::builder()
        .timeout(std::time::Duration::from_secs(20))
        .build()
        .unwrap_or_else(|_| Client::new());

    let url = format!(
        "https://generativelanguage.googleapis.com/v1beta/models/{configured_model}:generateContent"
    );
    let body = json!({
        "contents": [{ "role": "user", "parts": [{ "text": "Balas singkat: OK" }] }],
        "generationConfig": { "maxOutputTokens": 16 }
    });

    match client
        .post(&url)
        .header("x-goog-api-key", &api_key)
        .json(&body)
        .send()
        .await
    {
        Ok(resp) if resp.status().is_success() => json!({
            "status": "connected",
            "model": configured_model,
            "message": format!("Koneksi berhasil! Model aktif: {configured_model}")
        }),
        Ok(resp) => {
            let status = resp.status();
            let err_body = resp.text().await.unwrap_or_default();
            let msg = serde_json::from_str::<Value>(&err_body)
                .ok()
                .and_then(|v| v["error"]["message"].as_str().map(|s| s.to_string()))
                .unwrap_or_else(|| err_body.chars().take(180).collect());
            json!({
                "status": "error",
                "model": configured_model,
                "error": format!("Status {status}: {msg}")
            })
        }
        Err(e) => json!({
            "status": "error",
            "error": format!("Gagal menghubungi Gemini: {e}")
        }),
    }
}

pub struct ManualGeminiProvider;

#[async_trait]
impl ImageProvider for ManualGeminiProvider {
    async fn request_keyframe(&self, req: KeyframeRequest) -> Result<ProviderOutcome, DomainError> {
        Ok(ProviderOutcome::AwaitingManual(req.bundle))
    }
}

#[async_trait]
impl VideoProvider for ManualGeminiProvider {
    async fn request_clip(&self, req: ClipRequest) -> Result<ProviderOutcome, DomainError> {
        Ok(ProviderOutcome::AwaitingManual(req.bundle))
    }
}

pub struct LocalTtsProvider {
    storage: Arc<dyn Storage>,
    settings: Arc<dyn SettingsRepository>,
}

impl LocalTtsProvider {
    pub fn new(storage: Arc<dyn Storage>, settings: Arc<dyn SettingsRepository>) -> Self {
        Self { storage, settings }
    }
}

#[async_trait]
impl TtsProvider for LocalTtsProvider {
    async fn synthesize(&self, req: TtsRequest) -> Result<AudioAssetResult, DomainError> {
        let text = req.text.trim();
        let safe_text = if text.is_empty() {
            "Halo, ini video affiliate produk pilihan."
        } else {
            text
        };

        let words = safe_text.split_whitespace().count().max(1) as f64;
        let speed = (req.speed as f64).clamp(0.5, 2.0);
        let est_duration = (words / (2.5 * speed)).max(1.0);

        let voice = self
            .settings
            .get("tts_voice")
            .await
            .ok()
            .flatten()
            .filter(|v| !v.trim().is_empty())
            .unwrap_or_else(|| "id-ID-GadisNeural".to_string());

        let rate_pct = ((speed - 1.0) * 100.0).round() as i32;
        let rate_arg = if rate_pct >= 0 {
            format!("+{rate_pct}%")
        } else {
            format!("{rate_pct}%")
        };

        // 1. Try edge-tts (Indonesian Neural voice: id-ID-GadisNeural / id-ID-ArdiNeural)
        let mp3_rel = if req.output_relative_path.ends_with(".wav") {
            req.output_relative_path.replace(".wav", ".mp3")
        } else {
            req.output_relative_path.clone()
        };
        let mp3_abs = self.storage.resolve_safe(&mp3_rel)?;
        if let Some(parent) = mp3_abs.parent() {
            let _ = tokio::fs::create_dir_all(parent).await;
        }

        // 1a. Try Python edge_tts.Communicate with WordBoundary for exact per-word karaoke timestamps!
        let py_script = r#"
import asyncio, json, sys, edge_tts
async def main():
    text, voice, rate, out_path = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
    comm = edge_tts.Communicate(text, voice, rate=rate, boundary="WordBoundary")
    words = []
    with open(out_path, "wb") as f:
        async for ch in comm.stream():
            t = ch.get("type")
            if t == "audio":
                f.write(ch["data"])
            elif t == "WordBoundary":
                start = ch["offset"] / 1e7
                dur = ch["duration"] / 1e7
                words.append({"text": ch["text"], "start_sec": round(start, 4), "end_sec": round(start + dur, 4)})
    sys.stdout.write(json.dumps(words, ensure_ascii=False))
asyncio.run(main())
"#;

        let py_future = tokio::process::Command::new("python")
            .args(["-c", py_script, safe_text, &voice, &rate_arg])
            .arg(&mp3_abs)
            .stdout(std::process::Stdio::piped())
            .stderr(std::process::Stdio::null())
            .kill_on_drop(true)
            .output();

        if let Ok(Ok(out)) =
            tokio::time::timeout(std::time::Duration::from_secs(20), py_future).await
        {
            if out.status.success() && mp3_abs.exists() {
                let words_vec: Vec<WordTiming> =
                    serde_json::from_slice(&out.stdout).unwrap_or_default();
                let real_dur = words_vec
                    .last()
                    .map(|w| w.end_sec + 0.14)
                    .unwrap_or(est_duration);
                tracing::info!(
                    "TTS berhasil via edge_tts WordBoundary ({voice}, {} kata) -> {mp3_rel}",
                    words_vec.len()
                );
                return Ok(AudioAssetResult {
                    relative_path: mp3_rel,
                    duration_sec: real_dur,
                    words: words_vec,
                });
            }
        }

        // 1b. Fallback CLI edge-tts (without WordBoundary JSON)
        let edge_future = tokio::process::Command::new("edge-tts")
            .args([
                "--voice",
                &voice,
                &format!("--rate={rate_arg}"),
                "--text",
                safe_text,
                "--write-media",
            ])
            .arg(&mp3_abs)
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .kill_on_drop(true)
            .status();

        if let Ok(Ok(st)) =
            tokio::time::timeout(std::time::Duration::from_secs(20), edge_future).await
        {
            if st.success() && mp3_abs.exists() {
                tracing::info!("TTS berhasil menggunakan edge-tts CLI ({voice}) -> {mp3_rel}");
                return Ok(AudioAssetResult {
                    relative_path: mp3_rel,
                    duration_sec: est_duration,
                    words: Vec::new(),
                });
            }
        }

        // 2. Fallback: Windows SAPI System.Speech.Synthesis (offline, max 15s timeout)
        let wav_abs = self.storage.resolve_safe(&req.output_relative_path)?;
        if let Some(parent) = wav_abs.parent() {
            let _ = tokio::fs::create_dir_all(parent).await;
        }
        let escaped_text = safe_text.replace('\'', "''");
        let escaped_path = wav_abs.to_string_lossy().replace('\'', "''");
        let ps_script = format!(
            "Add-Type -AssemblyName System.Speech; $s = New-Object System.Speech.Synthesis.SpeechSynthesizer; $s.SetOutputToWaveFile('{escaped_path}'); $s.Speak('{escaped_text}'); $s.Dispose();"
        );
        let sapi_future = tokio::process::Command::new("powershell")
            .args(["-NoProfile", "-Command", &ps_script])
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .kill_on_drop(true)
            .status();

        if let Ok(Ok(st)) =
            tokio::time::timeout(std::time::Duration::from_secs(15), sapi_future).await
        {
            if st.success() && wav_abs.exists() {
                tracing::info!("TTS fallback menggunakan Windows SAPI -> {}", req.output_relative_path);
                return Ok(AudioAssetResult {
                    relative_path: req.output_relative_path,
                    duration_sec: est_duration,
                    words: Vec::new(),
                });
            }
        }

        // 3. Final fallback: valid silent WAV
        let sample_rate = 16000u32;
        let num_samples = (est_duration * sample_rate as f64) as u32;
        let data_size = num_samples * 2;
        let file_size = 36 + data_size;

        let mut wav = Vec::with_capacity((44 + data_size) as usize);
        wav.extend_from_slice(b"RIFF");
        wav.extend_from_slice(&file_size.to_le_bytes());
        wav.extend_from_slice(b"WAVEfmt ");
        wav.extend_from_slice(&16u32.to_le_bytes());
        wav.extend_from_slice(&1u16.to_le_bytes());
        wav.extend_from_slice(&1u16.to_le_bytes());
        wav.extend_from_slice(&sample_rate.to_le_bytes());
        wav.extend_from_slice(&(sample_rate * 2).to_le_bytes());
        wav.extend_from_slice(&2u16.to_le_bytes());
        wav.extend_from_slice(&16u16.to_le_bytes());
        wav.extend_from_slice(b"data");
        wav.extend_from_slice(&data_size.to_le_bytes());
        wav.resize((44 + data_size) as usize, 0);

        let stored = self.storage.write_bytes(&req.output_relative_path, &wav).await?;
        Ok(AudioAssetResult {
            relative_path: stored,
            duration_sec: est_duration,
            words: Vec::new(),
        })
    }
}
