import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/platform/secure_storage_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/job_progress_dialog.dart';
import '../../projects/presentation/providers.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key, required this.section});
  final String section;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _watchFolderCtrl = TextEditingController();
  final _ffmpegPathCtrl = TextEditingController();
  final _geminiKeyCtrl = TextEditingController();
  final _geminiModelCtrl = TextEditingController(text: 'gemini-3.8-flash');
  bool _saving = false;
  bool _obscureKey = true;
  bool _testingKey = false;
  bool? _testSuccess;
  String? _testMessage;
  bool _backupBusy = false;
  String? _backupResult;
  bool _initialized = false;

  static const _sections = [
    ('general', 'Umum', Icons.tune_rounded),
    ('folders', 'Folder & Watcher', Icons.folder_outlined),
    ('providers', 'Provider AI', Icons.key_rounded),
    ('voice', 'Voiceover TTS', Icons.record_voice_over_outlined),
    ('styles', 'Gaya Subtitle', Icons.subtitles_outlined),
    ('storage', 'Penyimpanan', Icons.storage_rounded),
    ('about', 'Tentang & Health', Icons.info_outline_rounded),
  ];

  @override
  void dispose() {
    _watchFolderCtrl.dispose();
    _ffmpegPathCtrl.dispose();
    _geminiKeyCtrl.dispose();
    _geminiModelCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(Map<String, String> updates) async {
    setState(() => _saving = true);
    try {
      final secure = ref.read(secureStorageProvider);
      if (updates.containsKey('gemini_api_key')) {
        final keyVal = updates['gemini_api_key']!.trim();
        if (keyVal.isEmpty) {
          await secure.deleteGeminiApiKey();
        } else {
          await secure.saveGeminiApiKey(keyVal);
        }
      }

      final repo = await ref.read(projectRepositoryProvider.future);
      await repo.putSettings(updates);
      if (updates.containsKey('gemini_api_key')) {
        _geminiKeyCtrl.clear();
      }
      ref.invalidate(settingsProvider);
      ref.invalidate(healthProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pengaturan disimpan aman!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _testGeminiConnection() async {
    setState(() {
      _testingKey = true;
      _testSuccess = null;
      _testMessage = null;
    });
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      // Save model first if changed
      if (_geminiKeyCtrl.text.trim().isNotEmpty) {
        await _save({
          'gemini_api_key': _geminiKeyCtrl.text.trim(),
          'gemini_model': _geminiModelCtrl.text.trim(),
        });
      } else if (_geminiModelCtrl.text.trim().isNotEmpty) {
        await repo.putSettings({'gemini_model': _geminiModelCtrl.text.trim()});
      }
      final res = await repo.testGeminiConnection();
      if (mounted) {
        setState(() {
          _testingKey = false;
          if (res['status'] == 'connected') {
            _testSuccess = true;
            _testMessage =
                res['message'] as String? ?? 'Koneksi berhasil ke Gemini API!';
          } else {
            _testSuccess = false;
            _testMessage =
                res['error'] as String? ?? 'Koneksi gagal. Periksa API key atau model.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _testingKey = false;
          _testSuccess = false;
          _testMessage = '$e';
        });
      }
    }
  }

  Future<void> _exportFullBackupZip() async {
    setState(() {
      _backupBusy = true;
      _backupResult = null;
    });
    try {
      final res = await runWithLoadingDialog<Map<String, dynamic>>(
        context,
        message: 'Mengemas database, karakter, produk, proyek & semua foto ke ZIP...',
        action: () async {
          final repo = await ref.read(projectRepositoryProvider.future);
          return repo.exportFullBackup();
        },
      );
      if (!mounted) return;
      final zipPath = res['zip_path'] as String? ?? '';
      final sizeMb = ((res['size_bytes'] as num? ?? 0) / (1024 * 1024)).toStringAsFixed(1);
      final msg =
          'Backup ZIP berhasil disimpan ($sizeMb MB)!\n'
          'Lokasi: $zipPath\n'
          'Isi: ${res['characters']} Karakter, ${res['outfits']} Outfit, '
          '${res['products']} Produk, ${res['projects']} Proyek, '
          '${res['files_count']} file foto/video/audio.';
      setState(() => _backupResult = msg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup disimpan ke Downloads (${res['filename']})')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuat backup ZIP: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _importFullBackupZip() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    final zipPath = picked.firstOrNull?.path;
    if (zipPath == null || !mounted) return;

    setState(() {
      _backupBusy = true;
      _backupResult = null;
    });
    try {
      final res = await runWithLoadingDialog<Map<String, dynamic>>(
        context,
        message: 'Mengekstrak foto, karakter, produk & memulihkan database dari ZIP...',
        action: () async {
          final repo = await ref.read(projectRepositoryProvider.future);
          return repo.importFullBackup(zipPath);
        },
      );
      if (!mounted) return;
      ref.invalidate(projectsListProvider);
      ref.invalidate(charactersListProvider);
      ref.invalidate(productsListProvider);
      ref.invalidate(settingsProvider);
      ref.invalidate(healthProvider);

      final msg =
          'Backup berhasil dipulihkan ke PC ini!\n'
          'Masuk: ${res['characters']} Karakter, ${res['outfits']} Outfit, '
          '${res['products']} Produk, ${res['projects']} Proyek, '
          '${res['scenes']} Scene, ${res['files_restored']} file foto/video/audio.';
      setState(() => _backupResult = msg);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Semua karakter, produk, proyek & foto berhasil dipulihkan!'),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal impor backup ZIP: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsProvider);
    final healthAsync = ref.watch(healthProvider);
    final pad = context.pagePadding;
    final isDesktop = context.isDesktop;

    settingsAsync.whenData((data) {
      if (!_initialized) {
        final map = (data['settings'] as Map<String, dynamic>? ?? {});
        _watchFolderCtrl.text = (map['watch_folder'] ?? '').toString();
        _ffmpegPathCtrl.text = (map['ffmpeg_path'] ?? '').toString();
        _geminiModelCtrl.text = (map['gemini_model'] ?? 'gemini-2.5-flash')
            .toString();
        _initialized = true;
      }
    });

    final navList = _sections.map((s) {
      final active = widget.section == s.$1;
      return ListTile(
        leading: Icon(
          s.$3,
          color: active ? AppColors.pureWhite : AppColors.textSecondary,
          size: 20,
        ),
        title: Text(
          s.$2,
          style: AppTypography.label.copyWith(
            color: active ? AppColors.pureWhite : AppColors.textSecondary,
          ),
        ),
        selected: active,
        selectedTileColor: AppColors.surfacePressed,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onTap: () => context.go('/settings/${s.$1}'),
      );
    }).toList();

    final body = _buildSectionContent(settingsAsync, healthAsync);

    return Padding(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pengaturan', style: AppTypography.pageTitle),
          const SizedBox(height: 16),
          if (!isDesktop) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _sections.map((s) {
                  final active = widget.section == s.$1;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(s.$2),
                      selected: active,
                      onSelected: (_) => context.go('/settings/${s.$1}'),
                      selectedColor: AppColors.pureWhite,
                      labelStyle: AppTypography.label.copyWith(
                        color: active
                            ? AppColors.obsidian
                            : AppColors.textSecondary,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(child: SingleChildScrollView(child: body)),
          ] else
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 230, child: ListView(children: navList)),
                  const SizedBox(width: 24),
                  Expanded(child: SingleChildScrollView(child: body)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSectionContent(
    AsyncValue<Map<String, dynamic>> settingsAsync,
    AsyncValue<dynamic> healthAsync,
  ) {
    final keySet = settingsAsync.asData?.value['gemini_api_key_set'] == true;
    final keyMasked = settingsAsync.asData?.value['gemini_api_key_masked']
        ?.toString();

    return Container(
      constraints: const BoxConstraints(maxWidth: 640),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.strokeSubtle),
      ),
      child: switch (widget.section) {
        'folders' => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Folder Import & FFmpeg', style: AppTypography.sectionTitle),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _watchFolderCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Folder Downloads Watcher',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SecondaryButton(
                  label: 'Pilih',
                  onPressed: () async {
                    final uri = await FilePicker.pickDirectory();
                    if (uri != null) {
                      final path = uri.isScheme('file')
                          ? uri.toFilePath()
                          : uri.toString();
                      setState(() => _watchFolderCtrl.text = path);
                    }
                  },
                ),
              ],
            ),
            if (!kIsWeb && Platform.isWindows) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(
                    Icons.download_for_offline_outlined,
                    size: 17,
                  ),
                  label: const Text('Pakai Folder Downloads Windows (1-klik)'),
                  onPressed: () {
                    final home = Platform.environment['USERPROFILE'];
                    if (home != null && home.isNotEmpty) {
                      final dl = '$home\\Downloads';
                      setState(() => _watchFolderCtrl.text = dl);
                      _save({'watch_folder': dl});
                    }
                  },
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _ffmpegPathCtrl,
              decoration: const InputDecoration(
                labelText: 'Path FFmpeg (kosongkan untuk deteksi otomatis)',
                hintText: 'ffmpeg',
              ),
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'Simpan Folder',
              loading: _saving,
              onPressed: () => _save({
                'watch_folder': _watchFolderCtrl.text.trim(),
                'ffmpeg_path': _ffmpegPathCtrl.text.trim(),
              }),
            ),
          ],
        ),
        'providers' => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Provider Gemini Teks (Opsional)',
              style: AppTypography.sectionTitle,
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: (keySet ? AppColors.signalGreen : AppColors.charcoalMid)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                border: Border.all(
                  color: keySet
                      ? AppColors.signalGreen
                      : AppColors.strokeSubtle,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    keySet
                        ? Icons.verified_user_rounded
                        : Icons.key_off_rounded,
                    color: keySet ? AppColors.signalGreen : AppColors.textMuted,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          keySet
                              ? 'API Key Tersimpan Aman (tidak perlu diisi ulang)'
                              : 'Belum ada API Key — mode Manual Rp0 tetap aktif',
                          style: AppTypography.label.copyWith(
                            color: keySet
                                ? AppColors.signalGreen
                                : AppColors.pureWhite,
                          ),
                        ),
                        if (keySet && keyMasked != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Key aktif: $keyMasked (Secure Storage + OS Keyring)',
                            style: AppTypography.promptMono.copyWith(
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (keySet)
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => _save({'gemini_api_key': ''}),
                      child: Text(
                        'Hapus Key',
                        style: AppTypography.label.copyWith(
                          color: AppColors.dangerRed,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _geminiKeyCtrl,
              obscureText: _obscureKey,
              decoration: InputDecoration(
                labelText: keySet
                    ? 'Ganti Gemini API Key (opsional)'
                    : 'Google Gemini API Key (Aman di OS Keyring)',
                hintText: keySet
                    ? 'Kosongkan jika tetap memakai key tersimpan'
                    : 'Masukkan kunci Gemini API Anda...',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureKey ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    size: 18,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _geminiModelCtrl,
              decoration: const InputDecoration(
                labelText: 'Model Gemini (Default Free Tier: gemini-3.8-flash)',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                'gemini-3.8-flash',
                'gemini-3.6-flash',
                'gemini-3.5-flash-lite',
                'gemini-3.1-flash-lite',
              ]
                  .map(
                    (m) => ActionChip(
                      label: Text(
                        m,
                        style: AppTypography.caption.copyWith(
                          color: _geminiModelCtrl.text == m
                              ? AppColors.obsidian
                              : AppColors.pureWhite,
                          fontWeight: _geminiModelCtrl.text == m
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      backgroundColor: _geminiModelCtrl.text == m
                          ? AppColors.pureWhite
                          : AppColors.obsidian,
                      side: const BorderSide(color: AppColors.strokeSubtle),
                      onPressed: () =>
                          setState(() => _geminiModelCtrl.text = m),
                    ),
                  )
                  .toList(),
            ),
            if (_testMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (_testSuccess == true
                          ? AppColors.signalGreen
                          : AppColors.dangerRed)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                  border: Border.all(
                    color: _testSuccess == true
                        ? AppColors.signalGreen
                        : AppColors.dangerRed,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _testSuccess == true
                          ? Icons.check_circle_rounded
                          : Icons.error_outline_rounded,
                      color: _testSuccess == true
                          ? AppColors.signalGreen
                          : AppColors.dangerRed,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _testMessage!,
                        style: AppTypography.caption.copyWith(
                          color: AppColors.pureWhite,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                PrimaryButton(
                  label: 'Simpan Provider',
                  loading: _saving,
                  onPressed: () => _save({
                    if (_geminiKeyCtrl.text.trim().isNotEmpty)
                      'gemini_api_key': _geminiKeyCtrl.text.trim(),
                    'gemini_model': _geminiModelCtrl.text.trim(),
                  }),
                ),
                SecondaryButton(
                  label: _testingKey ? 'Menguji...' : 'Uji Koneksi',
                  icon: Icons.play_circle_outline_rounded,
                  accentColor: AppColors.electricBlue,
                  onPressed: (_testingKey || (!keySet && _geminiKeyCtrl.text.trim().isEmpty))
                      ? null
                      : _testGeminiConnection,
                ),
              ],
            ),
          ],
        ),
        'storage' => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Backup & Migrasi PC (.ZIP)',
              style: AppTypography.sectionTitle,
            ),
            const SizedBox(height: 8),
            Text(
              'Unduh seluruh database beserta semua foto karakter, wardrobe/outfit, foto produk, proyek, keyframe, klip, dan audio ke dalam 1 file ZIP. Unggah file ZIP tersebut di PC lain agar seluruh data & gambar langsung masuk otomatis (API key tidak ikut diekspor demi keamanan).',
              style: AppTypography.bodySmall,
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                PrimaryButton(
                  label: 'Download Semua Data (.ZIP)',
                  icon: Icons.archive_rounded,
                  loading: _backupBusy,
                  onPressed: _exportFullBackupZip,
                ),
                SecondaryButton(
                  label: 'Impor / Pulihkan dari ZIP',
                  icon: Icons.unarchive_rounded,
                  accentColor: AppColors.solarOrange,
                  onPressed: _backupBusy ? null : _importFullBackupZip,
                ),
              ],
            ),
            if (_backupResult != null) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.signalGreen.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                  border: Border.all(color: AppColors.signalGreen),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.signalGreen,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SelectableText(
                        _backupResult!,
                        style: AppTypography.caption.copyWith(
                          color: AppColors.pureWhite,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        'about' => healthAsync.when(
          data: (h) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Status Backend & FFmpeg',
                style: AppTypography.sectionTitle,
              ),
              const SizedBox(height: 12),
              Text(
                'Backend: v${h.backendVersion} (API v${h.apiVersion})',
                style: AppTypography.body,
              ),
              const SizedBox(height: 6),
              Text(
                'FFmpeg: ${h.ffmpegAvailable ? "Tersedia (${h.ffmpegVersion})" : "Tidak ditemukan"}',
                style: AppTypography.body.copyWith(
                  color: h.ffmpegAvailable
                      ? AppColors.signalGreen
                      : AppColors.dangerRed,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Folder Watcher: ${h.watcherActive ? h.watchFolder : "Belum aktif"}',
                style: AppTypography.bodySmall,
              ),
            ],
          ),
          loading: () => const SkeletonBox(height: 90),
          error: (e, _) => Text('Backend tidak terjangkau: $e'),
        ),
        _ => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pengaturan ${widget.section.toUpperCase()}',
              style: AppTypography.sectionTitle,
            ),
            const SizedBox(height: 10),
            Text(
              'Tema Gelap Obsidian (#191719) aktif sebagai standar AffiliateClip v1. Gunakan tombol di bawah untuk mengulang Setup Awal.',
              style: AppTypography.bodySmall,
            ),
            const SizedBox(height: 16),
            SecondaryButton(
              label: 'Buka Setup Awal',
              icon: Icons.rocket_launch_outlined,
              onPressed: () => context.go('/setup'),
            ),
          ],
        ),
      },
    );
  }
}
