# DESIGN.md — AffiliateClip (nama sementara)

Design system, rencana halaman, dan routing untuk app **Flutter desktop (Windows)** yang terhubung ke backend Rust lokal. Dokumen ini mengikuti **PRD.md v0.3** (alur, entitas, endpoint) dan memakai referensi visual: UI editor video gelap dengan Nata Sans, palet `#191719 / #F68540 / #4492F1 / #474546 / #FFFFFF`, kartu radius besar, pill kaca, dan timeline berwarna.

- **Versi**: 0.2 (draft, selaras PRD v0.3)
- **Tanggal**: 11 Desember 2026
- **Platform target**: Windows 10/11 (Flutter desktop). Mobile ditunda (non-goal PRD v1).

---

## 1. Prinsip Desain

1. **Gelap dan fokus ke konten.** Latar obsidian, gambar/video adalah satu-satunya hal yang berwarna kuat. UI hanya memakai aksen secukupnya.
2. **Status selalu terlihat.** Pengguna bekerja bolak-balik antara app dan Gemini di browser. Setiap scene harus jelas: belum dikerjakan, menunggu file, perlu review, atau sudah disetujui.
3. **Satu langkah manual = satu tombol.** Salin prompt, salin gambar, buka Gemini, semuanya terjangkau dalam satu kartu tanpa pindah halaman.
4. **Alur linear, navigasi bebas.** Proyek mengikuti tahapan Script → Keyframe → Klip → Audio → Render, tetapi pengguna boleh meloncat antar tahap.
5. **Hairline, bukan bayangan.** Kedalaman dibuat dengan tingkat permukaan dan garis tepi 1px, bukan drop shadow.
6. **Padat tapi lega di desktop.** Layout multi-kolom, kartu grid, dan panel samping, bukan tata letak mobile yang diperbesar.

## 2. Adaptasi dari Referensi

| Referensi (mobile) | Adaptasi di app desktop |
|---|---|
| Layar *Recent projects* (kartu besar, search, pill durasi) | Halaman `/projects`: grid kartu portrait 9:16 + search + filter status |
| Layar *Onboarding* (gradien biru → obsidian, "3 of 4", Skip) | Halaman `/setup` (first run): cek FFmpeg, folder import, provider |
| Layar *Editor* (preview, ruler, playhead putih, track biru/oranye, 4 tool) | Tahap Audio dan Render: preview di kiri, inspector di kanan, timeline di bawah |
| *Floating dock* 3 tombol | `StageDock` melayang di bawah halaman proyek untuk pindah tahap |
| Pill kaca (durasi, Pro, 1x) | `GlassPill` untuk durasi, status, kecepatan preview |

Token (warna, radius, tipografi) dari dokumen design system sebelumnya dipertahankan. Penambahan: warna fungsional (sukses/bahaya), skala tipografi desktop, status scene, dan komponen khusus alur kerja (Prompt Panel, Awaiting Banner, Import Toast).

## 3. Design Tokens

### 3.1 Warna

| Token | Hex | Peran |
|---|---|---|
| `obsidian` | `#191719` | Kanvas utama, teks di atas pill putih |
| `surfaceElevated` | `#232124` | Kartu, search bar, panel, rail |
| `surfacePressed` | `#2F2D30` | Hover, pressed, item terpilih |
| `charcoalMid` | `#474546` | Border, ikon non-aktif, garis timeline |
| `strokeSubtle` | `#474546` @ 40% | Hairline kontainer |
| `solarOrange` | `#F68540` | Aksen hangat, status *menunggu*, track musik |
| `electricBlue` | `#4492F1` | Aksen interaktif, fokus, status *review*, track narasi |
| `pureWhite` | `#FFFFFF` | Judul, ikon utama, playhead, tombol primer |
| `signalGreen` | `#3DD68C` | Status *disetujui*, sukses (tambahan fungsional) |
| `dangerRed` | `#F2555A` | Error, hapus (tambahan fungsional) |
| `textSecondary` | white @ 65% | Subjudul |
| `textMuted` | white @ 45% | Placeholder, label tick |
| `glassDarkFill` | `#191719` @ 40% | Pill kaca di atas media |
| `glassLightFill` | white @ 16% | Pill kaca terang |
| `glassBorder` | white @ 18% | Garis tepi pill kaca |

**Tombol primer** = latar putih, teks obsidian (kontras tertinggi, seperti pill playhead `00:10`). **Aksen biru** untuk fokus dan elemen interaktif aktif. **Oranye** hanya untuk hal yang menunggu perhatian atau musik/harmony.

### 3.2 Status Scene

| Status | Warna | Arti | Label UI |
|---|---|---|---|
| `pending` | `charcoalMid` (outline) | Belum dikerjakan | Belum |
| `awaiting` | `solarOrange` + dot berdenyut | Menunggu file dari Gemini | Menunggu file |
| `ready` | `electricBlue` | File masuk, perlu review | Perlu review |
| `approved` | `signalGreen` | Disetujui | Siap |
| `failed` | `dangerRed` | Gagal / ditolak | Gagal |

### 3.3 Tipografi

Font: **Nata Sans** (Regular 400, Medium 500, SemiBold 600, ExtraBold 800). Pastikan file font tersedia dan lisensinya mengizinkan dipakai di app; jika tidak, ganti `fontFamily` di satu tempat dengan font geometris serupa (misalnya Manrope), tanpa mengubah komponen lain.

| Style | Ukuran / Bobot | Penggunaan |
|---|---|---|
| `displayTitle` | 32 / 800, ls -0.6 | Judul onboarding, hero |
| `pageTitle` | 24 / 800, ls -0.4 | Judul halaman ("Recent projects") |
| `sectionTitle` | 18 / 800 | Judul seksi/panel |
| `cardTitle` | 15 / 600 | Judul kartu, nama karakter/produk |
| `body` | 14 / 400, h 1.45 | Teks umum |
| `bodySmall` | 12.5 / 400 | Deskripsi sekunder |
| `label` | 13 / 600 | Tombol, pill, tab |
| `caption` | 11 / 400 | Metadata, tick |
| `timecode` | 11 / 800, tabular | `00:16`, `00:10`, `1x` |
| `promptMono` | 12.5 / 400, `Cascadia Mono` | Pratinjau prompt dan JSON |

### 3.4 Spacing, Radius, Garis

- Spacing (grid 4): `xs 4, sm 8, md 12, lg 16, xl 20, xxl 24, xxxl 32`. Padding halaman desktop: 32. Jarak antar kartu: 20.
- Radius: `track 12` (strip, bar track), `control 16` (input, tombol tool, sidebar item), `card 28` (kartu proyek, kanvas preview, dock), `pill 999`.
- Garis: `borderHairline 1px` dengan `strokeSubtle`. Fokus: 2px `electricBlue`.
- Elevasi: tanpa shadow. Tingkat: obsidian (0) → surfaceElevated (1) → surfacePressed (2) → glass (overlay).

### 3.5 Motion

| Token | Nilai |
|---|---|
| `fast` | 120 ms (hover, press) |
| `base` | 180 ms (perubahan state, dock) |
| `slow` | 280 ms (transisi halaman, panel) |
| Kurva | `easeOutCubic`; masuk panel `easeOutQuart` |
| Transisi halaman | Fade + geser 8px vertikal |
| Dot "menunggu" | Pulse skala 1.0–1.4, 1.2 dtk berulang |
| Progress job | Linear, tanpa bounce |

Hormati `MediaQuery.disableAnimations`.

### 3.6 Kode Token (`lib/core/theme/app_tokens.dart`)

```dart
import 'dart:ui';
import 'package:flutter/material.dart';

abstract final class AppColors {
  static const obsidian = Color(0xFF191719);
  static const surfaceElevated = Color(0xFF232124);
  static const surfacePressed = Color(0xFF2F2D30);
  static const charcoalMid = Color(0xFF474546);
  static const strokeSubtle = Color(0x66474546);
  static const solarOrange = Color(0xFFF68540);
  static const electricBlue = Color(0xFF4492F1);
  static const pureWhite = Color(0xFFFFFFFF);
  static const signalGreen = Color(0xFF3DD68C);
  static const dangerRed = Color(0xFFF2555A);

  static const textPrimary = pureWhite;
  static const textSecondary = Color(0xA6FFFFFF);
  static const textMuted = Color(0x73FFFFFF);

  static const glassDarkFill = Color(0x66191719);
  static const glassLightFill = Color(0x29FFFFFF);
  static const glassBorder = Color(0x2EFFFFFF);

  static const onboardingGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.56, 0.78, 1.0],
    colors: [electricBlue, Color(0xFF2D598E), obsidian, obsidian],
  );
}

abstract final class AppDimens {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0;
  static const xl = 20.0, xxl = 24.0, xxxl = 32.0;
  static const radiusTrack = 12.0, radiusControl = 16.0;
  static const radiusCard = 28.0, radiusPill = 999.0;
  static const borderHairline = 1.0;
  static const railCollapsed = 72.0, railExpanded = 240.0;
  static const pagePadding = 32.0;
}

enum SceneStatus { pending, awaiting, ready, approved, failed }

extension SceneStatusStyle on SceneStatus {
  Color get color => switch (this) {
        SceneStatus.pending => AppColors.charcoalMid,
        SceneStatus.awaiting => AppColors.solarOrange,
        SceneStatus.ready => AppColors.electricBlue,
        SceneStatus.approved => AppColors.signalGreen,
        SceneStatus.failed => AppColors.dangerRed,
      };

  String get label => switch (this) {
        SceneStatus.pending => 'Belum',
        SceneStatus.awaiting => 'Menunggu file',
        SceneStatus.ready => 'Perlu review',
        SceneStatus.approved => 'Siap',
        SceneStatus.failed => 'Gagal',
      };
}
```

Konfigurasi font di `pubspec.yaml`:

```yaml
flutter:
  uses-material-design: true
  fonts:
    - family: NataSans
      fonts:
        - asset: assets/fonts/NataSans-Regular.ttf
          weight: 400
        - asset: assets/fonts/NataSans-Medium.ttf
          weight: 500
        - asset: assets/fonts/NataSans-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/NataSans-ExtraBold.ttf
          weight: 800
```

`AppTypography` dan `AppTheme` mengikuti tabel 3.3 dan token 3.6 (Material 3 dark, `scaffoldBackgroundColor: obsidian`, `colorScheme` primary biru, secondary oranye, `InputDecorationTheme` filled `surfaceElevated` dengan hairline). Angka waktu wajib `FontFeature.tabularFigures()`.

## 4. Pustaka Komponen

Semua komponen berada di `lib/core/widgets/`. Setiap komponen punya state: default, hover, pressed, focus, disabled.

### 4.1 Dasar

| Komponen | Spesifikasi |
|---|---|
| `GlassPill` | Pill kaca (blur 10) untuk durasi, status di atas thumbnail, `1x`. Dapat berisi ikon 13px + teks `timecode` |
| `GlassCircleButton` | Bulat 36–40px, blur 12, untuk favorit, perbesar, kembali di atas media |
| `PrimaryButton` | Putih, teks obsidian, tinggi 44, radius pill. Satu per layar sebagai aksi utama |
| `SecondaryButton` | `surfaceElevated` + hairline, teks putih, radius pill |
| `GhostButton` | Tanpa latar, teks `textSecondary`, hover `surfacePressed` |
| `DangerButton` | Hairline merah, teks `dangerRed`; selalu dengan dialog konfirmasi |
| `IconToolButton` | 52px, radius 16, surfaceElevated + hairline (padanan 4 tombol tool referensi) |
| `AppTextField` / `SearchBar` | Filled `surfaceElevated`, radius 16, fokus hairline biru, ikon kiri/kanan |
| `Chip` / `FilterChip` | Pill, aktif = putih/obsidian, non-aktif = surface + hairline |
| `Tabs` | Underline 2px putih, label `label`; dipakai di detail karakter |
| `StatusBadge` | Dot 8px + label, warna dari `SceneStatus` |
| `Toast` | Pill kaca di kanan bawah, auto-hide 4 dtk, dapat berisi aksi ("Pindah", "Urungkan") |
| `ConfirmDialog` | Kartu radius 28, judul `sectionTitle`, aksi primer di kanan |
| `EmptyState` | Ikon 40px `charcoalMid`, judul, deskripsi, 1 tombol primer |
| `SkeletonBox` | Blok `surfaceElevated` dengan shimmer halus |

### 4.2 Navigasi

| Komponen | Spesifikasi |
|---|---|
| `AppShell` | `Row`: `SideRail` + konten. Konten membungkus `TopBar` dan `child` router |
| `SideRail` | 72px (ikon) atau 240px (ikon + label), surfaceElevated, hairline kanan. Item: Proyek, Karakter, Produk, Import (badge jumlah kandidat), Pengaturan. Item aktif: latar `surfacePressed` + indikator 3px putih di kiri |
| `TopBar` | Tinggi 64: judul halaman (kiri), `SearchBar` (tengah, opsional), `JobsIndicator` dan `ImportBell` (kanan) |
| `StageDock` | Dock melayang (radius 28, surfaceElevated + hairline) di bawah halaman proyek: Script · Keyframe · Klip · Audio · Render. Tiap item ikon + label kecil, indikator status (titik) per tahap. Terinspirasi *floating dock* referensi |
| `Breadcrumb` | Pada halaman detail (Karakter › Nama › Lemari) |

### 4.3 Komponen Domain

| Komponen | Spesifikasi |
|---|---|
| `ProjectCard` | Thumbnail 9:16 radius 28, `GlassPill` durasi (kiri atas), tombol favorit (kanan atas), judul + `StatusBadge` + stepper mini 5 titik di bawah. Hover: naik 2px, hairline putih 30% |
| `CharacterCard` | Foto referensi utama radius 28, nama, jumlah outfit (pill), jumlah proyek |
| `ProductCard` | Foto produk, nama, harga, tag `Pakaian` jika `is_wearable` |
| `OutfitTile` | Persegi radius 16, foto outfit, nama, badge `Lemari` atau `Dari produk` |
| `SceneCard` | Kartu scene di grid keyframe/klip: thumbnail 9:16, nomor scene, durasi (pill), `StatusBadge`, outfit chip, aksi cepat |
| `PromptPanel` | Panel utama langkah manual: pratinjau prompt (`promptMono`, 6 baris, bisa dikembangkan), tombol **Salin prompt**, **Salin gambar** (per referensi), **Buka folder referensi**, **Buka Gemini**, dan **Mulai scene ini** (menandai `awaiting`) |
| `ReferenceChip` | Thumbnail 56px radius 12 dengan tombol salin; klik = salin gambar ke clipboard, drag = seret file ke browser |
| `AwaitingBanner` | Banner oranye tipis di atas grid: dot berdenyut + "Menunggu file untuk Scene 3 (keyframe) dari folder Downloads" + tombol "Batal" |
| `ImportCandidateTile` | Thumbnail file baru, nama, ukuran, dropdown "Tempel ke Scene…", tombol Tolak |
| `ImportToast` | Toast otomatis saat file masuk: "File baru → Scene 3" + aksi **Pindah** / **Urungkan** |
| `JobsIndicator` | Pill di TopBar menampilkan job berjalan; klik membuka `JobsPopover` (daftar job, progress, batalkan) |
| `VideoPreviewCanvas` | Kanvas 9:16 radius 28, kontrol putar di bawah, pill kecepatan `1x` |
| `TimelineRuler` | Tick 0s/5s/15s (`caption`, tabular), titik-titik `charcoalMid` |
| `PlayheadPill` | Pill putih teks obsidian (`00:10`) + garis vertikal putih |
| `TimelineTrack` | Bar tinggi 34 radius 12: **video** (strip thumbnail scene), **narasi** (`electricBlue`, ikon mic, waveform), **musik** (`solarOrange`, ikon note, waveform), **subtitle** dan **overlay** (outline `charcoalMid`, isi `surfaceElevated`) |
| `StylePresetCard` | Pratinjau overlay/subtitle (font, warna, badge) untuk dipilih |
| `InspectorPanel` | Panel kanan 320px: properti item terpilih (scene, track, overlay) |

### 4.4 Catatan Implementasi

- `BackdropFilter` hanya dipakai di pill/tombol di atas thumbnail dan di dock, tidak di seluruh layar, supaya ringan di GPU kelas GTX 1650 Ti.
- Salin gambar ke clipboard butuh paket yang mendukung gambar di Windows (misalnya `super_clipboard`). `Clipboard` bawaan Flutter hanya teks.
- Seret file keluar app ke browser (drag-out) memakai paket drag-and-drop desktop; sediakan fallback "Buka folder referensi".
- Putar video memakai `media_kit`. Drag-and-drop file masuk memakai `desktop_drop`. Buka Gemini memakai `url_launcher`.

## 5. Layout & Responsif

```
┌──────┬──────────────────────────────────────────────────────────────┐
│      │ TopBar: judul · search · jobs · import                       │
│ Side ├──────────────────────────────────────────────────────────────┤
│ Rail │                                                              │
│      │   Konten halaman (padding 32)                                │
│      │                                                              │
│      │              [ StageDock ]  (hanya di halaman proyek)        │
└──────┴──────────────────────────────────────────────────────────────┘
```

| Lebar jendela | Perilaku |
|---|---|
| < 1100 (minimum 960×640) | Rail ikon saja, inspector menjadi drawer, grid 2 kolom |
| 1100–1600 | Rail dapat diperluas, grid 3–4 kolom, inspector tetap |
| > 1600 | Grid 5–6 kolom, preview + inspector + timeline sekaligus |

Grid kartu memakai `SliverGridDelegateWithMaxCrossAxisExtent` (lebar maks kartu: 260 untuk 9:16, 320 untuk karakter/produk). Ukuran jendela minimum diset lewat `window_manager`.

## 6. Informasi Arsitektur & Routing

Router: `go_router` 18 dengan `StatefulShellRoute.indexedStack` untuk menu rail dan nested `ShellRoute` untuk workspace proyek (lihat PRD 7.11). Semua path memakai bahasa Inggris, label UI memakai bahasa Indonesia.

### 6.1 Tabel Route

| Route | Halaman | Deskripsi |
|---|---|---|
| `/setup` | `SetupPage` | First-run wizard (di luar shell) |
| `/` | redirect | → `/projects` (atau `/setup` bila belum selesai) |
| `/projects` | `ProjectsPage` | Daftar proyek |
| `/projects/new` | `NewProjectPage` | Wizard buat proyek (dialog penuh) |
| `/projects/:projectId` | redirect | → tahap terakhir yang dibuka |
| `/projects/:projectId/script` | `ScriptStage` | Script dan editor scene |
| `/projects/:projectId/keyframes` | `KeyframesStage` | Grid keyframe + prompt panel |
| `/projects/:projectId/clips` | `ClipsStage` | Grid klip + prompt panel |
| `/projects/:projectId/audio` | `AudioStage` | Voiceover, musik, subtitle |
| `/projects/:projectId/render` | `RenderStage` | Preview timeline dan export |
| `/projects/:projectId/scenes/:sceneId` | `SceneDetailSheet` | Panel detail scene (overlay di atas stage) |
| `/characters` | `CharactersPage` | Daftar karakter |
| `/characters/new` | `CharacterEditPage` | Buat karakter |
| `/characters/:characterId` | `CharacterDetailPage` | Detail; tab lewat `?tab=refs` atau `?tab=wardrobe` |
| `/characters/:characterId/edit` | `CharacterEditPage` | Ubah karakter |
| `/characters/:characterId/outfits/new` | `OutfitEditPage` | Tambah outfit ke lemari |
| `/characters/:characterId/outfits/:outfitId` | `OutfitEditPage` | Ubah outfit |
| `/products` | `ProductsPage` | Daftar produk |
| `/products/new` | `ProductEditPage` | Buat produk |
| `/products/:productId` | `ProductDetailPage` | Detail + proyek terkait |
| `/products/:productId/edit` | `ProductEditPage` | Ubah produk |
| `/imports` | `ImportsPage` | Inbox kandidat import global |
| `/settings` | redirect | → `/settings/general` |
| `/settings/:section` | `SettingsPage` | `general`, `folders`, `providers`, `voice`, `styles`, `storage`, `about` |

### 6.2 Aturan Redirect dan Guard

1. Jika `settings.setup_completed` salah → semua route diarahkan ke `/setup`.
2. `/projects/:id` tanpa tahap → buka tahap berdasarkan `projects.status` (`draft/scripting` → script, `keyframes` → keyframes, dst.).
3. Backend tidak terjangkau (`GET /health` gagal) → overlay layar penuh "Backend tidak berjalan" dengan tombol **Coba lagi** dan **Buka log**.
4. ID tidak ditemukan (404) → `EmptyState` "Proyek tidak ditemukan" + tombol kembali.
5. Tahap yang belum bisa dibuka (mis. Klip sebelum ada keyframe disetujui) tetap dapat diakses, tetapi menampilkan banner "Setujui keyframe dulu" dan menonaktifkan aksi.

### 6.3 Kerangka Router

```dart
final routerProvider = Provider<GoRouter>((ref) {
  final setupDone = ref.watch(setupCompletedProvider);
  return GoRouter(
    initialLocation: '/projects',
    redirect: (context, state) {
      if (!setupDone && state.matchedLocation != '/setup') return '/setup';
      return null;
    },
    routes: [
      GoRoute(path: '/setup', builder: (_, __) => const SetupPage()),
      ShellRoute(
        builder: (_, __, child) => AppShell(child: child),
        routes: [
          GoRoute(path: '/projects', builder: (_, __) => const ProjectsPage(), routes: [
            GoRoute(path: 'new', builder: (_, __) => const NewProjectPage()),
            ShellRoute(
              builder: (_, state, child) =>
                  ProjectWorkspace(id: state.pathParameters['projectId']!, child: child),
              routes: [
                GoRoute(path: ':projectId/script', builder: (_, s) => ScriptStage(id: s.pathParameters['projectId']!)),
                GoRoute(path: ':projectId/keyframes', builder: (_, s) => KeyframesStage(id: s.pathParameters['projectId']!)),
                GoRoute(path: ':projectId/clips', builder: (_, s) => ClipsStage(id: s.pathParameters['projectId']!)),
                GoRoute(path: ':projectId/audio', builder: (_, s) => AudioStage(id: s.pathParameters['projectId']!)),
                GoRoute(path: ':projectId/render', builder: (_, s) => RenderStage(id: s.pathParameters['projectId']!)),
              ],
            ),
          ]),
          GoRoute(path: '/characters', builder: (_, __) => const CharactersPage()),
          // ... characters/:id, outfits, products, imports, settings/:section
        ],
      ),
    ],
  );
});
```

## 7. Spesifikasi Halaman

### 7.1 `/setup` — Setup Awal

- **Tujuan**: memastikan app siap pakai sebelum proyek pertama.
- **Visual**: latar `onboardingGradient`, kartu tengah (radius 28), pill langkah "1 of 4" dan tombol `Skip` seperti referensi onboarding.
- **Langkah**:
  1. Selamat datang + ringkasan alur (judul `displayTitle`).
  2. **FFmpeg**: deteksi otomatis, tombol "Pilih manual", indikator hijau/merah dari `GET /health`.
  3. **Folder import**: pilih folder Downloads yang dipantau; uji dengan "Letakkan file tes".
  4. **Provider** (opsional, bisa Skip): API key Gemini untuk teks, pilihan TTS.
- **Selesai**: `PUT /settings` (`setup_completed=true`) lalu ke `/projects`.

### 7.2 `/projects` — Proyek

- **Tujuan**: titik masuk harian; melihat dan melanjutkan proyek.
- **Layout**: judul "Recent projects" (`pageTitle`) + "View All"; `SearchBar` dengan ikon filter; `FilterChip` status (Semua, Draft, Berjalan, Selesai); grid `ProjectCard`; tombol primer **+ Proyek baru** di kanan atas.
- **Kartu**: thumbnail dari keyframe scene 1 (atau placeholder), durasi, status, stepper 5 tahap, favorit.
- **Aksi kartu** (menu `⋯`): Buka, Duplikat, Ekspor zip, Hapus (konfirmasi).
- **State**: empty ("Belum ada proyek" + CTA), loading (skeleton kartu), error (banner + coba lagi).
- **API**: `GET /projects`, `DELETE /projects/{id}`.

### 7.3 `/projects/new` — Proyek Baru (wizard dialog penuh)

Langkah dengan `Stepper` pill:
1. **Karakter**: pilih `CharacterCard` (atau buat baru inline).
2. **Produk**: pilih `ProductCard` (atau buat baru).
3. **Outfit**: jika produk `is_wearable`, otomatis `from_product` (info: "Baju mengikuti foto produk"); jika bukan, tampilkan lemari karakter (`OutfitTile`).
4. **Gaya**: template (Problem–Solution, Showcase, Review), durasi 15/30/45, bahasa, lokasi/latar.
5. **Ringkasan** + tombol **Buat dan lanjut ke Script**.
- **API**: `POST /projects`, lalu navigasi ke `/projects/:id/script`.

### 7.4 Workspace Proyek (shell)

- **Header**: tombol kembali (`GlassCircleButton`), judul proyek (editable inline), `StatusBadge` proyek, ringkasan biaya waktu ("Scene siap 3/6"), menu `⋯`.
- **Footer**: `StageDock` melayang; indikator titik per tahap (kosong, oranye = menunggu, biru = perlu review, hijau = selesai).
- **Tahap aktif** memengaruhi `AwaitingBanner` global di atas konten.

### 7.5 `/projects/:id/script` — Script

- **Layout**: kiri = ringkasan input (karakter, produk, outfit, template) + tombol **Generate script**; kanan = daftar scene (kartu bisa diurutkan drag).
- **Mode generate**: toggle `API` / `Manual`. Mode manual: tampilkan prompt (10.1 PRD) dengan **Salin prompt**, lalu area **Tempel JSON hasil** + validasi (jumlah scene, field wajib, estimasi durasi vs kata).
- **Editor scene (inline)**: narasi, teks layar (maks 5 kata, penghitung), deskripsi visual, gerak kamera, durasi, outfit override (chip). Tombol tambah/hapus scene.
- **Indikator**: total durasi vs target (pill hijau/oranye jika menyimpang >10%).
- **API**: `POST /projects/{id}/script`, `POST .../script/import`, `GET/PUT /projects/{id}/scenes`, `PUT /scenes/{id}/outfit`.

### 7.6 `/projects/:id/keyframes` — Keyframe

- **Layout**: grid `SceneCard` (portrait) di kiri; **PromptPanel** di kanan (320–400px) untuk scene terpilih.
- **Alur per scene**:
  1. Pilih scene → PromptPanel menampilkan prompt keyframe + `ReferenceChip` (karakter, outfit/produk, keyframe scene 1 untuk konsistensi).
  2. **Salin prompt** / **Salin gambar** → **Buka Gemini** → klik **Mulai scene ini** (status `awaiting`).
  3. File masuk dari Downloads → `ImportToast` + kartu berubah `ready`.
  4. **Setujui** atau **Ulangi** (versi lama disimpan, tersedia di "Riwayat versi").
- **Perbandingan**: tombol "Bandingkan dengan scene 1" (dua gambar berdampingan) untuk cek konsistensi wajah/baju.
- **State kosong per kartu**: placeholder obsidian dengan nomor scene dan ikon unggah; bisa **drag-and-drop** manual.
- **API**: `POST /scenes/{id}/prompts`, `POST /scenes/{id}/await`, `POST /scenes/{id}/assets`, `POST /scenes/{id}/approve`, `POST /scenes/{id}/regenerate`.

### 7.7 `/projects/:id/clips` — Klip

- Struktur sama dengan Keyframe, tetapi:
  - Kartu menampilkan keyframe disetujui sebagai start frame, dan klip bila ada (putar saat hover).
  - PromptPanel menampilkan prompt **motion** dan keyframe sebagai referensi.
  - Opsi per scene **Pakai gambar diam bergerak (Ken Burns)** sebagai fallback tanpa klip AI; ditandai pill `Fallback`.
  - Scene tanpa keyframe disetujui terkunci (banner penjelasan).
- Pemutaran: `VideoPreviewCanvas` di panel kanan atas, prompt di bawahnya.

### 7.8 `/projects/:id/audio` — Audio

- **Layout**: kiri = naskah per scene (narasi + durasi aktual), kanan = pengaturan suara; bawah = `TimelineTrack` narasi (biru) dan musik (oranye) dengan waveform.
- **Voiceover**: pilih provider (TTS Neural Indonesia `Gadis`/`Ardi`, impor rekaman sendiri), kecepatan, jeda antar scene, tombol **Generate TTS AI / Impor Rekaman**, otomatis tersinkron ke preview.
- **Gaya Editing & Pacing**: pilihan chip **Cepat (2.5–3s)**, **Showcase (3–4s)**, dan **Santai (4–5s)** di `InspectorPanel` yang mengatur panjang shot, punch-in, J-cut `0.25s`, karaoke ASS, trim jeda `>0.35s`, serta sidechain ducking musik + room tone.
- **Musik** (opsional): impor file, volume slider (terhubung langsung ke FFmpeg ducking).
- **Subtitle**: pratinjau pembagian baris, dapat diedit; pilih `StylePresetCard`.
- **Peringatan**: narasi lebih panjang dari durasi scene ditandai merah di timeline.
- **API**: `POST /projects/{id}/voiceover`, `GET/PUT /projects/{id}/scenes`.

### 7.9 `/projects/:id/render` — Render dan Export (layar editor)

Mengikuti layar editor referensi:

```
┌───────────────┬──────────────────────────────┬─────────────────────┐
│ Preview 9:16  │  (ruang kosong / info)       │ Inspector (320px)   │
│ (radius 28)   │                              │ - Gaya overlay      │
│ [1x] [↶] [▶]  │                              │ - Teks overlay      │
│               │                              │ - Label AI (toggle) │
├───────────────┴──────────────────────────────┴─────────────────────┤
│ ruler 0s ····· 5s ····· [00:10] ····· 15s                           │
│ Video    [scene1][scene2][scene3][scene4]                           │
│ Narasi   ████ biru + waveform                                       │
│ Musik    ████ oranye + waveform                                     │
│ Teks     [overlay chips]                                            │
├─────────────────────────────────────────────────────────────────────┤
│ [+ Tambah] [Filter] [Potong] [Crop]      [Render preview][Export]   │
└─────────────────────────────────────────────────────────────────────┘
```

- **Timeline**: playhead putih dengan `PlayheadPill`, klik ruler untuk loncat, klik blok scene untuk membuka `InspectorPanel`.
- **Aksi**: **Render preview** (540p cepat), **Export final** (dialog: resolusi, label AI, nama file, folder tujuan).
- **Progress**: job muncul di `JobsIndicator` dan bar progress di tombol; selesai → toast + tombol **Buka folder**.
- **API**: `POST /projects/{id}/render` (`preview|final`), `GET /jobs/{id}`, `POST /jobs/{id}/cancel`, `GET /files/...`.

### 7.10 `/characters` dan Detail

- **List**: grid `CharacterCard`, tombol **+ Karakter**.
- **Detail** (`/characters/:id`): header besar (foto utama, nama, `identity_prompt` dapat disalin). Tab:
  - **Referensi**: grid foto referensi (3–8) dengan penunjuk "pakai baju polos netral", upload drag-and-drop, urutkan, pilih foto utama.
  - **Lemari**: grid `OutfitTile` + tile **+ Outfit**. Setiap outfit: nama, deskripsi, 1–3 foto.
  - **Proyek**: proyek yang memakai karakter ini.
- **Edit** (`/characters/:id/edit`): `identity_prompt` (hint: tanpa menyebut pakaian, validasi kata kunci pakaian dengan peringatan lembut), `negative_notes`.
- **Outfit edit**: nama, deskripsi, foto; jenis `wardrobe`.
- **API**: `/characters`, `/characters/{id}/refs`, `/characters/{id}/outfits`, `/outfits/{id}`, `/outfits/{id}/refs`.

### 7.11 `/products`

- **List**: grid `ProductCard` + filter kategori, tag `Pakaian`.
- **Edit**: nama, kategori, switch **Produk pakaian**, foto (1–5, urut), keunggulan (daftar chip yang dapat diedit), harga, CTA, platform. Teks bantuan: "Hanya keunggulan yang kamu isi di sini yang boleh dipakai di script."
- **Detail**: ringkasan + daftar proyek yang memakai produk.
- **API**: `/products`, `/products/{id}/photos`.

### 7.12 `/imports` — Inbox Import

- **Tujuan**: menangani file dari Downloads yang belum jelas penempatannya.
- **Layout**: grid `ImportCandidateTile`, filter (Baru, Ditempel, Ditolak), tombol **Tempel ke scene aktif** dan **Tolak semua**.
- **Aksi**: dropdown pilih proyek → scene → jenis (keyframe/klip); pratinjau file.
- Badge jumlah "Baru" tampil di rail.
- **API**: `GET /imports`, `POST /imports/{id}/assign`, `POST /imports/{id}/reject`.

### 7.13 `/settings/:section`

| Section | Isi |
|---|---|
| `general` | Bahasa UI, tema (hanya gelap di v1), ukuran rail |
| `folders` | Folder import (watcher), folder data, folder export default |
| `providers` | API key Gemini untuk teks (disimpan aman), pilihan model, tes koneksi |
| `voice` | Provider TTS, kecepatan default, uji suara |
| `styles` | Preset subtitle dan overlay (kelola `StylePresetCard`) |
| `storage` | Pemakaian disk per proyek, bersihkan versi lama, ekspor/impor zip |
| `about` | Versi app, versi backend, status FFmpeg, tombol **Buka log** |

- **API**: `GET/PUT /settings`, `GET /health`.

### 7.14 Overlay Global

- **JobsPopover**: daftar job (jenis, proyek, progress, batalkan).
- **ImportToast**: lihat 4.3.
- **BackendDown overlay**: lihat 6.2.
- **Dialog konfirmasi** untuk semua aksi destruktif.

## 8. Alur Interaksi Kunci

### 8.1 Langkah Manual di Gemini

```
Pilih scene → [Salin prompt] → [Salin gambar] → [Buka Gemini]
→ paste prompt dan gambar, generate, download
→ [Mulai scene ini] sudah ditekan sebelumnya → status awaiting (oranye, berdenyut)
→ file muncul di Downloads → watcher mengimpor → ImportToast
→ kartu scene → ready (biru) → [Setujui] → approved (hijau)
→ otomatis pilih scene berikutnya yang masih pending
```

Aturan UX:
- **Mulai scene ini** juga langsung menyalin prompt (satu klik = prompt di clipboard dan scene `awaiting`).
- Hanya **satu scene `awaiting`** pada satu waktu; memulai scene lain memindahkan statusnya (dengan konfirmasi singkat).
- Jika file masuk tidak cocok (nama tidak memuat `scene_XX` dan tidak ada scene aktif), file masuk ke `/imports` dan badge rail bertambah.
- Setelah **Setujui**, fokus otomatis ke scene berikutnya (Enter untuk lanjut).

### 8.2 Menjaga Konsistensi Karakter di UI

- Di PromptPanel, `ReferenceChip` urut: wajah karakter, outfit/produk, **keyframe scene 1** (setelah disetujui), dengan label peran masing-masing.
- Tombol **Bandingkan** menampilkan scene saat ini berdampingan dengan scene 1.
- Peringatan lembut jika outfit scene berbeda dari outfit proyek ("Scene ini memakai outfit lain").

## 9. State dan Pesan

| Situasi | Perlakuan |
|---|---|
| Kosong | `EmptyState` + 1 CTA yang jelas |
| Memuat | `SkeletonBox` pada ukuran akhir, tanpa spinner penuh layar |
| Error jaringan/backend | Banner merah tipis + **Coba lagi** + **Buka log** |
| Validasi form | Pesan di bawah field, warna `dangerRed`, tidak memakai dialog |
| Job gagal | Item di JobsPopover merah + pesan ringkas + **Ulangi** |
| Aksi destruktif | `ConfirmDialog` dengan nama objek di judul |
| Sukses | Toast 4 dtk, tanpa memblokir |

Nada teks: singkat, bahasa Indonesia santai-sopan ("Scene 3 siap direview", bukan "Operasi berhasil dilakukan").

## 10. Aksesibilitas dan Desktop

- Kontras teks putih di atas obsidian > 15:1; teks `textMuted` hanya untuk info non-kritis.
- Fokus keyboard terlihat (ring biru 2px) pada semua kontrol; urutan tab logis.
- Target klik minimum 36×36 px.
- Status tidak hanya bergantung warna: selalu disertai label atau ikon.
- Tooltip pada semua tombol ikon.

**Pintasan keyboard**

| Pintasan | Aksi |
|---|---|
| `Ctrl+K` | Fokus ke search |
| `Ctrl+N` | Proyek baru |
| `Ctrl+1…5` | Pindah tahap proyek |
| `Ctrl+C` (di scene terpilih) | Salin prompt |
| `Enter` | Setujui scene terpilih (jika `ready`) |
| `Backspace` | Ulangi scene terpilih (dengan konfirmasi) |
| `←` / `→` | Scene sebelumnya / berikutnya |
| `Space` | Putar/jeda preview |
| `Ctrl+Shift+E` | Export |

## 11. Struktur Proyek Flutter

Arsitektur lengkap (Clean Architecture per fitur, Riverpod 3, go_router 18, jaringan, tes) didefinisikan di **PRD.md bagian 7.9 sampai 7.13** dan menjadi acuan utama. Ringkasan untuk lapisan UI:

```
lib/
  core/ (theme, router, network, error, platform, widgets, utils)
  features/<fitur>/
    domain/        # entitas, interface repository, use case (bila ada logika)
    data/          # dto, datasource, mapper, repository impl
    presentation/  # controllers (@riverpod), pages, widgets, providers.dart
```

- Komponen di DESIGN.md bagian 4: komponen umum ke `core/widgets/`, komponen khusus fitur (mis. `PromptPanel`, `SceneCard`) ke `features/<fitur>/presentation/widgets/`.
- Halaman hanya membaca state dari controller Riverpod dan tidak memanggil `dio` atau DTO.
- Router memakai typed routes dan `StatefulShellRoute` sesuai PRD 7.11; tabel route di bagian 6 dokumen ini tetap berlaku.
- Token tema (bagian 3) berada di `core/theme/`.

## 12. Pemetaan Halaman ke Fitur PRD

| Fitur PRD | Halaman / Komponen |
|---|---|
| 6.1 Karakter | `/characters`, detail, edit |
| 6.1b Outfit & Lemari | Tab Lemari, `OutfitTile`, langkah Outfit di wizard, override per scene |
| 6.2 Produk | `/products` |
| 6.3 Proyek & Template | `/projects`, `/projects/new` |
| 6.4 Script & Scene Planner | `ScriptStage` |
| 6.5 Prompt Generator | `PromptPanel` di Keyframe/Klip |
| 6.6 Folder Watcher & Import | `ImportToast`, `/imports`, `AwaitingBanner` |
| 6.7 Review | `SceneCard`, Setujui/Ulangi, Riwayat versi, Bandingkan |
| 6.8 Voiceover | `AudioStage` |
| 6.9 Subtitle & Overlay | `AudioStage` (subtitle), `RenderStage` inspector (overlay) |
| 6.10 Render & Export | `RenderStage`, `JobsIndicator` |
| 6.11 Batch & Duplikasi | Menu kartu proyek (Duplikat); batch ditunda |
| Pengaturan & health | `/settings/*`, overlay BackendDown |

## 13. Urutan Implementasi UI

1. **Fondasi**: tokens, tipografi, tema, komponen dasar, `AppShell`, router, klien API, sidecar.
2. **Data master**: Karakter (+ lemari outfit) dan Produk.
3. **Proyek**: daftar, wizard, workspace shell, `StageDock`.
4. **Alur inti**: Script → Keyframe (`PromptPanel`, watcher, review) → Klip.
5. **Audio dan Render**: timeline, voiceover, subtitle, overlay, export.
6. **Pelengkap**: Imports inbox, Settings, shortcut, poles motion.

## 14. Kriteria Penerimaan Desain

- [ ] Semua layar memakai token (tanpa warna/ukuran hardcode di widget).
- [ ] Setiap layar punya state kosong, memuat, dan error.
- [ ] Seluruh route di bagian 6.1 dapat dibuka dan memuat data dari endpoint PRD yang sesuai.
- [ ] Satu scene dapat dilalui penuh: salin prompt → awaiting → file masuk → review → approved tanpa pindah halaman.
- [ ] Status scene konsisten (warna, label, ikon) di grid, dock, dan timeline.
- [ ] Layar Render menampilkan timeline dengan track video, narasi (biru), musik (oranye), dan playhead putih.
- [ ] Navigasi penuh dapat dipakai dengan keyboard; fokus selalu terlihat.
- [ ] Jendela minimum 960×640 tidak merusak layout.

## 15. Pertanyaan Terbuka

1. Apakah Nata Sans dapat dipakai (file font dan lisensi)? Jika tidak, pilih font pengganti.
2. Apakah clipboard Windows + kolom unggah Gemini web menerima lebih dari satu gambar sekaligus? Uji di M0; jika tidak, andalkan salin per gambar dan drag dari folder.
3. Nama final app (memengaruhi header, ikon, dan teks onboarding).
4. Perlu mode terang? Saat ini ditunda; token sudah dipisah supaya bisa ditambah.
5. Perlu tampilan mobile/tablet setelah desktop stabil?
