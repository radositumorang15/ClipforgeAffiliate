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

## Prasyarat & Panduan Instalasi di PC Baru (termasuk Laptop GTX 1650 Ti)

Jika kamu memindahkan atau meng-clone project ini ke PC/laptop baru (misalnya **Windows 10/11 dengan NVIDIA GTX 1650 Ti 4GB**), pasang daftar berikut terlebih dahulu:

### 1. Installer Wajib (Build & Run dari Source)
Jalankan PowerShell sebagai Administrator (atau install manual lewat link resmi):

```powershell
# Git
winget install --id Git.Git -e

# Rust & Cargo (pilih default MSVC saat installer berjalan)
winget install --id Rustlang.Rustup -e

# Visual Studio Build Tools 2022 (WAJIB untuk compile Flutter Windows & Rust MSVC)
# Saat installer terbuka, centang workload: "Desktop development with C++"
winget install --id Microsoft.VisualStudio.2022.BuildTools -e

# Flutter SDK (atau ekstrak zip dari https://docs.flutter.dev/get-started/install/windows)
winget install --id Google.Flutter -e

# FFmpeg & FFprobe (wajib untuk render 9:16, Ken Burns, & subtitle ASS)
winget install --id Gyan.FFmpeg -e

# Python 3.12 + edge-tts (untuk Voiceover TTS Neural Bahasa Indonesia Rp0)
winget install --id Python.Python.3.12 -e
```

Setelah Python terpasang, tutup-buka PowerShell lalu install `edge-tts`:
```powershell
pip install edge-tts
```

### 2. Ketentuan Khusus Laptop GTX 1650 Ti (4GB VRAM)
- **Driver NVIDIA**: Pastikan driver Game Ready / Studio versi terbaru terpasang agar `nvidia-smi` dan encoder `h264_nvenc` terdeteksi.
- **Encoding Video**:
  - Default aplikasi memakai **`libx264` (CPU)** agar ringan di GPU 4GB dan hemat VRAM (render preview 30 dtk ± 15–40 detik).
  - Encoder GPU **`h264_nvenc`** opsional — GTX 1650 Ti mendukung NVENC (Turing), aman dipakai untuk render 1080p cepat.
- **Performa UI**: `BackdropFilter` hanya dipakai terbatas di `GlassPill` & `StageDock` sehingga tetap mulus 60fps di GTX 1650 Ti.
- **Visual C++ Redistributable**: Jika hanya menjalankan hasil **bundle rilis** (`.\build.ps1 -BuildApp`) tanpa Flutter/Rust SDK, PC target cukup memiliki **Visual C++ Redistributable x64**, **FFmpeg**, dan **`edge-tts`** (opsional).

### 3. Clone, Cek Lingkungan & Jalankan di PC Baru
```powershell
git clone https://github.com/radositumorang15/ClipforgeAffiliate.git
cd ClipforgeAffiliate

# 1. Cek semua tool (Flutter, Rust, FFmpeg, FFprobe, NVIDIA GPU)
.\scripts\doctor.ps1

# 2. Build Rust + Flutter & jalankan aplikasi
.\build.ps1 -RunApp
```

### 4. Membuat Paket Rilis Portable / Installer Windows (Opsional)
Jika ingin memindahkan aplikasi jadi tanpa perlu install Flutter/Rust di PC GTX 1650 Ti:
```powershell
.\build.ps1 -BuildApp
```
Hasil bundle siap pakai ada di `app\build\windows\x64\runner\Release\` (sudah termasuk `affiliateclip.exe`, `affiliateclip-server.exe`, dan DLL `media_kit`). Folder `Release` tersebut bisa langsung di-zip atau dibungkus memakai **Inno Setup** menjadi installer `.exe`.

> **Catatan Lisensi FFmpeg**: Sebelum distribusi publik, pastikan build FFmpeg yang disertakan sesuai lisensi (LGPL vs GPL), atau biarkan pengguna memasang FFmpeg sendiri lewat `winget install Gyan.FFmpeg`.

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
