# AffiliateClip (ClipForge Affiliate)

Aplikasi lokal **offline-first** untuk membuat video affiliate pendek vertikal **9:16** (TikTok / Shopee Video / Instagram Reels) dengan **karakter AI yang konsisten** dan **biaya API Rp0** (mode default semi-otomatis dengan Gemini web, plus dukungan opsional Gemini Text API).

Dibangun dengan **Flutter** (responsif untuk Mobile, Tablet, dan Desktop) dan **Backend Rust** (Hexagonal / Clean Architecture + Axum + SQLite + FFmpeg).

---

## Fitur Utama

- **Karakter & Lemari Outfit Konsisten**
  - Memisahkan identitas wajah (`identity_prompt`) dari pakaian.
  - **Lemari Outfit** per karakter (`wardrobe`) serta deteksi otomatis **`is_wearable` (`from_product`)** untuk produk pakaian agar motif/potongan baju mengikuti foto produk.
  - Referensi keyframe Scene 1 otomatis disertakan pada Scene 2+ untuk menjaga konsistensi wajah dan pakaian.
- **Katalog Produk Affiliate**
  - Menyimpan foto produk, daftar keunggulan/klaim resmi (`claims_allowed`), harga, CTA, dan platform tujuan.
- **Alur Produksi 5 Tahap (Linear & Bebas Navigasi)**
  1. **Script**: Mode **Manual (Rp0)** (auto-generate prompt + impor JSON) atau **Gemini Text API**, lengkap dengan **Editor Scene inline** (edit, tambah, hapus, drag-reorder, penghitung maksimal 5 kata `on_screen_text`).
  2. **Keyframe**: Prompt generator per scene, **Folder Watcher** otomatis (`notify` + SHA-256), **Drag & Drop**, **Unggah Manual**, **Approve / Regenerate**, **Bandingkan Scene 1**, dan **Riwayat Versi**.
  3. **Klip**: Prompt motion dari keyframe ter-approve + **Toggle Ken Burns Fallback** otomatis bila klip video AI tidak dibuat.
  4. **Audio**: **Voiceover TTS Neural Indonesia** (`edge-tts`: `id-ID-GadisNeural` / `id-ID-ArdiNeural`, fallback Windows SAPI), **Impor Rekaman Sendiri**, **Impor Musik Latar**, dan auto-sync langsung ke preview.
  5. **Render & Export**: **Video Player 9:16 asli (`media_kit`)** terintegrasi, timeline multi-track (*Video*, *Narration*, *Harmony*), burning subtitle **ASS** + overlay teks + toggle label *"Konten dibuat dengan AI"*, **Preview 540p**, dan **Export Final 1080p (H.264/NVENC + AAC)**.
- **Desain Gelap Obsidian & Responsif**
  - Palet warna: `#191719` (Obsidian), `#232124` (Surface), `#F68540` (Solar Orange), `#4492F1` (Electric Blue), `#474546` (Charcoal), `#FFFFFF` (Pure White).
  - Adaptif di **Mobile** (`<600px`, floating bottom dock & bottom sheet), **Tablet** (`600–1100px`, compact rail), dan **Desktop** (`≥1100px`, expandable rail & layout multi-kolom).
- **Keamanan Lokal & Penyimpanan Aman**
  - Backend hanya bind ke `127.0.0.1`, wajib `Authorization: Bearer <token>`, menolak header `Origin` browser (anti-CSRF lokal), dan otomatis keluar saat proses induk ditutup (`--sidecar`).
  - API key Gemini disimpan aman di **Windows Credential Manager (`keyring`)** dan **`flutter_secure_storage`**.

---

## Arsitektur Monorepo

```text
clipforgeaffiliate/
├─ app/                       # Flutter Clean Architecture (Riverpod 3, go_router 18, Dio, media_kit)
│  ├─ lib/
│  │  ├─ core/                # Theme tokens, router, network, sidecar, secure storage, shared widgets
│  │  └─ features/            # projects, characters, products, imports, settings, setup
│  └─ test/                   # Widget tests
├─ backend/                   # Cargo Workspace (Hexagonal / Clean Architecture)
│  ├─ crates/
│  │  ├─ domain/              # Entitas murni, value objects, aturan transisi status, port traits
│  │  ├─ application/         # Use cases, PromptBuilder, RenderPlanner, JobService, ImportService
│  │  ├─ infrastructure/      # SQLx SQLite (WAL), LocalStorage, FFmpeg, notify watcher, TTS, Gemini
│  │  └─ api/                 # Binary `affiliateclip-server` (Axum 0.8 REST /api/v1)
│  ├─ migrations/             # SQLite migrations (0001_initial.sql)
│  └─ prompts/                # Template prompt (script.txt, keyframe.txt, motion.txt)
├─ scripts/
│  └─ doctor.ps1              # Cek kelengkapan environment PC
├─ build.ps1                  # Build, start/restart, stop, dan status manager (PowerShell)
├─ PRD (1).md                 # Product Requirements Document (v0.3)
└─ DESIGN (1).md              # Design System & Routing Specification (v0.2)
```

---

## Prasyarat

- **Flutter SDK** `>= 3.40` (Dart `>= 3.10`)
- **Rust & Cargo** `>= 1.85`
- **FFmpeg & FFprobe** tersedia di `PATH`
- *(Opsional, disarankan)* **`edge-tts`** (`pip install edge-tts`) untuk suara neural bahasa Indonesia (`id-ID-GadisNeural` / `id-ID-ArdiNeural`)
- *(Opsional)* GPU NVIDIA untuk akselerasi encoding `h264_nvenc`

Cek kesiapan lingkungan PC:
```powershell
.\scripts\doctor.ps1
```

---

## Cara Menjalankan

### Menggunakan `build.ps1` (Disarankan — Windows)
```powershell
# 1. Build penuh Rust + Flutter & nyalakan backend (port default 47890)
.\build.ps1

# 2. Build/start backend + langsung jalankan aplikasi Flutter Windows
.\build.ps1 -RunApp

# 3. Start cepat tanpa rebuild Rust + jalankan Flutter
.\build.ps1 -SkipBuild -RunApp

# 4. Uji tampilan responsif Mobile/Tablet di Chrome
.\build.ps1 -SkipBuild -RunApp -Device chrome

# 5. Build bundle rilis Windows (otomatis menyalin sidecar affiliateclip-server.exe)
.\build.ps1 -BuildApp

# Cek status layanan / hentikan semua layanan
.\build.ps1 -Status
.\build.ps1 -Stop
```

### Menjalankan Test
```powershell
.\build.ps1 -Only test
```
Atau secara manual:
```powershell
cd backend && cargo test
cd ../app && flutter analyze --no-fatal-infos && flutter test
```

---

## Ringkasan API Backend (`/api/v1`)

Seluruh endpoint (kecuali `GET /api/v1/health`) memerlukan header `Authorization: Bearer <token>`:

| Resource | Endpoint |
|---|---|
| Health & Settings | `GET /health`, `GET/PUT /settings` |
| Karakter & Outfit | `GET/POST /characters`, `GET/PUT/DELETE /characters/{id}`, `POST /characters/{id}/refs`, `GET/POST /characters/{id}/outfits`, `PUT/DELETE /outfits/{id}`, `POST /outfits/{id}/refs` |
| Produk | `GET/POST /products`, `GET/PUT/DELETE /products/{id}`, `POST /products/{id}/photos` |
| Proyek | `GET/POST /projects`, `GET/PUT/DELETE /projects/{id}`, `POST /projects/{id}/duplicate`, `GET /projects/{id}/export-zip` |
| Script & Scene | `POST /projects/{id}/script`, `POST /projects/{id}/script/import`, `GET/PUT /projects/{id}/scenes`, `PUT /scenes/{id}/outfit`, `PUT /scenes/{id}/fallback` |
| Keyframe & Klip | `POST /scenes/{id}/prompts`, `POST /scenes/{id}/await`, `GET/POST /scenes/{id}/assets`, `POST /scenes/{id}/approve`, `POST /scenes/{id}/regenerate` |
| Audio, Render & Job | `POST /projects/{id}/voiceover`, `POST /projects/{id}/voiceover/upload`, `POST /projects/{id}/music`, `POST /projects/{id}/render`, `GET /jobs`, `GET /jobs/{id}`, `POST /jobs/{id}/cancel` |
| Import & File | `GET /imports`, `POST /imports/{id}/assign`, `POST /imports/{id}/reject`, `GET /files/{*path}` (mendukung HTTP Range) |

---

## Data Lokal & Backup

Seluruh database dan aset tersimpan lokal di `%LOCALAPPDATA%\AffiliateClip\`:
- `app.db` (SQLite WAL + cadangan otomatis `app.db.bak`)
- `logs/` (rotasi log harian `tracing`)
- `data/characters/`, `data/products/`, `data/projects/`, `data/inbox/`
