import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../projects/presentation/providers.dart';

class SetupPage extends ConsumerStatefulWidget {
  const SetupPage({super.key});

  @override
  ConsumerState<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends ConsumerState<SetupPage> {
  int _step = 0;
  final _watchFolderCtrl = TextEditingController();
  final _geminiKeyCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _watchFolderCtrl.dispose();
    _geminiKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _finishSetup() async {
    setState(() => _saving = true);
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      final updates = <String, String>{'setup_completed': 'true'};
      if (_watchFolderCtrl.text.trim().isNotEmpty) {
        updates['watch_folder'] = _watchFolderCtrl.text.trim();
      }
      if (_geminiKeyCtrl.text.trim().isNotEmpty) {
        updates['gemini_api_key'] = _geminiKeyCtrl.text.trim();
      }
      await repo.putSettings(updates);
      ref.invalidate(settingsProvider);
      if (mounted) context.go('/projects');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan setup: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final healthAsync = ref.watch(healthProvider);
    final isMobile = context.isMobile;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.onboardingGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(context.pagePadding),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top bar: logo + Skip pill (matches Screenshot 1 middle screen)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.glassLightFill,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: const Icon(
                            Icons.auto_awesome_motion_rounded,
                            color: AppColors.pureWhite,
                            size: 22,
                          ),
                        ),
                        GlassPill(
                          label: 'Skip',
                          light: true,
                          onTap: _finishSetup,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Hero / step card (rounded 28 like Screenshot 1)
                    Container(
                      padding: EdgeInsets.all(isMobile ? 20 : 28),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GlassPill(label: '${_step + 1} of 4', light: true),
                          const SizedBox(height: 20),
                          if (_step == 0) ...[
                            Text(
                              'From first cut to final share — edit without limits',
                              style: isMobile
                                  ? AppTypography.pageTitle
                                  : AppTypography.displayTitle,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Buat video affiliate 9:16 dengan karakter AI konsisten, biaya API Rp0, dan perakitan otomatis lewat FFmpeg lokal.',
                              style: AppTypography.body.copyWith(color: AppColors.textSecondary),
                            ),
                          ] else if (_step == 1) ...[
                            Text('Cek FFmpeg Lokal', style: AppTypography.pageTitle),
                            const SizedBox(height: 10),
                            Text(
                              'FFmpeg dibutuhkan untuk normalisasi klip 9:16, burning subtitle ASS, dan export MP4.',
                              style: AppTypography.bodySmall,
                            ),
                            const SizedBox(height: 18),
                            healthAsync.when(
                              data: (h) => Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: (h.ffmpegAvailable
                                          ? AppColors.signalGreen
                                          : AppColors.dangerRed)
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                                  border: Border.all(
                                    color: h.ffmpegAvailable
                                        ? AppColors.signalGreen
                                        : AppColors.dangerRed,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      h.ffmpegAvailable
                                          ? Icons.check_circle_rounded
                                          : Icons.warning_amber_rounded,
                                      color: h.ffmpegAvailable
                                          ? AppColors.signalGreen
                                          : AppColors.dangerRed,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        h.ffmpegAvailable
                                            ? 'FFmpeg siap (${h.ffmpegVersion ?? "terdeteksi"})'
                                            : 'FFmpeg tidak ditemukan. Atur path di Pengaturan nanti.',
                                        style: AppTypography.bodySmall.copyWith(
                                          color: AppColors.pureWhite,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              loading: () => const SkeletonBox(height: 54, radius: 16),
                              error: (e, _) => Text(
                                'Backend belum terhubung: $e',
                                style: AppTypography.bodySmall.copyWith(color: AppColors.dangerRed),
                              ),
                            ),
                          ] else if (_step == 2) ...[
                            Text('Folder Import Downloads', style: AppTypography.pageTitle),
                            const SizedBox(height: 10),
                            Text(
                              'Backend memantau folder ini otomatis. File hasil unduhan Gemini langsung ditempel ke scene aktif.',
                              style: AppTypography.bodySmall,
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _watchFolderCtrl,
                                    decoration: const InputDecoration(
                                      hintText: r'C:\Users\...\Downloads',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SecondaryButton(
                                  label: 'Pilih',
                                  icon: Icons.folder_open_rounded,
                                  onPressed: () async {
                                    final uri = await FilePicker.pickDirectory();
                                    if (uri != null) {
                                      final path =
                                          uri.isScheme('file') ? uri.toFilePath() : uri.toString();
                                      setState(() => _watchFolderCtrl.text = path);
                                    }
                                  },
                                ),
                              ],
                            ),
                          ] else ...[
                            Text('Provider Script (Opsional)', style: AppTypography.pageTitle),
                            const SizedBox(height: 10),
                            Text(
                              'Isi Gemini API Key (free tier teks) untuk generate script otomatis, atau kosongkan untuk mode Manual Rp0.',
                              style: AppTypography.bodySmall,
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _geminiKeyCtrl,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Gemini API Key (opsional)',
                                hintText: 'AIza...',
                              ),
                            ),
                          ],
                          const SizedBox(height: 28),
                          Row(
                            children: [
                              if (_step > 0) ...[
                                SecondaryButton(
                                  label: 'Kembali',
                                  onPressed: () => setState(() => _step--),
                                ),
                                const SizedBox(width: 12),
                              ],
                              Expanded(
                                child: PrimaryButton(
                                  label: _step == 3 ? 'Mulai Buat Video' : 'Lanjut',
                                  loading: _saving,
                                  expanded: true,
                                  onPressed: () {
                                    if (_step < 3) {
                                      setState(() => _step++);
                                    } else {
                                      _finishSetup();
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
