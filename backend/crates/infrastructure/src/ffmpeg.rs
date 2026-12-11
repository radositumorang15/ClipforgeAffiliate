use async_trait::async_trait;
use domain::ports::{MediaMetadata, MediaProcessor, RenderPlan, Storage};
use domain::DomainError;
use serde::Deserialize;
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::sync::Arc;
use tokio::io::{AsyncBufReadExt, BufReader};
use tokio::process::Command;
use tokio::sync::RwLock;

pub struct FfmpegMediaProcessor {
    ffmpeg_bin: RwLock<String>,
    ffprobe_bin: RwLock<String>,
    storage: Arc<dyn Storage>,
}

impl FfmpegMediaProcessor {
    pub fn new(ffmpeg_bin: String, ffprobe_bin: String, storage: Arc<dyn Storage>) -> Self {
        Self {
            ffmpeg_bin: RwLock::new(ffmpeg_bin),
            ffprobe_bin: RwLock::new(ffprobe_bin),
            storage,
        }
    }

    pub async fn set_ffmpeg_path(&self, path: String) {
        let probe = if path.to_lowercase().ends_with("ffmpeg.exe") {
            path[..path.len() - "ffmpeg.exe".len()].to_string() + "ffprobe.exe"
        } else if path.ends_with("ffmpeg") {
            path[..path.len() - "ffmpeg".len()].to_string() + "ffprobe"
        } else {
            "ffprobe".to_string()
        };
        *self.ffmpeg_bin.write().await = path;
        *self.ffprobe_bin.write().await = probe;
    }
}

#[derive(Deserialize)]
struct FfprobeOutput {
    streams: Option<Vec<FfprobeStream>>,
    format: Option<FfprobeFormat>,
}

#[derive(Deserialize)]
struct FfprobeStream {
    width: Option<i32>,
    height: Option<i32>,
    codec_name: Option<String>,
}

#[derive(Deserialize)]
struct FfprobeFormat {
    duration: Option<String>,
}

#[async_trait]
impl MediaProcessor for FfmpegMediaProcessor {
    async fn check_available(&self) -> Result<String, DomainError> {
        let bin = self.ffmpeg_bin.read().await.clone();
        let output = Command::new(&bin)
            .arg("-version")
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .kill_on_drop(true)
            .output()
            .await
            .map_err(|e| DomainError::DependencyUnavailable(format!("FFmpeg tidak ditemukan ({bin}): {e}")))?;

        if !output.status.success() {
            return Err(DomainError::DependencyUnavailable("FFmpeg gagal dijalankan".into()));
        }
        let first_line = String::from_utf8_lossy(&output.stdout)
            .lines()
            .next()
            .unwrap_or("ffmpeg")
            .to_string();
        Ok(first_line)
    }

    async fn probe(&self, path: &Path) -> Result<MediaMetadata, DomainError> {
        // Fast path for images using `image` crate
        if let Some(ext) = path.extension().and_then(|e| e.to_str()) {
            let ext_lower = ext.to_ascii_lowercase();
            if matches!(ext_lower.as_str(), "png" | "jpg" | "jpeg" | "webp") {
                if let Ok((w, h)) = image::image_dimensions(path) {
                    return Ok(MediaMetadata {
                        width: Some(w as i32),
                        height: Some(h as i32),
                        duration_sec: None,
                        codec: Some(ext_lower),
                    });
                }
            }
        }

        let probe_bin = self.ffprobe_bin.read().await.clone();
        let output = Command::new(&probe_bin)
            .args([
                "-v",
                "quiet",
                "-print_format",
                "json",
                "-show_format",
                "-show_streams",
            ])
            .arg(path)
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .kill_on_drop(true)
            .output()
            .await
            .map_err(|e| DomainError::DependencyUnavailable(format!("ffprobe gagal: {e}")))?;

        if !output.status.success() {
            return Err(DomainError::validation("File media tidak valid atau rusak"));
        }

        let parsed: FfprobeOutput = serde_json::from_slice(&output.stdout)
            .map_err(|e| DomainError::Internal(format!("Gagal membaca keluaran ffprobe: {e}")))?;

        let stream = parsed.streams.and_then(|s| s.into_iter().next());
        let duration = parsed
            .format
            .and_then(|f| f.duration)
            .and_then(|d| d.parse::<f64>().ok());

        Ok(MediaMetadata {
            width: stream.as_ref().and_then(|s| s.width),
            height: stream.as_ref().and_then(|s| s.height),
            duration_sec: duration,
            codec: stream.and_then(|s| s.codec_name),
        })
    }

    async fn render(
        &self,
        plan: &RenderPlan,
        progress_cb: Box<dyn Fn(f64) + Send + Sync>,
    ) -> Result<String, DomainError> {
        let ffmpeg = self.ffmpeg_bin.read().await.clone();
        let tmp_dir = self
            .storage
            .data_dir()
            .join("tmp")
            .join(format!("render_{}", uuid::Uuid::now_v7()));
        tokio::fs::create_dir_all(&tmp_dir)
            .await
            .map_err(|e| DomainError::Storage(e.to_string()))?;

        let mut normalized_files: Vec<PathBuf> = Vec::with_capacity(plan.segments.len());
        let total_segments = plan.segments.len().max(1) as f64;

        // Stage 1: Normalize each segment to target resolution & fps (PRD 7.6 & 11)
        for (i, seg) in plan.segments.iter().enumerate() {
            let input_abs = self.storage.resolve_safe(&seg.input_path)?;
            let seg_out = tmp_dir.join(format!("seg_{i:03}.mp4"));

            let mut cmd = Command::new(&ffmpeg);
            cmd.arg("-y");

            if seg.is_image_fallback {
                // Ken Burns slow zoom effect on still keyframe
                let frames = (seg.duration_sec * (plan.fps as f64)).round().max(30.0) as i32;
                let vf = format!(
                    "scale={w}:{h}:force_original_aspect_ratio=increase,crop={w}:{h},zoompan=z='min(zoom+0.0012,1.15)':d={frames}:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s={w}x{h}:fps={fps},format=yuv420p",
                    w = plan.width,
                    h = plan.height,
                    fps = plan.fps
                );
                cmd.args(["-loop", "1", "-i"])
                    .arg(&input_abs)
                    .args(["-t", &format!("{:.3}", seg.duration_sec)])
                    .args(["-vf", &vf, "-an", "-c:v", "libx264", "-preset", "veryfast", "-crf", "22"])
                    .arg(&seg_out);
            } else {
                let vf = format!(
                    "scale={w}:{h}:force_original_aspect_ratio=decrease,pad={w}:{h}:(ow-iw)/2:(oh-ih)/2:color=#191719,fps={fps},format=yuv420p",
                    w = plan.width,
                    h = plan.height,
                    fps = plan.fps
                );
                cmd.arg("-i")
                    .arg(&input_abs)
                    .args(["-t", &format!("{:.3}", seg.duration_sec)])
                    .args(["-vf", &vf, "-an", "-c:v", "libx264", "-preset", "veryfast", "-crf", "22"])
                    .arg(&seg_out);
            }

            let status = cmd
                .stdout(Stdio::null())
                .stderr(Stdio::piped())
                .kill_on_drop(true)
                .status()
                .await
                .map_err(|e| DomainError::DependencyUnavailable(format!("FFmpeg gagal: {e}")))?;

            if !status.success() {
                return Err(DomainError::Internal(format!(
                    "FFmpeg gagal menormalisasi scene {}",
                    seg.scene_idx
                )));
            }
            normalized_files.push(seg_out);
            progress_cb(((i + 1) as f64 / total_segments) * 0.55);
        }

        // Stage 2: Write concat list
        let concat_list = tmp_dir.join("concat.txt");
        let list_content = normalized_files
            .iter()
            .map(|p| format!("file '{}'", p.to_string_lossy().replace('\'', "'\\''")))
            .collect::<Vec<_>>()
            .join("\n");
        tokio::fs::write(&concat_list, list_content)
            .await
            .map_err(|e| DomainError::Storage(e.to_string()))?;

        // Stage 3: Final concat + audio mix + ASS burn + encode
        let output_abs = self.storage.resolve_safe(&plan.output_path)?;
        if let Some(parent) = output_abs.parent() {
            tokio::fs::create_dir_all(parent)
                .await
                .map_err(|e| DomainError::Storage(e.to_string()))?;
        }
        let temp_output = output_abs.with_extension("tmp.mp4");

        let mut final_cmd = Command::new(&ffmpeg);
        final_cmd
            .args(["-y", "-f", "concat", "-safe", "0", "-i"])
            .arg(&concat_list);

        let mut audio_inputs = 0usize;
        if let Some(ref vo) = plan.voiceover_path {
            if let Ok(vo_abs) = self.storage.resolve_safe(vo) {
                if vo_abs.exists() {
                    final_cmd.arg("-i").arg(vo_abs);
                    audio_inputs += 1;
                }
            }
        }
        if let Some(ref mus) = plan.music_path {
            if let Ok(mus_abs) = self.storage.resolve_safe(mus) {
                if mus_abs.exists() {
                    final_cmd.arg("-i").arg(mus_abs);
                    audio_inputs += 1;
                }
            }
        }

        if let Some(ref ass_rel) = plan.subtitle_ass_path {
            if let Ok(ass_abs) = self.storage.resolve_safe(ass_rel) {
                if ass_abs.exists() {
                    let escaped = ass_abs
                        .to_string_lossy()
                        .replace('\\', "/")
                        .replace(':', "\\:");
                    final_cmd.args(["-vf", &format!("ass='{escaped}'")]);
                }
            }
        }

        if audio_inputs == 2 {
            final_cmd.args([
                "-filter_complex",
                &format!(
                    "[1:a]volume=1.0[vo];[2:a]volume={:.2}[bg];[vo][bg]amix=inputs=2:duration=first[aout]",
                    plan.music_volume
                ),
                "-map",
                "0:v",
                "-map",
                "[aout]",
                "-c:a",
                "aac",
                "-b:a",
                "128k",
            ]);
        } else if audio_inputs == 1 {
            final_cmd.args(["-map", "0:v", "-map", "1:a", "-c:a", "aac", "-b:a", "128k", "-shortest"]);
        } else {
            final_cmd.args(["-map", "0:v", "-an"]);
        }

        let encoder = if plan.use_nvenc { "h264_nvenc" } else { "libx264" };
        final_cmd
            .args([
                "-c:v",
                encoder,
                "-preset",
                "veryfast",
                "-crf",
                &plan.crf.to_string(),
                "-movflags",
                "+faststart",
                "-progress",
                "pipe:1",
                "-nostats",
            ])
            .arg(&temp_output)
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .kill_on_drop(true);

        let mut child = final_cmd
            .spawn()
            .map_err(|e| DomainError::DependencyUnavailable(format!("FFmpeg render gagal: {e}")))?;

        if let Some(stdout) = child.stdout.take() {
            let mut reader = BufReader::new(stdout).lines();
            let total_us = (plan.total_duration_sec * 1_000_000.0).max(1.0);
            while let Ok(Some(line)) = reader.next_line().await {
                if let Some(val) = line.strip_prefix("out_time_us=") {
                    if let Ok(us) = val.trim().parse::<f64>() {
                        let frac = (us / total_us).clamp(0.0, 1.0);
                        progress_cb(0.55 + frac * 0.43);
                    }
                }
            }
        }

        let status = child
            .wait()
            .await
            .map_err(|e| DomainError::Internal(e.to_string()))?;

        if !status.success() {
            return Err(DomainError::Internal("Proses render FFmpeg gagal".into()));
        }

        tokio::fs::rename(&temp_output, &output_abs)
            .await
            .map_err(|e| DomainError::Storage(e.to_string()))?;

        let _ = tokio::fs::remove_dir_all(&tmp_dir).await;
        progress_cb(1.0);
        Ok(plan.output_path.clone())
    }
}
