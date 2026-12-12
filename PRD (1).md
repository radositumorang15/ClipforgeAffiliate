# PRD — AffiliateClip (nama sementara)

App untuk membuat video affiliate pendek (9:16) dengan karakter AI yang konsisten, tanpa API berbayar. App mengurus semua persiapan dan perakitan; generate gambar/video dilakukan di Gemini biasa (semi-otomatis).

- **Versi**: 0.3 (draft, menambah arsitektur lengkap: Flutter Clean Architecture + Riverpod 3 + go_router 18, Rust hexagonal)
- **Tanggal**: 11 Desember 2026
- **Platform**: Flutter desktop (Windows) + backend Rust lokal
- **Pemilik**: Rado

---

## 1. Latar Belakang & Masalah

Membuat video affiliate dengan karakter yang sama di setiap video (gaya "creator" di Reels/Shopee Video/TikTok) memakan waktu: menulis script, membuat prompt konsisten, generate gambar dan klip, lalu mengedit teks, suara, dan subtitle.

Kendala saat ini:
- Langganan Gemini Pro **tidak** termasuk API. Generate gambar dan video lewat API tidak tersedia di free tier, dan berbayar per gambar/detik.
- Claude free tidak bisa dipanggil dari app.
- Karakter sering berubah wajah kalau memakai text-to-video langsung.

## 2. Tujuan

1. Membuat 1 video affiliate 15–45 detik dari input produk dengan waktu kerja manual **< 20 menit**.
2. Karakter konsisten di semua video (character sheet + prompt baku + keyframe sebagai start frame).
3. **Biaya API Rp0** pada mode default (Gemini web + Gemini API free tier hanya untuk teks, bila tersedia).
4. Arsitektur siap upgrade ke API berbayar tanpa menulis ulang (provider trait).

## 3. Non-Goals (v1)

- Bot yang mengendalikan halaman Gemini (melanggar ketentuan layanan, rapuh, berisiko akun diblokir).
- Lip-sync / karakter berbicara dengan mulut sinkron.
- Upload otomatis ke TikTok/Instagram/Shopee.
- Multi-user, login, cloud storage.
- Versi mobile.

## 4. Pengguna & Skenario

**Pengguna utama**: satu orang (pemilik app), affiliate/seller yang membuat konten produk secara rutin.

**Skenario inti**: pengguna punya produk (misalnya tas ransel). Ia memasukkan foto dan keunggulan produk, memilih karakter dan gaya video, lalu app menghasilkan script dan prompt per scene. Pengguna menjalankan prompt di Gemini, hasilnya otomatis masuk ke app, dan app merakit video final.

## 5. Alur Kerja (User Flow)

```
[1] Buat Karakter (sekali)
      ↓
[2] Buat Produk (foto, nama, keunggulan, harga, CTA)
      ↓
[3] Buat Proyek Video (pilih karakter + outfit + produk + template gaya + durasi)
      ↓
[4] Generate Script (Gemini API teks / mode manual) → daftar scene
      ↓
[5] Tahap Keyframe: untuk tiap scene → copy prompt + referensi → Gemini → download
      ↓  (folder watcher mengimpor otomatis)
[6] Review keyframe (approve / regenerate per scene)
      ↓
[7] Tahap Klip: untuk tiap scene → copy prompt gerakan + keyframe → Gemini/Flow → download
      ↓  (folder watcher mengimpor otomatis)
[8] Voiceover (TTS atau import) + subtitle + overlay teks
      ↓
[9] Render final (FFmpeg) → preview → export MP4 9:16
```

Aturan: **keyframe diselesaikan dulu** untuk semua scene sebelum membuat klip video. Gambar murah dan cepat diulang, jatah video terbatas.

## 6. Fitur

### 6.1 Karakter (P0)
- Nama, deskripsi baku (wajah, rambut, bentuk tubuh, usia visual), 3–8 foto referensi (character sheet).
- **Identitas dipisahkan dari pakaian**: `identity_prompt` tidak boleh menyebut baju. Foto referensi sebaiknya berbaju polos netral agar baju referensi tidak "bocor" ke hasil.
- Field `identity_prompt`: kalimat baku yang disisipkan ke semua prompt agar konsisten.
- Field `negative_notes`: hal yang harus dihindari ("tanpa kacamata tambahan", "tidak ada teks di gambar").
- Satu karakter dipakai banyak proyek.

### 6.1b Outfit & Lemari (P0)
Baju karakter berganti-ganti antar video, jadi outfit adalah entitas sendiri, terpisah dari karakter.
- **Lemari** di halaman karakter: kumpulan outfit (nama, deskripsi teks, 1–3 foto referensi).
- Dua jenis outfit:
  - `wardrobe`: dipilih dari lemari (untuk produk non-pakaian seperti tas, aksesori).
  - `from_product`: baju diambil dari foto produk itu sendiri (untuk produk pakaian). Prompt mewajibkan motif, warna, dan potongan sama persis dengan foto produk.
- Outfit dipilih per proyek (default), dan dapat di-override per scene (misalnya video showcase yang menampilkan beberapa varian baju).
- Dalam satu video, outfit **tetap sama** antar scene kecuali di-override. Keyframe scene 1 yang sudah di-approve ikut dikirim sebagai referensi untuk scene berikutnya.
- Jika produk bertanda `is_wearable`, app otomatis mengusulkan outfit `from_product` dan menyembunyikan pilihan lemari.

### 6.2 Produk (P0)
- Nama, kategori, 1–5 foto produk (pastikan sudut berbeda), keunggulan (daftar), harga (opsional), CTA, platform tujuan.
- Field `claims_allowed`: hanya klaim yang pengguna isi sendiri yang boleh muncul di script.
- Field `is_wearable`: menandai produk pakaian, yang menentukan sumber outfit (lihat 6.1b).

### 6.3 Proyek & Template Gaya (P0)
Template awal:
| Template | Struktur |
|---|---|
| Problem–Solution | Hook masalah → solusi → fitur → CTA |
| Unboxing/Showcase | Hook → tunjukkan produk → detail → CTA |
| Review singkat | Hook → pengalaman → kelebihan → CTA |

Pengaturan: durasi target (15/30/45 dtk), jumlah scene (otomatis 4–8 dtk per scene), bahasa (default Indonesia), lokasi/latar, outfit default.

### 6.4 Script & Scene Planner (P0)
- Generate script dari produk + template. Output terstruktur per scene: `narration`, `on_screen_text`, `visual_description`, `camera_motion`, `duration_sec`.
- Mode **API** (Gemini free tier teks) atau mode **manual** (copy prompt ke chat, paste balik JSON).
- Editor scene: edit teks, urutan, durasi, hapus/tambah scene.

### 6.5 Prompt Generator (P0)
- Dari tiap scene, app membuat dua prompt: **keyframe prompt** (gambar) dan **motion prompt** (klip).
- Tombol per scene: **Copy Prompt**, **Copy Gambar Referensi** (ke clipboard), **Buka Gemini**.
- Daftar nama file target per scene (`scene_03_keyframe`, `scene_03_clip`) untuk pencocokan otomatis.

### 6.6 Folder Watcher & Import (P0)
- Backend memantau folder Downloads (dapat diubah di pengaturan) memakai crate `notify`.
- File baru (png/jpg/webp/mp4/mov) muncul sebagai **kandidat import**. Aturan:
  1. Jika nama file memuat `scene_XX`, langsung ditempel ke scene tersebut.
  2. Jika tidak, ditempel ke **scene aktif** (scene yang sedang ditandai "menunggu").
  3. Pengguna bisa memindahkan/menolak dari UI.
- File disalin ke folder proyek (bukan dipindah), hash SHA-256 dicatat untuk mencegah duplikat.
- Drag & drop manual tetap tersedia sebagai cadangan.

### 6.7 Review (P0)
- Grid keyframe per scene: approve, regenerate (kembali ke status menunggu, versi lama tetap disimpan), atau ganti dengan upload sendiri.
- Versi per scene disimpan (`asset_versions`) agar bisa kembali.

### 6.8 Voiceover (P1)
- Provider TTS lewat trait: (a) import audio rekaman sendiri, (b) TTS lokal (cek Piper dengan voice Indonesia), (c) Gemini TTS bila tersedia di free tier. Pilih satu saat implementasi setelah dites kualitasnya.
- Pengaturan kecepatan dan jeda antar scene.

### 6.9 Subtitle & Overlay Teks (P0)
- Subtitle dibuat dari narasi (pembagian kata per baris, durasi proporsional per scene), diformat ASS.
- Overlay teks (judul, "Tas Ransel", harga, CTA) dipasang lewat FFmpeg, **bukan** dibuat AI, agar tidak typo.
- Preset gaya: font, warna, posisi, badge/label (mirip gaya di referensi: kotak oranye dengan teks tebal).

### 6.10 Render & Export (P0)
- FFmpeg: normalisasi klip ke 1080×1920, 30 fps, merge, mix voiceover + musik latar (opsional), burn subtitle + overlay.
- Preview 540p cepat dan render final 1080p.
- Output MP4 H.264 + AAC. Opsi tambah label "Konten dibuat dengan AI" (toggle, default aktif).

### 6.11 Batch & Duplikasi (P2)
- Duplikasi proyek ke produk lain dengan karakter dan template sama.
- Antrean beberapa proyek, dengan fase manual ditandai "menunggu kamu".

### 6.12 Aturan Editing, Pacing & Audio Mastering (P0)
Untuk mencegah hasil render terasa kaku/monoton (seperti sambungan klip 6 dtk seragam):
- **Satu Voiceover Kontinu + Trim Jeda**: Suara bawaan klip dimatikan (`-an`). Voiceover utuh dipangkas jeda diam `> 0,35 dtk` (`silenceremove`) agar tidak ada dead air ~1 detik antar kalimat dan durasi audio-video selalu sinkron (`-shortest`).
- **Multi-Shot & Punch-In (`shots`)**: `RenderPlanner` mendukung pemecahan scene panjang menjadi 2 shot (Shot A normal `1.0x`, Shot B punch-in crop `1.06 → 1.15`), serta memangkas `0,25–0,35 dtk` awal klip AI yang biasanya diam.
- **J-Cut / L-Cut**: Narasi kalimat berikutnya mendahului pergantian visual sebesar `0,20–0,25 dtk`.
- **Subtitle Karaoke & Overlay Beranimasi**: Subtitle 3–5 kata per baris dengan sorot karaoke per kata (`{\k...}` ASS). Label overlay oranye muncul `1,6–2,4 dtk` dengan animasi pop-in & fade-out, lalu menghilang.
- **Audio Mastering**: Musik latar sekitar `-20 dB` dengan **sidechain ducking** otomatis saat narasi berbicara (`sidechaincompress=threshold=0.05:ratio=8:attack=20:release=300`) plus **room tone** tipis (`pink noise`) agar jeda tidak terdengar mati.
- **Preset Gaya Editing**: `Cepat` (2,5–3 dtk/shot, punch-in 1.15), `Showcase` (3–4 dtk/shot, punch-in 1.14), `Santai` (4–5 dtk/shot, punch-in 1.10).
- **Kontinuitas Unboxing**: Scene pembukaan paket dapat meng-override outfit ke pakaian polos dari lemari, lalu scene berikutnya memakai outfit `from_product`.

## 7. Arsitektur

### 7.1 Gambaran Sistem

```
┌────────────────────────────┐  HTTP 127.0.0.1 + bearer token  ┌─────────────────────────────────┐
│ Flutter Desktop (Windows)  │ ──────────────────────────────▶ │ Rust backend (sidecar)          │
│ Clean Architecture         │ ◀────────────────────────────── │ Hexagonal / Clean Architecture  │
│ Riverpod 3 · go_router 18  │        JSON /api/v1             │ Axum 0.8 · Tokio · SQLx         │
└────────────────────────────┘                                 └───────┬─────────────────────────┘
        ▲  clipboard, drag-drop, url_launcher                          │
        │                                      ┌───────────────────────┼──────────────────────┐
   Browser (Gemini web)                        ▼                       ▼                      ▼
   ← pengguna bekerja manual →          SQLite (WAL)          Folder data lokal      FFmpeg / ffprobe
                                                                (aset, render)        (proses anak)
                                                                       ▲
                                              Folder Downloads ──▶ File watcher (notify)
                                                                                 │
                                                                       Gemini API (teks, opsional)
```

**Prinsip arsitektur**
1. **Local-first**: semua berjalan di satu mesin; internet hanya untuk panggilan Gemini teks (opsional).
2. **Dependency rule**: lapisan dalam (domain) tidak mengenal lapisan luar (UI, DB, HTTP). Ketergantungan hanya menunjuk ke dalam.
3. **Semua hal eksternal di balik interface (port)**: database, filesystem, FFmpeg, Gemini, TTS, watcher. Bisa diganti dan di-mock saat tes.
4. **Backend = sumber kebenaran**. Flutter hanya menyimpan state tampilan dan cache, bukan aturan bisnis.
5. **Kontrak API stabil** (`/api/v1`), perubahan breaking = versi baru.

### 7.2 Struktur Monorepo

```
affiliateclip/
├─ app/                          # Flutter desktop
│  ├─ lib/
│  ├─ test/
│  ├─ pubspec.yaml
│  └─ analysis_options.yaml
├─ backend/                      # Cargo workspace
│  ├─ Cargo.toml
│  ├─ crates/
│  │  ├─ domain/                 # entitas, value object, port (trait), aturan bisnis
│  │  ├─ application/            # use case, job runner, planner, prompt builder
│  │  ├─ infrastructure/         # sqlx, filesystem, ffmpeg, watcher, gemini, tts, keychain
│  │  └─ api/                    # binary `affiliateclip-server`: axum, DTO, composition root
│  ├─ migrations/                # SQL migrasi sqlx
│  └─ prompts/                   # template prompt (di-embed, dapat dioverride di data dir)
├─ docs/                         # PRD.md, DESIGN.md
├─ tools/                        # skrip build, packaging installer
└─ README.md
```

### 7.3 Backend Rust: Hexagonal / Clean Architecture

```
api ───────▶ application ───────▶ domain
 │                ▲                  ▲
 └──▶ infrastructure ────────────────┘   (mengimplementasi port; dirakit hanya di api/bootstrap.rs)
```

| Crate | Tanggung jawab | Boleh bergantung ke |
|---|---|---|
| `domain` | Entitas (`Character`, `Outfit`, `Product`, `Project`, `Scene`, `Asset`, `PromptBundle`, `ImportCandidate`, `Job`), value object (`ProjectId(Uuid)`, `SceneStatus`, `Duration`), **aturan bisnis** (transisi status), **port** (trait), `DomainError` | `std`, `uuid`, `thiserror`, `serde` (opsional) |
| `application` | **Use case** (satu struct per aksi, metode `execute`), `PromptBuilder`, `RenderPlanner`, `ScriptValidator`, `JobService`, `ImportService`, `AppError` | `domain` |
| `infrastructure` | Implementasi port: repositori SQLx, `LocalStorage`, `FfmpegMediaProcessor`, `NotifyFileWatcher`, `GeminiTextClient`, TTS, `KeyringSecrets` | `domain`, `application` (untuk trait job handler) |
| `api` | Router axum, DTO + mapper, extractor, middleware, `AppState`, `bootstrap`, `main` | semua crate |

**Isi `domain`**
```
domain/src/
  entities/   character.rs outfit.rs product.rs project.rs scene.rs asset.rs job.rs import_candidate.rs
  value/      ids.rs status.rs duration.rs
  ports/      repositories.rs storage.rs providers.rs media.rs watcher.rs clock.rs
  error.rs
```

**Port utama** (trait, `Send + Sync`; memakai `async-trait` karena dipakai sebagai `Arc<dyn …>`):
`CharacterRepository`, `OutfitRepository`, `ProductRepository`, `ProjectRepository`, `SceneRepository`, `AssetRepository`, `JobRepository`, `ImportRepository`, `SettingsRepository`, `Storage`, `MediaProcessor`, `FileWatcher`, `ScriptProvider`, `ImageProvider`, `VideoProvider`, `TtsProvider`, `Clock`, `IdGenerator`.

**Aturan bisnis di domain (bukan di handler)**

| Transisi scene | Syarat |
|---|---|
| `pending → awaiting` | Hanya **satu** scene `awaiting` per proyek; untuk klip, keyframe harus `approved` |
| `awaiting → ready` | Ada aset valid terimpor (hash baru, tipe sesuai) |
| `ready → approved` | Ada `active_*_id` |
| `ready/approved → pending` (regenerate) | Versi lama disimpan, versi aktif dikosongkan |
| `awaiting → pending` | Dibatalkan pengguna |
| `* → failed` | Impor ditolak/validasi gagal |

Invarian tambahan: outfit override scene harus milik karakter proyek atau bertipe `from_product`; durasi scene 2–12 dtk; `on_screen_text` ≤ 5 kata.

**Contoh lapisan (ringkas)**

```rust
// domain/ports/repositories.rs
#[async_trait]
pub trait SceneRepository: Send + Sync {
    async fn get(&self, id: SceneId) -> Result<Scene, DomainError>;
    async fn save(&self, scene: &Scene) -> Result<(), DomainError>;
    async fn list_by_project(&self, id: ProjectId) -> Result<Vec<Scene>, DomainError>;
}

// application/usecases/approve_scene.rs
pub struct ApproveScene { scenes: Arc<dyn SceneRepository> }
impl ApproveScene {
    pub async fn execute(&self, id: SceneId, kind: AssetKind) -> Result<Scene, AppError> {
        let mut scene = self.scenes.get(id).await?;
        scene.approve(kind)?;              // aturan bisnis ada di entitas
        self.scenes.save(&scene).await?;
        Ok(scene)
    }
}

// api/routes/scenes.rs  (axum 0.8: path memakai {param})
async fn approve(
    State(s): State<AppState>,
    Path(id): Path<Uuid>,
    Json(body): Json<ApproveRequest>,
) -> Result<Json<SceneDto>, ApiError> {
    let scene = s.approve_scene.execute(SceneId(id), body.kind).await?;
    Ok(Json(scene.into()))
}

pub fn router() -> Router<AppState> {
    Router::new().route("/scenes/{id}/approve", post(approve))
}
```

**Composition root** (`api/src/bootstrap.rs`): membuat pool SQLite, repositori, provider, use case, lalu membungkusnya di `AppState { approve_scene: Arc<ApproveScene>, … }`. Tidak ada `static` global.

### 7.4 Sistem Job & Worker

- Antrean di tabel `jobs`. Worker (task Tokio di proses yang sama) mengklaim job secara atomik:
  `UPDATE jobs SET status='running', attempts=attempts+1 … WHERE id=(SELECT id FROM jobs WHERE status='queued' ORDER BY created_at LIMIT 1) RETURNING *`.
- `JobHandler` per jenis (`script`, `tts`, `subtitle`, `render_preview`, `render_final`) didaftarkan di registry `kind → handler`.
- **Konkurensi** (semaphore, dapat dikonfigurasi): render = 1, TTS = 2, script = 2.
- **Progress**: handler menerima `JobContext { progress_tx, cancel: CancellationToken }`. Untuk render, parse keluaran `ffmpeg -progress pipe:1 -nostats` (`out_time_us`) dibagi total durasi.
- **Pembatalan**: `CancellationToken` + proses anak dijalankan dengan `kill_on_drop(true)`.
- **Retry**: job jaringan (script, TTS API) maksimal 2 percobaan dengan backoff; render tidak diulang otomatis.
- **Pemulihan**: saat boot, job `running` dikembalikan ke `queued`; file sementara dibersihkan.
- **Idempotensi**: output ditulis ke file sementara, lalu di-rename atomik.

### 7.5 Folder Watcher & Pipeline Import

```
notify event (create/modify) di folder Downloads (non-rekursif)
   → abaikan *.crdownload / *.tmp / *.part
   → debounce, tunggu ukuran file stabil ±1,5 dtk
   → hitung SHA-256; jika sudah ada di import_candidates → abaikan (duplikat)
   → validasi ekstensi dan isi (image: dimensi; video: ffprobe durasi/codec)
   → tentukan scene: regex scene_(\d+) di nama file, jika tidak ada → scene `awaiting`
   → salin ke projects/{id}/keyframes|clips sebagai asset versi baru
   → perbarui status scene → ready; catat import_candidate (assigned) atau (new) bila ambigu
```

Flutter mengetahui file baru lewat polling `GET /imports?after=<cursor>` setiap 2 dtk saat ada scene `awaiting` atau halaman Imports terbuka. SSE ditunda sampai diperlukan.

### 7.6 Pipeline FFmpeg

- `RenderPlanner` (fungsi murni di `application`) mengubah proyek menjadi `RenderPlan` (daftar segmen, audio, subtitle, overlay, target resolusi). Mudah diuji tanpa menjalankan FFmpeg.
- `FfmpegCommandBuilder` (di `infrastructure`) menerjemahkan `RenderPlan` ke argumen FFmpeg; dijalankan dengan `tokio::process::Command` (bukan binding C).
- Tahapan: (1) normalisasi tiap klip ke file sementara 1080×1920/30 fps; (2) concat demuxer; (3) mix audio; (4) burn subtitle `.ass` + overlay; (5) encode H.264/AAC `+faststart`.
- Encoder: `libx264` default; `h264_nvenc` dipakai bila terdeteksi dan diaktifkan di pengaturan.
- Font subtitle/overlay diberikan lewat `fontsdir` (font disertakan dalam paket app).
- `ffprobe` (JSON) dipakai untuk validasi aset dan menghitung durasi.

### 7.7 Kontrak API & Penanganan Error

- Basis: `/api/v1`, JSON, `snake_case`, ID `uuid` v7 sebagai string. Setiap respons membawa `X-Request-Id`.
- Envelope error: `{ "error": { "code": "...", "message": "...", "fields": { ... } } }`.

| Sumber error | HTTP | `code` |
|---|---|---|
| Entitas tidak ada | 404 | `not_found` |
| Validasi input / aturan domain | 422 | `validation_failed` |
| Transisi status tidak valid | 409 | `invalid_state` |
| Token salah/tidak ada | 401 | `unauthorized` |
| FFmpeg/Gemini tidak tersedia | 503 | `dependency_unavailable` |
| Tak terduga | 500 | `internal` (detail hanya di log) |

- Pemetaan `DomainError/AppError → ApiError` di satu tempat (`impl IntoResponse for ApiError`).
- Batas unggah: gambar 25 MB, video 500 MB; tipe dicek lewat isi file, bukan hanya ekstensi.
- `GET /files/{*path}`: path dikanonikalisasi dan harus berada di dalam folder data (cegah path traversal); dukung HTTP Range agar video dapat di-seek.
- Dokumentasi kontrak opsional lewat `utoipa` (OpenAPI), dipakai untuk tes kontrak.

### 7.8 Sidecar, Handshake & Keamanan Lokal

**Urutan boot backend**: baca config → init `tracing` → buka SQLite (WAL, `foreign_keys=ON`, `busy_timeout`) → jalankan migrasi → rakit infrastruktur dan use case → jalankan worker dan watcher → bind `127.0.0.1:0` (port acak) → cetak satu baris JSON ke stdout: `{"event":"ready","port":53122,"token":"<acak>","api_version":"1"}` → layani request dengan graceful shutdown.

**Sisi Flutter**: `SidecarController` memulai binary dengan `Process.start`, membaca baris `ready` (timeout 15 dtk), lalu menyimpan `port` dan `token` di provider. Saat app ditutup, proses dihentikan. Backend juga **keluar sendiri jika stdin tertutup** (mencegah proses yatim jika app crash).

**Keamanan**
- Bind hanya ke `127.0.0.1`; tidak ada CORS; request dengan header `Origin` browser ditolak (cegah CSRF dari halaman web).
- Bearer token wajib di semua route kecuali `GET /health` (hanya status minimal).
- API key Gemini disimpan di Windows Credential Manager (crate `keyring`), tidak pernah dikembalikan API (ditampilkan ter-mask) dan tidak masuk log.
- Single instance: lock file di folder data.
- Mode dev: Flutter dapat tersambung ke backend yang dijalankan manual lewat `--dart-define=BACKEND_URL=...` dan `--dart-define=BACKEND_TOKEN=...`.

### 7.9 Flutter: Clean Architecture

Tiga lapisan per fitur, dengan dependency rule `presentation → domain ← data`.

```
app/lib/
  main.dart
  app.dart                         # MaterialApp.router, tema, window_manager
  core/
    theme/                         # tokens, tipografi, tema (lihat DESIGN.md)
    router/                        # app_router.dart, routes.dart, guards
    network/                       # api_client.dart, interceptors/, api_error_mapper.dart
    error/                         # app_exception.dart (sealed)
    platform/                      # sidecar_controller.dart, clipboard_service.dart, folder_picker.dart
    widgets/                       # komponen UI bersama
    utils/                         # formatters, debouncer, shortcuts
  features/
    projects/
      domain/
        entities/                  # project.dart, scene.dart, asset.dart
        repositories/              # project_repository.dart (abstract interface class)
        usecases/                  # hanya bila ada logika (mis. build_prompt_bundle.dart)
      data/
        dto/                       # project_dto.dart (json_serializable)
        datasources/               # project_remote_datasource.dart (memakai ApiClient)
        mappers/                   # dto → entity
        repositories/              # project_repository_impl.dart
      presentation/
        controllers/               # @riverpod AsyncNotifier / Notifier
        pages/                     # script_stage.dart, keyframes_stage.dart, ...
        widgets/                   # scene_card.dart, prompt_panel.dart, ...
        providers.dart             # provider DI fitur ini
    characters/  products/  imports/  jobs/  settings/  setup/   # struktur sama
test/                              # cermin struktur lib/
```

**Aturan**
1. `domain` adalah Dart murni (tanpa `package:flutter`, tanpa `dio`). Entitas immutable (disarankan `freezed`).
2. DTO ≠ entitas. Konversi lewat mapper di lapisan `data`.
3. Repository mengembalikan entitas dan melempar `AppException` (sealed): `NetworkException`, `BackendDownException`, `ApiException(code, message, fields)`, `NotFoundException`, `ValidationException`, `UnknownException`.
4. Use case dibuat **hanya jika ada logika** di luar sekadar meneruskan panggilan (pembentukan prompt, validasi JSON script, pemilihan outfit). Selain itu controller memanggil repository langsung agar tidak ada boilerplate kosong.
5. Presentation tidak pernah memanggil `dio` atau DTO.
6. Satu fitur tidak mengimpor `data`/`presentation` fitur lain; berbagi lewat `domain` atau `core`.

**Contoh (fitur Projects)**

```dart
// domain/repositories/project_repository.dart
abstract interface class ProjectRepository {
  Future<List<Project>> list();
  Future<Project> get(String id);
  Future<Project> create(NewProject input);
  Future<void> delete(String id);
}

// data/repositories/project_repository_impl.dart
class ProjectRepositoryImpl implements ProjectRepository {
  ProjectRepositoryImpl(this._remote);
  final ProjectRemoteDataSource _remote;

  @override
  Future<List<Project>> list() async =>
      (await _remote.list()).map((dto) => dto.toEntity()).toList();
  // ...
}

// presentation/providers.dart
@Riverpod(keepAlive: true)
ProjectRepository projectRepository(Ref ref) =>
    ProjectRepositoryImpl(ProjectRemoteDataSource(ref.watch(apiClientProvider)));

// presentation/controllers/projects_controller.dart
@riverpod
class ProjectsController extends _$ProjectsController {
  @override
  Future<List<Project>> build() => ref.watch(projectRepositoryProvider).list();

  Future<void> delete(String id) async {
    await ref.read(projectRepositoryProvider).delete(id);
    ref.invalidateSelf();
    await future;
  }
}
```

### 7.10 State Management: Riverpod 3

Versi saat PRD ini ditulis: `flutter_riverpod` **3.4.x** (Juli 2026). Pasang lewat `flutter pub add` agar mendapat versi terbaru yang cocok, bersama `riverpod_annotation` dan dev dependency `riverpod_generator`, `build_runner`.

**Konvensi**
- Gunakan **code generation** (`@riverpod`). `Ref` kini tunggal (tanpa `XxxRef` per provider).
- Peran provider:

| Jenis | Dipakai untuk | Lifecycle |
|---|---|---|
| Fungsi `@Riverpod(keepAlive: true)` | DI: `apiClient`, repositori, `sidecar`, router, settings | Seumur app |
| `AsyncNotifier` (`@riverpod class`) | State fitur yang memuat data (daftar proyek, scene) | `autoDispose` (default) |
| `Notifier` | State UI lokal (scene terpilih, filter, tab) | `autoDispose` |
| Stream/Future provider | Polling (job, imports), health | Lihat di bawah |

- Provider **family** dengan parameter (mis. `scenesProvider(projectId)`).
- Setelah `await`, cek `ref.mounted` sebelum menyentuh state; bersihkan `Timer`/`StreamSubscription` lewat `ref.onDispose`.
- Jangan memakai API legacy (`StateNotifier`, `StateProvider`, `ChangeNotifierProvider`); di Riverpod 3 dipindahkan ke `package:flutter_riverpod/legacy.dart`.
- `ProviderScope` dikonfigurasi dengan **`retry` kustom**: Riverpod 3 mencoba ulang provider yang gagal secara otomatis. Batasi hanya untuk `NetworkException` (maks 3x, backoff), tidak untuk error 4xx/validasi, supaya backend tidak dihujani request.
- `ProviderObserver` untuk logging perubahan dan error saat debug.
- Riverpod 3 dapat menjeda provider yang hanya didengarkan widget tak terlihat. Polling imports/jobs ditaruh di provider `keepAlive` yang didengarkan `AppShell`, supaya toast tetap muncul dari halaman mana pun.

**Pola polling**

```dart
@Riverpod(keepAlive: true)
class ImportWatcher extends _$ImportWatcher {
  Timer? _timer;

  @override
  ImportState build() {
    ref.onDispose(() => _timer?.cancel());
    ref.listen(awaitingSceneProvider, (_, scene) {
      scene == null ? _stop() : _start();
    });
    return const ImportState.idle();
  }

  void _start() => _timer ??= Timer.periodic(const Duration(seconds: 2), (_) async {
        final events = await ref.read(importRepositoryProvider).since(state.cursor);
        if (!ref.mounted) return;
        // ... perbarui state + tampilkan toast
      });

  void _stop() { _timer?.cancel(); _timer = null; }
}
```

**Pengujian**: `ProviderContainer(overrides: [projectRepositoryProvider.overrideWithValue(FakeProjectRepository())])` untuk tes controller; `ProviderScope(overrides: …)` untuk tes widget.

### 7.11 Routing: go_router 18

Versi saat PRD ini ditulis: `go_router` **18.x**. Tabel route lengkap ada di DESIGN.md bagian 6.

- `routerProvider` bersifat `keepAlive` dan **tidak dibangun ulang** saat state berubah. Perubahan state (setup selesai, backend siap/mati) diteruskan lewat `refreshListenable`, bukan `ref.watch` di dalam provider router.
- **`StatefulShellRoute.indexedStack`** untuk menu rail (Proyek, Karakter, Produk, Import, Pengaturan): scroll dan state tiap cabang tetap terjaga saat berpindah menu.
- **`ShellRoute` bersarang** untuk workspace proyek (header + `StageDock`) dengan lima tahap sebagai route anak.
- **Typed routes** dengan `go_router_builder` (`@TypedGoRoute`), contoh `KeyframesRoute(projectId: id).go(context)`, agar parameter dan query (`?tab=wardrobe`) aman tipe.
- **Redirect/guard**: (1) setup belum selesai → `/setup`; (2) backend belum siap → layar "Menyalakan backend…"; (3) `/projects/:id` tanpa tahap → tahap sesuai `projects.status`.
- **Aturan navigasi**: `context.go` untuk pindah menu/tahap, `context.push` untuk detail dan dialog, `context.pop` untuk kembali.
- Panel detail scene (`/projects/:id/scenes/:sceneId`) memakai `pageBuilder` dengan halaman overlay agar URL tetap mencerminkan state.
- Transisi halaman kustom: fade + geser 8 px, 280 ms (`CustomTransitionPage`).
- `errorBuilder` menampilkan `EmptyState` "Halaman tidak ditemukan".

### 7.12 Jaringan di Flutter

- **dio** dibungkus `ApiClient`. `apiClientProvider` menunggu `sidecarProvider.future` sehingga tidak ada request sebelum backend siap.
- Interceptor: (1) token bearer, (2) `X-Request-Id`, (3) logging dengan redaksi, (4) mapper error → `AppException`.
- Timeout: connect 3 dtk, receive 30 dtk; unggah multipart dengan progress.
- Interval polling: job 1,5 dtk (hanya saat ada job aktif), imports 2 dtk (hanya saat ada scene `awaiting` atau halaman Imports terbuka), health 5 dtk.
- Gambar dan video diambil dari `/api/v1/files/...` dengan header token (`Image.network(headers: …)`, `Media(url, httpHeaders: …)` di `media_kit`), sehingga storage dapat diganti tanpa mengubah UI.

### 7.13 Pengujian & Kualitas

| Lapisan | Jenis tes | Alat |
|---|---|---|
| Rust `domain` | Unit: transisi status, invarian | `cargo test` |
| Rust `application` | Unit dengan fake repository; `RenderPlanner`, `PromptBuilder`, validator JSON script | `cargo test` |
| Rust `infrastructure` | Integrasi: SQLite sementara (migrasi), watcher di folder temp, FFmpeg dengan klip uji kecil | `cargo test`, `tempfile` |
| Rust `api` | Tes HTTP tanpa jaringan | `tower::ServiceExt::oneshot` |
| Flutter `domain/data` | Unit: mapper, repository (dio ditiru) | `flutter_test`, `mocktail` |
| Flutter `presentation` | Controller via `ProviderContainer`; widget test; golden test komponen inti | `flutter_test` |
| Alur utuh | Satu skenario: buat proyek → import → approve → render pendek | tes integrasi manual terdokumentasi (M0/M4) |

Kualitas: `cargo fmt`, `cargo clippy -D warnings`, `dart format`, `flutter analyze` (lint ketat, mis. `very_good_analysis`), dan `riverpod_lint`. Semua dijalankan di CI (GitHub Actions) pada setiap push.

### 7.14 Build, Konfigurasi, Logging, Rilis

- **Konfigurasi**: urutan prioritas argumen CLI > environment > tabel `settings` > default. Folder data: `%LOCALAPPDATA%\AffiliateClip\`.
- **Logging**: backend memakai `tracing` (+ `tracing-appender`, rotasi harian) ke `logs/backend-YYYY-MM-DD.log`; Flutter memakai `logging` ke `logs/app.log`. Tombol "Buka log" di Pengaturan. API key dan token tidak pernah dicatat.
- **Versi**: semver; `GET /health` mengembalikan versi app, versi backend, dan `api_version`. Flutter menolak tersambung jika `api_version` tidak kompatibel.
- **Paket rilis**: `cargo build --release` → `affiliateclip-server.exe` disalin ke bundle Flutter Windows bersama FFmpeg/ffprobe dan font; installer dengan MSIX atau Inno Setup.
- **Lisensi FFmpeg**: periksa lisensi build yang disertakan (LGPL vs GPL) sebelum mendistribusikan app; alternatifnya minta pengguna memasang FFmpeg sendiri dan deteksi lewat pengaturan.
- **Migrasi database**: `sqlx migrate` dijalankan saat boot; cadangan otomatis `app.db.bak` sebelum migrasi yang mengubah skema.

### 7.15 Dependensi Utama

Pasang lewat `flutter pub add` / `cargo add` agar mendapat versi terbaru yang cocok. Versi di bawah hanya acuan saat PRD ditulis.

**Flutter**

| Paket | Fungsi | Catatan versi |
|---|---|---|
| `flutter_riverpod`, `riverpod_annotation`, `riverpod_generator` | State management | 3.4.x |
| `go_router`, `go_router_builder` | Routing | 18.x |
| `dio` | HTTP | |
| `freezed`, `json_serializable`, `build_runner` | Entitas dan DTO | ikuti README versi terpasang |
| `media_kit`, `media_kit_video` | Preview video | |
| `desktop_drop` | Drag-and-drop file masuk | |
| `super_clipboard` | Salin gambar ke clipboard | |
| `url_launcher` | Buka Gemini | |
| `window_manager` | Ukuran minimum, judul jendela | |
| `file_picker`, `path_provider` | Pilih folder, path | |
| `logging`, `mocktail` | Log dan tes | |

**Rust**

| Crate | Fungsi | Catatan versi |
|---|---|---|
| `tokio` | Runtime async | 1.x |
| `axum`, `tower`, `tower-http` | HTTP server (`trace`, `limit`, `fs::ServeDir`) | axum 0.8.x |
| `sqlx` (fitur `sqlite`, `migrate`, `runtime-tokio`) | Database; mode offline `cargo sqlx prepare` | cek 0.8.x / 0.9 |
| `serde`, `serde_json` | Serialisasi | |
| `uuid` (fitur `v7`) | ID | |
| `thiserror` (library), `anyhow` (hanya `main`) | Error | |
| `async-trait` | Trait objek async untuk port | |
| `reqwest` (rustls) | Klien Gemini teks | |
| `notify`, `notify-debouncer-full` | File watcher | |
| `sha2` | Hash file | |
| `tracing`, `tracing-subscriber`, `tracing-appender` | Logging | |
| `tokio-util` | `CancellationToken` | |
| `keyring` | Simpan API key | |
| `utoipa` (opsional) | OpenAPI | |
| `tempfile` (dev) | Tes | |

### 7.16 Provider Traits

```rust
#[async_trait]
trait ScriptProvider {
    async fn generate_script(&self, req: ScriptRequest) -> Result<ScriptResponse, ProviderError>;
}
#[async_trait]
trait ImageProvider {
    // Manual: kembalikan AwaitingManual + prompt bundle; API: kembalikan gambar
    async fn request_keyframe(&self, req: KeyframeRequest) -> Result<ProviderOutcome, ProviderError>;
}
#[async_trait]
trait VideoProvider {
    async fn request_clip(&self, req: ClipRequest) -> Result<ProviderOutcome, ProviderError>;
}
#[async_trait]
trait TtsProvider {
    async fn synthesize(&self, req: TtsRequest) -> Result<AudioAsset, ProviderError>;
}

enum ProviderOutcome {
    Ready(AssetRef),                 // mode API: hasil langsung
    AwaitingManual(PromptBundle),    // mode manual: tunggu import
}
```

Implementasi v1: `ManualGemini` (Image, Video), `GeminiTextApi` atau `ManualScript` (Script), plus TTS yang dipilih di 6.8. Implementasi masa depan: `GeminiApi` (Image, Video). Pemilihan implementasi dilakukan di composition root berdasarkan tabel `settings`.

### 7.17 Struktur Folder Data

```
%LOCALAPPDATA%\AffiliateClip\
  app.db  (+ app.db-wal, app.db.bak)
  logs/
  data/
    characters/{character_id}/refs/*.png
    characters/{character_id}/outfits/{outfit_id}/*.png
    products/{product_id}/photos/*.jpg
    projects/{project_id}/
      keyframes/scene_01_v1.png ...
      clips/scene_01_v1.mp4 ...
      audio/voiceover.wav
      subtitles/final.ass
      renders/preview.mp4, final.mp4
    inbox/               # salinan file hasil import sebelum ditempel
    tmp/                 # file sementara render (dibersihkan saat boot)
```

## 8. Model Data (SQLite)

```sql
CREATE TABLE characters (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  identity_prompt TEXT NOT NULL,    -- wajah/rambut/tubuh saja, tanpa pakaian
  negative_notes TEXT,
  created_at TEXT NOT NULL
);

CREATE TABLE character_refs (
  id TEXT PRIMARY KEY,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  path TEXT NOT NULL,
  label TEXT,                       -- front, side, smile, dll.
  sort_order INTEGER DEFAULT 0
);

CREATE TABLE outfits (
  id TEXT PRIMARY KEY,
  character_id TEXT REFERENCES characters(id) ON DELETE CASCADE,  -- NULL untuk outfit from_product
  name TEXT NOT NULL,
  type TEXT NOT NULL,               -- wardrobe | from_product
  description TEXT,
  created_at TEXT NOT NULL
);

CREATE TABLE outfit_refs (
  id TEXT PRIMARY KEY,
  outfit_id TEXT NOT NULL REFERENCES outfits(id) ON DELETE CASCADE,
  path TEXT NOT NULL,
  sort_order INTEGER DEFAULT 0
);

CREATE TABLE products (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT,
  is_wearable INTEGER NOT NULL DEFAULT 0,   -- 1 = produk pakaian (outfit dari foto produk)
  benefits TEXT NOT NULL,           -- JSON array
  price TEXT,
  cta TEXT,
  platform TEXT,                    -- shopee | tiktok | instagram
  created_at TEXT NOT NULL
);

CREATE TABLE product_photos (
  id TEXT PRIMARY KEY,
  product_id TEXT NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  path TEXT NOT NULL,
  sort_order INTEGER DEFAULT 0
);

CREATE TABLE projects (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  character_id TEXT NOT NULL REFERENCES characters(id),
  product_id TEXT NOT NULL REFERENCES products(id),
  outfit_id TEXT REFERENCES outfits(id),     -- outfit default proyek
  template TEXT NOT NULL,           -- problem_solution | showcase | review
  target_duration_sec INTEGER NOT NULL,
  language TEXT NOT NULL DEFAULT 'id',
  setting TEXT,                     -- lokasi/latar
  status TEXT NOT NULL,             -- draft | scripting | keyframes | clips | audio | rendering | done
  style_preset TEXT,                -- JSON: font, warna, posisi overlay
  ai_label INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE scenes (
  id TEXT PRIMARY KEY,
  project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  idx INTEGER NOT NULL,
  narration TEXT,
  on_screen_text TEXT,
  visual_description TEXT NOT NULL,
  camera_motion TEXT,
  outfit_id TEXT REFERENCES outfits(id),     -- NULL = pakai outfit proyek
  duration_sec REAL NOT NULL,
  keyframe_status TEXT NOT NULL DEFAULT 'pending',  -- pending | awaiting | ready | approved
  clip_status TEXT NOT NULL DEFAULT 'pending',
  active_keyframe_id TEXT,
  active_clip_id TEXT,
  UNIQUE (project_id, idx)
);

CREATE TABLE assets (
  id TEXT PRIMARY KEY,
  project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  scene_id TEXT REFERENCES scenes(id) ON DELETE SET NULL,
  kind TEXT NOT NULL,               -- keyframe | clip | voiceover | music | subtitle | render
  version INTEGER NOT NULL DEFAULT 1,
  path TEXT NOT NULL,
  sha256 TEXT,
  width INTEGER, height INTEGER, duration_sec REAL,
  source TEXT NOT NULL,             -- manual_import | api | upload | generated_local
  created_at TEXT NOT NULL
);

CREATE TABLE prompt_bundles (
  id TEXT PRIMARY KEY,
  scene_id TEXT NOT NULL REFERENCES scenes(id) ON DELETE CASCADE,
  kind TEXT NOT NULL,               -- keyframe | motion
  prompt_text TEXT NOT NULL,
  reference_paths TEXT NOT NULL,    -- JSON array
  expected_filename TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE import_candidates (
  id TEXT PRIMARY KEY,
  source_path TEXT NOT NULL,
  sha256 TEXT NOT NULL UNIQUE,
  detected_scene_idx INTEGER,
  assigned_scene_id TEXT,
  status TEXT NOT NULL,             -- new | assigned | rejected
  created_at TEXT NOT NULL
);

CREATE TABLE jobs (
  id TEXT PRIMARY KEY,
  project_id TEXT REFERENCES projects(id) ON DELETE CASCADE,
  kind TEXT NOT NULL,               -- script | tts | subtitle | render_preview | render_final
  status TEXT NOT NULL,             -- queued | running | done | failed | cancelled
  progress REAL DEFAULT 0,
  payload TEXT,
  error TEXT,
  attempts INTEGER DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL               -- watch_folder, gemini_api_key (dienkripsi/OS keychain), ffmpeg_path, dll.
);
```

## 9. API Backend (REST, JSON)

Prefix `/api/v1`. Hanya di `127.0.0.1` (port acak, lihat 7.8). Semua route wajib header `Authorization: Bearer <token>` kecuali `GET /health`. Path memakai sintaks axum 0.8 (`{id}`). Penanganan error dan kode status: lihat 7.7.

| Method | Endpoint | Fungsi |
|---|---|---|
| GET/POST | `/characters` | Daftar / buat karakter |
| GET/PUT/DELETE | `/characters/{id}` | Detail / ubah / hapus |
| POST | `/characters/{id}/refs` | Upload foto referensi (multipart) |
| GET/POST | `/characters/{id}/outfits` | Daftar / buat outfit di lemari |
| PUT/DELETE | `/outfits/{id}` | Ubah / hapus outfit |
| POST | `/outfits/{id}/refs` | Upload foto outfit |
| PUT | `/projects/{id}/outfit` | Set outfit default proyek |
| PUT | `/scenes/{id}/outfit` | Override outfit per scene (`null` = ikut proyek) |
| GET/POST | `/products` | Daftar / buat produk |
| GET/PUT/DELETE | `/products/{id}` | Detail / ubah / hapus |
| POST | `/products/{id}/photos` | Upload foto produk |
| GET/POST | `/projects` | Daftar / buat proyek |
| GET/PUT/DELETE | `/projects/{id}` | Detail / ubah / hapus |
| POST | `/projects/{id}/script` | Generate script (job) atau ambil prompt manual |
| POST | `/projects/{id}/script/import` | Tempel JSON script hasil manual |
| GET/PUT | `/projects/{id}/scenes` | Daftar / simpan perubahan scene |
| POST | `/scenes/{id}/prompts` | Buat/refresh prompt bundle (`kind=keyframe|motion`) |
| POST | `/scenes/{id}/await` | Tandai scene sebagai "menunggu import" (scene aktif) |
| POST | `/scenes/{id}/assets` | Upload/drag-drop manual |
| POST | `/scenes/{id}/approve` | Approve keyframe/klip |
| POST | `/scenes/{id}/regenerate` | Kembalikan ke pending, simpan versi lama |
| GET | `/imports` | Daftar kandidat import (`?after=<cursor>` untuk polling, `?status=`) |
| POST | `/imports/{id}/assign` | Tempel ke scene tertentu |
| POST | `/imports/{id}/reject` | Tolak |
| POST | `/projects/{id}/voiceover` | Generate TTS (job) atau import audio |
| POST | `/projects/{id}/render` | Render `preview` atau `final` (job) |
| GET | `/jobs/{id}` | Status dan progress |
| POST | `/jobs/{id}/cancel` | Batalkan |
| GET | `/files/{*path}` | Sajikan file dari `data/` |
| GET/PUT | `/settings` | Pengaturan |
| GET | `/health` | Cek backend, ffmpeg, folder watcher |

Format error seragam: `{ "error": { "code": "...", "message": "..." } }`.

## 10. Template Prompt

> Variabel dalam `{kurung}` diisi app. Template disimpan di file terpisah supaya mudah diubah tanpa kompilasi ulang.

### 10.1 Prompt Script (output JSON)

```
Kamu penulis script video affiliate pendek berbahasa Indonesia untuk platform {platform}.

PRODUK
Nama: {product_name}
Keunggulan (hanya gunakan ini, jangan menambah klaim): {benefits}
Harga: {price}
CTA: {cta}

TEMPLATE: {template_name} — struktur: {template_structure}
DURASI TARGET: {duration} detik, jumlah scene {scene_count}, tiap scene 4–8 detik.

ATURAN
- Bahasa santai, natural, tidak berlebihan, tidak ada klaim medis/hasil pasti.
- Jangan membuat testimoni palsu atau angka yang tidak ada di data produk.
- Narasi tiap scene harus muat dalam durasinya (±2,5 kata per detik).
- on_screen_text maksimal 5 kata.
- visual_description fokus pada apa yang terlihat: tindakan karakter, posisi produk, lokasi. Tanpa teks di dalam gambar.

Balas HANYA JSON valid:
{"scenes":[{"idx":1,"duration_sec":6,"narration":"...","on_screen_text":"...","visual_description":"...","camera_motion":"..."}]}
```

### 10.2 Prompt Keyframe (gambar)

```
Gunakan foto referensi karakter terlampir HANYA untuk wajah, bentuk rambut, dan proporsi: PERSIS sama.
Abaikan pakaian pada foto referensi karakter.
Gunakan foto produk terlampir: pertahankan bentuk, warna, dan detail produk PERSIS sama.

Karakter: {identity_prompt}
OUTFIT: {outfit_block}
Produk: {product_name}
Adegan: {visual_description}
Lokasi/latar: {setting}
Bidikan: {camera_framing}, vertikal 9:16, pencahayaan alami, kualitas foto realistis.

Hindari: {negative_notes}, teks atau tulisan di dalam gambar, logo palsu, jari berlebih, wajah berubah.
Beri nama hasil: {expected_filename}
```

### 10.3 Prompt Motion (klip dari keyframe)

```
Animasikan gambar terlampir menjadi klip {duration} detik, vertikal 9:16.
Pertahankan wajah, pakaian, dan produk persis seperti pada gambar awal.
Gerakan: {camera_motion}. Aksi karakter: {action}.
Gerakan natural dan halus, tanpa perubahan bentuk produk, tanpa teks di layar, tanpa suara latar.
```

### 10.4 Aturan Konsistensi Karakter
1. `identity_prompt` selalu disisipkan **kata per kata** (tidak diparafrase).
2. Selalu sertakan 1–3 foto referensi karakter terbaik.
3. Keyframe scene 2+ boleh menyertakan keyframe scene 1 yang sudah di-approve sebagai referensi tambahan.
4. Klip dimulai dari keyframe yang sudah di-approve, bukan text-to-video murni.
5. `outfit_block` diisi sesuai jenis outfit:
   - `wardrobe`: `Pakaian: {outfit.description}. Gunakan foto outfit terlampir sebagai acuan.`
   - `from_product`: `Pakaian: persis seperti produk pada foto produk terlampir. Motif, warna, potongan, dan detail kain tidak boleh berubah.`
6. Outfit sama dalam satu video: sertakan keyframe ter-approve dari scene 1 sebagai referensi dengan instruksi "pakaian dan penampilan sama seperti gambar ini".
7. Scene yang menonjolkan detail kain (close-up motif) boleh memakai foto produk asli + efek Ken Burns, bukan generate ulang.

## 11. Pipeline FFmpeg (garis besar)

> Detail arsitektur eksekusi (RenderPlanner, command builder, progress, encoder) ada di 7.6.

1. **Normalisasi klip**: scale + pad ke 1080×1920, 30 fps, tanpa audio.
2. **Penyesuaian durasi**: potong atau perlambat/perpanjang (`setpts`) agar sesuai `duration_sec` scene. Jika klip lebih pendek dari narasi, bekukan frame terakhir atau pakai efek zoom pelan pada keyframe.
3. **Concat** semua klip.
4. **Audio**: mix voiceover (+ musik latar volume rendah, opsional).
5. **Subtitle ASS + overlay teks** dibakar ke video (`ass` filter dan `drawtext`/ASS styling).
6. **Encode**: H.264 (`-crf 20 -preset veryfast`), AAC 128k, `-movflags +faststart`.
7. Preview: sama tetapi 540×960, `-crf 28`.

Fallback untuk scene yang klip AI-nya gagal: pakai keyframe sebagai gambar diam dengan efek Ken Burns (zoom/pan) selama durasi scene.

## 12. Kebutuhan Non-Fungsional

- **Offline-first**: semua kecuali panggilan Gemini API (opsional) berjalan lokal.
- **Performa**: render preview 30 detik < 60 detik di laptop GTX 1650 Ti / CPU setara (encoding CPU; encoder GPU opsional via NVENC).
- **Ketahanan**: job yang terhenti dilanjutkan saat backend restart (status `running` dikembalikan ke `queued`).
- **Keamanan**: bind ke localhost saja; API key disimpan di OS keychain atau terenkripsi, tidak di log.
- **Backup**: ekspor proyek sebagai satu folder zip (database + aset).
- **Dependensi**: FFmpeg terdeteksi otomatis atau dipilih manual di pengaturan.
- **Logging**: `tracing` ke file, dengan tombol "buka log" di UI.

## 13. Risiko & Mitigasi

| Risiko | Mitigasi |
|---|---|
| Produk berubah bentuk di klip AI | Foto produk sebagai referensi, klip pendek, scene produk memakai foto asli + Ken Burns |
| Wajah karakter bergeser antar scene | `identity_prompt` baku, referensi tetap, start frame dari keyframe ter-approve |
| Baju referensi karakter "bocor" ke hasil, atau baju berubah antar scene | Referensi karakter berbaju polos, identitas dipisah dari outfit, keyframe scene 1 jadi referensi scene lain, prompt "abaikan pakaian pada foto karakter" |
| Motif baju rumit (bunga, tie-dye, renda) berubah di klip | Foto baju asli sebagai referensi, klip pendek, scene detail kain memakai foto produk + Ken Burns |
| Proses backend yatim atau port bentrok | Port acak, handshake stdout, backend keluar saat stdin tertutup, lock file single instance |
| Halaman web lokal menyerang API localhost | Bearer token, tolak header `Origin`, tanpa CORS |
| Riverpod mencoba ulang request gagal tanpa batas | `retry` kustom: hanya `NetworkException`, maks 3x |
| Lisensi FFmpeg saat distribusi | Cek build LGPL/GPL sebelum rilis, atau deteksi FFmpeg milik pengguna |
| Kuota Gemini web habis | Jatah dilihat di UI (catatan manual), keyframe dulu baru klip, fallback gambar diam |
| Kebijakan platform (label AI, klaim) | Toggle label AI default aktif, script hanya memakai klaim dari data produk, tanpa testimoni palsu |
| Nama file hasil unduhan tidak cocok | Penempelan ke scene aktif + panel kandidat import untuk koreksi manual |
| Perubahan UI Gemini | App tidak bergantung pada UI-nya (hanya clipboard dan folder), jadi tahan perubahan |
| Kualitas TTS Indonesia | Trait TTS + opsi import rekaman sendiri |
| Syarat penggunaan hasil AI | Cek ketentuan Gemini/Flow untuk penggunaan komersial sebelum dipakai jualan |

## 14. Rencana Rilis (Milestone)

**M0 — Validasi (3–5 hari, tanpa UI)**
- Workspace Rust (`domain`, `application`, `infrastructure`, `api`) sudah dibuat, tetapi M0 hanya memakai crate `application` + `infrastructure` lewat binary CLI sementara: script (manual/API) → prompt bundle → impor file → FFmpeg merge 2–3 scene.
- Uji manual di Gemini: apakah karakter konsisten dan berapa lama per scene.
- *Selesai bila*: 1 video 20 detik jadi dari CLI.

**M1 — Backend inti (1–2 minggu)**
- Axum + SQLite (SQLx, migrasi), CRUD karakter/produk/proyek/scene, aturan transisi status di `domain`, storage lokal, job queue + worker (progress, cancel, recovery), folder watcher + pipeline import, FFmpeg runner, handshake sidecar (port acak + token), tes `domain`/`application`/`api`.

**M2 — UI Flutter (2 minggu)**
- Fondasi Flutter: Clean Architecture per fitur, Riverpod 3 (codegen), go_router 18 (typed routes, `StatefulShellRoute`), `SidecarController`, `ApiClient` (dio), error mapping.
- Layar karakter (termasuk lemari outfit), produk, proyek, scene planner, panel tahap keyframe/klip dengan tombol copy, grid review, preview player.
- Tes controller dan repository, golden test komponen inti.

**M3 — Audio & overlay (1 minggu)**
- TTS terpilih, subtitle ASS, overlay preset, musik latar.

**M4 — Poles (1 minggu)**
- Template tambahan, duplikasi proyek, ekspor/backup, penanganan error, CI (fmt, clippy, analyze, test), installer Windows (bundle server, FFmpeg, font; cek lisensi FFmpeg).

**M5 — Opsional**
- `GeminiApi` provider (gambar/video berbayar) dengan batas biaya per video, batch, versi mobile.

## 15. Kriteria Penerimaan (v1)

- [ ] Pengguna membuat karakter dan produk, lalu proyek 30 detik dengan template Problem–Solution.
- [ ] Script menghasilkan scene sesuai durasi, dapat diedit.
- [ ] Prompt bundle per scene dapat disalin, dan gambar referensi masuk clipboard.
- [ ] File yang diunduh dari Gemini otomatis muncul di scene yang benar (atau di panel kandidat).
- [ ] Review keyframe dengan approve/regenerate dan riwayat versi.
- [ ] Karakter yang sama dipakai di dua proyek dengan outfit berbeda, dan wajah tetap konsisten.
- [ ] Produk pakaian otomatis memakai outfit dari foto produk; produk non-pakaian memakai outfit dari lemari.
- [ ] Outfit dapat di-override per scene tanpa mengubah scene lain.
- [ ] Render final MP4 1080×1920 dengan voiceover, subtitle, dan overlay teks yang benar ejaannya.
- [ ] Scene tanpa klip otomatis memakai fallback gambar diam bergerak.
- [ ] Seluruh data tersimpan lokal dan bisa diekspor sebagai zip.
- [ ] Backend tidak dapat diakses dari luar mesin lokal: bind `127.0.0.1`, token wajib, request ber-`Origin` browser ditolak.
- [ ] Backend berhenti otomatis saat app Flutter ditutup atau crash (tidak ada proses yatim).
- [ ] Dependency rule terjaga: `domain` Rust tidak bergantung pada crate lain; `domain` Flutter tidak mengimpor `flutter`/`dio`.
- [ ] Aturan transisi status scene diuji di `domain`; `RenderPlanner` diuji tanpa menjalankan FFmpeg.
- [ ] `cargo clippy -D warnings`, `flutter analyze`, dan seluruh tes lulus di CI.

## 16. Pertanyaan Terbuka

1. TTS mana yang dipakai (Piper lokal, Gemini TTS, atau rekam sendiri)? Perlu uji kualitas bahasa Indonesia.
2. Apakah Gem Gemini di akunmu bisa menyimpan referensi karakter untuk generate gambar? Uji di M0.
3. Berapa jatah generate gambar/video harian paket Gemini Pro-mu? Catat saat M0 untuk menentukan jumlah video per hari.
4. Perlu musik latar bawaan (bebas royalti) atau pengguna memilih sendiri?
5. Nama final app.
6. Apakah `sqlx` stabil yang dipakai 0.8.x atau sudah 0.9? Cek rilis saat M1 dimulai (`cargo add sqlx`), dan putuskan sekali.
7. Installer: MSIX atau Inno Setup? Tentukan di M4.
8. FFmpeg disertakan dalam paket atau dipasang pengguna sendiri (soal lisensi dan ukuran)?
