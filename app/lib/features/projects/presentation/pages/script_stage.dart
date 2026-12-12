import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../core/widgets/job_progress_dialog.dart';
import '../../domain/project_entity.dart';
import '../providers.dart';

class ScriptStage extends ConsumerStatefulWidget {
  const ScriptStage({super.key, required this.projectId});
  final String projectId;

  @override
  ConsumerState<ScriptStage> createState() => _ScriptStageState();
}

class _ScriptStageState extends ConsumerState<ScriptStage> {
  String _mode = 'manual';
  String? _manualPrompt;
  String? _apiJobError;
  final _jsonCtrl = TextEditingController();
  bool _loadingPrompt = false;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _mode == 'manual' && _manualPrompt == null) {
        _generate();
      }
    });
  }

  @override
  void dispose() {
    _jsonCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() {
      _loadingPrompt = true;
      _apiJobError = null;
    });
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      final res = await repo.generateScript(widget.projectId, mode: _mode);
      if (_mode == 'manual') {
        setState(() => _manualPrompt = res['prompt']?.toString());
      } else {
        final jobMap = res['job'] as Map<String, dynamic>?;
        final jobId = jobMap?['id']?.toString();
        if (jobId == null || !mounted) return;
        final initialJob = await repo.getJob(jobId);
        if (!mounted) return;
        final doneJob = await showJobProgressDialog(
          context,
          ref: ref,
          initialJob: initialJob,
          title: 'Generate Script via Gemini API',
          subtitle: 'Membuat daftar scene dan narasi otomatis...',
        );
        if (doneJob?.status == 'failed' && mounted) {
          setState(() => _apiJobError = doneJob?.error ?? 'Job generate script gagal');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _apiJobError = '$e');
    } finally {
      if (mounted) setState(() => _loadingPrompt = false);
    }
  }

  Future<void> _importJson() async {
    if (_jsonCtrl.text.trim().isEmpty) return;
    setState(() => _importing = true);
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      await repo.importScript(widget.projectId, _jsonCtrl.text.trim());
      ref.invalidate(projectScenesProvider(widget.projectId));
      ref.invalidate(projectDetailProvider(widget.projectId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Script berhasil diimpor menjadi daftar scene!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _saveUpdatedScenes(List<SceneEntity> updated) async {
    try {
      await runWithLoadingDialog(
        context,
        message: 'Menyimpan perubahan scene...',
        action: () async {
          final repo = await ref.read(projectRepositoryProvider.future);
          final reindexed = [
            for (var i = 0; i < updated.length; i++) updated[i].copyWith(idx: i + 1),
          ];
          await repo.saveScenes(widget.projectId, reindexed);
        },
      );
      ref.invalidate(projectScenesProvider(widget.projectId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Perubahan scene disimpan!')),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _openEditSceneDialog(List<SceneEntity> allScenes, SceneEntity? existing) async {
    final narCtrl = TextEditingController(text: existing?.narration ?? '');
    final overlayCtrl = TextEditingController(text: existing?.onScreenText ?? '');
    final visualCtrl = TextEditingController(text: existing?.visualDescription ?? '');
    final camCtrl = TextEditingController(text: existing?.cameraMotion ?? 'Slow zoom in');
    double dur = existing?.durationSec ?? 5.0;
    String? selectedOutfitId = existing?.outfitId;

    final project = ref.read(projectDetailProvider(widget.projectId)).asData?.value;
    final outfits = project != null
        ? (ref.read(characterOutfitsProvider(project.characterId)).asData?.value ?? [])
        : [];

    final saved = await showDialog<SceneEntity>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final words = overlayCtrl.text.trim().isEmpty
              ? 0
              : overlayCtrl.text.trim().split(RegExp(r'\s+')).length;
          return AlertDialog(
            title: Text(
              existing == null ? 'Tambah Scene Baru' : 'Edit Scene ${existing.idx}',
              style: AppTypography.sectionTitle,
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: narCtrl,
                      maxLines: 3,
                      onChanged: (_) => setDlg(() {}),
                      decoration: InputDecoration(
                        labelText: 'Narasi Voiceover (maks ±2,5 kata/dtk)',
                        helperText: () {
                          final nw = narCtrl.text.trim().isEmpty
                              ? 0
                              : narCtrl.text.trim().split(RegExp(r'\s+')).length;
                          final maxW = (dur * 2.5).floor();
                          return nw > maxW
                              ? '⚠ $nw / $maxW kata — terlalu panjang untuk ${dur.round()}s!'
                              : '$nw / $maxW kata (pas untuk ${dur.round()}s)';
                        }(),
                        helperStyle: TextStyle(
                          color: (narCtrl.text.trim().isNotEmpty &&
                                  narCtrl.text.trim().split(RegExp(r'\s+')).length >
                                      (dur * 2.5).floor())
                              ? AppColors.dangerRed
                              : AppColors.signalGreen,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: overlayCtrl,
                      onChanged: (_) => setDlg(() {}),
                      decoration: InputDecoration(
                        labelText: 'Teks Layar / Overlay (maks 5 kata)',
                        helperText: '$words / 5 kata',
                        helperStyle: TextStyle(
                          color: words > 5 ? AppColors.dangerRed : AppColors.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: visualCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Deskripsi Visual (wajib)'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: camCtrl,
                      decoration: const InputDecoration(labelText: 'Gerak Kamera'),
                    ),
                    const SizedBox(height: 12),
                    Text('Durasi: ${dur.toStringAsFixed(0)} detik (2–12 dtk)',
                        style: AppTypography.label),
                    Slider(
                      value: dur.clamp(2.0, 12.0),
                      min: 2,
                      max: 12,
                      divisions: 10,
                      activeColor: AppColors.electricBlue,
                      onChanged: (v) => setDlg(() => dur = v),
                    ),
                    if (outfits.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String?>(
                        initialValue: selectedOutfitId,
                        decoration: const InputDecoration(
                          labelText: 'Override Outfit Scene (misal polos saat unboxing)',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Ikut outfit default proyek'),
                          ),
                          ...outfits.map(
                            (o) => DropdownMenuItem<String?>(
                              value: o.id,
                              child: Text('Lemari: ${o.name}'),
                            ),
                          ),
                        ],
                        onChanged: (v) => setDlg(() => selectedOutfitId = v),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
              PrimaryButton(
                label: 'Simpan',
                onPressed: () {
                  if (visualCtrl.text.trim().isEmpty || words > 5) return;
                  final entity = existing != null
                      ? existing.copyWith(
                          narration: narCtrl.text.trim(),
                          onScreenText: overlayCtrl.text.trim(),
                          visualDescription: visualCtrl.text.trim(),
                          cameraMotion: camCtrl.text.trim(),
                          outfitId: selectedOutfitId,
                          durationSec: dur,
                        )
                      : SceneEntity(
                          id: const Uuid().v4(),
                          projectId: widget.projectId,
                          idx: allScenes.length + 1,
                          narration: narCtrl.text.trim(),
                          onScreenText: overlayCtrl.text.trim(),
                          visualDescription: visualCtrl.text.trim(),
                          cameraMotion: camCtrl.text.trim(),
                          outfitId: selectedOutfitId,
                          durationSec: dur,
                          keyframeStatus: 'pending',
                          clipStatus: 'pending',
                        );
                  Navigator.pop(ctx, entity);
                },
              ),
            ],
          );
        },
      ),
    );

    if (saved == null) return;
    final list = List<SceneEntity>.from(allScenes);
    if (existing == null) {
      list.add(saved);
    } else {
      final pos = list.indexWhere((s) => s.id == existing.id);
      if (pos >= 0) list[pos] = saved;
    }
    await _saveUpdatedScenes(list);
  }

  @override
  Widget build(BuildContext context) {
    final projectAsync = ref.watch(projectDetailProvider(widget.projectId));
    final scenesAsync = ref.watch(projectScenesProvider(widget.projectId));
    final project = projectAsync.asData?.value;
    final productAsync = project != null
        ? ref.watch(productDetailProvider(project.productId))
        : const AsyncValue.loading();
    final outfits = project != null
        ? (ref.watch(characterOutfitsProvider(project.characterId)).asData?.value ?? [])
        : [];
    final outfitNames = <String, String>{for (final o in outfits) o.id: o.name};
    final hasBenefits = productAsync.asData?.value.benefits.isNotEmpty ?? true;
    final pad = context.pagePadding;
    final isDesktop = context.isDesktop;

    final leftPanel = _buildGeneratorPanel(projectAsync, hasBenefits);
    final rightPanel = _buildScenesList(
      scenesAsync,
      project?.targetDurationSec ?? 30,
      outfitNames,
    );

    if (isDesktop) {
      return Padding(
        padding: EdgeInsets.all(pad),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 400, child: SingleChildScrollView(child: leftPanel)),
            const SizedBox(width: 24),
            Expanded(child: rightPanel),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          leftPanel,
          const SizedBox(height: 20),
          SizedBox(height: 520, child: rightPanel),
        ],
      ),
    );
  }

  Widget _buildGeneratorPanel(AsyncValue<ProjectEntity> projectAsync, bool hasBenefits) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.strokeSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Script Generator', style: AppTypography.sectionTitle),
          const SizedBox(height: 6),
          Text(
            'Pilih mode Manual (Rp0 via chat Gemini) atau API Gemini free tier.',
            style: AppTypography.bodySmall,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Text('Manual (Rp0)'),
                  selected: _mode == 'manual',
                  onSelected: (_) {
                    setState(() {
                      _mode = 'manual';
                      _apiJobError = null;
                    });
                    if (_manualPrompt == null) _generate();
                  },
                  selectedColor: AppColors.pureWhite,
                  labelStyle: AppTypography.label.copyWith(
                    color: _mode == 'manual' ? AppColors.obsidian : AppColors.pureWhite,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: const Text('Gemini API'),
                  selected: _mode == 'api',
                  onSelected: (_) => setState(() => _mode = 'api'),
                  selectedColor: AppColors.pureWhite,
                  labelStyle: AppTypography.label.copyWith(
                    color: _mode == 'api' ? AppColors.obsidian : AppColors.pureWhite,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!hasBenefits) ...[
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AppColors.solarOrange.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                border: Border.all(color: AppColors.solarOrange),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '⚠ Keunggulan produk masih kosong!',
                    style: AppTypography.label.copyWith(color: AppColors.solarOrange),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Sesuai aturan PRD, hanya keunggulan produk yang diisi yang boleh masuk script. Isi dulu di menu Produk agar AI tidak mengarang klaim.',
                    style: AppTypography.caption.copyWith(color: AppColors.pureWhite),
                  ),
                  const SizedBox(height: 8),
                  SecondaryButton(
                    label: 'Isi Keunggulan Produk',
                    icon: Icons.shopping_bag_outlined,
                    accentColor: AppColors.solarOrange,
                    onPressed: () => context.go('/products'),
                  ),
                ],
              ),
            ),
          ],
          PrimaryButton(
            label: _mode == 'manual' ? 'Refresh Prompt Script' : 'Generate via API',
            icon: Icons.auto_awesome_rounded,
            loading: _loadingPrompt,
            expanded: true,
            onPressed: hasBenefits ? _generate : null,
          ),
          if (_apiJobError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.dangerRed.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                border: Border.all(color: AppColors.dangerRed.withValues(alpha: 0.6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _apiJobError!,
                    style: AppTypography.bodySmall.copyWith(color: AppColors.pureWhite),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SecondaryButton(
                        label: 'Atur API Key',
                        icon: Icons.key_rounded,
                        accentColor: AppColors.electricBlue,
                        onPressed: () => context.go('/settings/providers'),
                      ),
                      SecondaryButton(
                        label: 'Pakai Mode Manual',
                        onPressed: () => setState(() {
                          _mode = 'manual';
                          _apiJobError = null;
                        }),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (_manualPrompt != null && _mode == 'manual') ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              constraints: const BoxConstraints(maxHeight: 160),
              decoration: BoxDecoration(
                color: AppColors.obsidian,
                borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                border: Border.all(color: AppColors.strokeSubtle),
              ),
              child: SingleChildScrollView(
                child: SelectableText(_manualPrompt!, style: AppTypography.promptMono),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SecondaryButton(
                  label: 'Salin Prompt',
                  icon: Icons.copy_rounded,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _manualPrompt!));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Prompt script disalin ke clipboard')),
                    );
                  },
                ),
                SecondaryButton(
                  label: 'Buka Gemini',
                  icon: Icons.open_in_new_rounded,
                  accentColor: AppColors.electricBlue,
                  onPressed: () => launchUrl(Uri.parse('https://gemini.google.com/')),
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          Text('Tempel JSON Hasil Script', style: AppTypography.label),
          const SizedBox(height: 8),
          TextField(
            controller: _jsonCtrl,
            maxLines: 5,
            style: AppTypography.promptMono,
            decoration: const InputDecoration(
              hintText:
                  '{"scenes":[{"idx":1,"duration_sec":6,"narration":"...","on_screen_text":"...","visual_description":"...","camera_motion":"..."}]}',
            ),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: 'Validasi & Impor Scene',
            icon: Icons.check_rounded,
            loading: _importing,
            expanded: true,
            onPressed: _importJson,
          ),
        ],
      ),
    );
  }

  Widget _buildScenesList(
    AsyncValue<List<SceneEntity>> scenesAsync,
    int targetSec,
    Map<String, String> outfitNames,
  ) {
    return scenesAsync.when(
      data: (scenes) {
        final totalSec = scenes.fold<double>(0, (sum, s) => sum + s.durationSec);
        final diffRatio = (totalSec - targetSec).abs() / targetSec.clamp(1, 300);
        final durationOk = diffRatio <= 0.15;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Daftar Scene (${scenes.length})', style: AppTypography.sectionTitle),
                GlassPill(
                  label: '${totalSec.toStringAsFixed(0)}s / ${targetSec}s',
                  textColor: durationOk ? AppColors.signalGreen : AppColors.solarOrange,
                ),
                SecondaryButton(
                  label: '+ Scene',
                  icon: Icons.add_rounded,
                  onPressed: () => _openEditSceneDialog(scenes, null),
                ),
                SecondaryButton(
                  label: 'Lanjut Keyframe',
                  icon: Icons.arrow_forward_rounded,
                  accentColor: AppColors.electricBlue,
                  onPressed: () => context.go('/projects/${widget.projectId}/keyframes'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: scenes.isEmpty
                  ? EmptyState(
                      icon: Icons.list_alt_rounded,
                      title: 'Belum ada scene',
                      description:
                          'Impor JSON script dari Gemini atau klik "+ Scene" untuk menambah scene manual.',
                      actionLabel: 'Tambah Scene Manual',
                      onAction: () => _openEditSceneDialog(scenes, null),
                    )
                  : ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      itemCount: scenes.length,
                      onReorder: (oldIndex, newIndex) {
                        if (newIndex > oldIndex) newIndex--;
                        final reordered = List<SceneEntity>.from(scenes);
                        final moved = reordered.removeAt(oldIndex);
                        reordered.insert(newIndex, moved);
                        _saveUpdatedScenes(reordered);
                      },
                      itemBuilder: (ctx, i) {
                        final s = scenes[i];
                        final words = (s.onScreenText ?? '').trim().isEmpty
                            ? 0
                            : s.onScreenText!.trim().split(RegExp(r'\s+')).length;
                        final narWords = (s.narration ?? '').trim().isEmpty
                            ? 0
                            : s.narration!.trim().split(RegExp(r'\s+')).length;
                        final maxNarWords = (s.durationSec * 2.5).floor();
                        final narTooLong = narWords > maxNarWords;
                        final outfitLabel = s.outfitId != null
                            ? 'Outfit: ${outfitNames[s.outfitId] ?? "Override"}'
                            : 'Outfit: Default proyek';
                        return Container(
                          key: ValueKey(s.id),
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                            border: Border.all(color: AppColors.strokeSubtle),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  ReorderableDragStartListener(
                                    index: i,
                                    child: const Icon(Icons.drag_indicator_rounded,
                                        color: AppColors.textMuted, size: 20),
                                  ),
                                  const SizedBox(width: 6),
                                  GlassPill(label: 'Scene ${s.idx}'),
                                  const SizedBox(width: 8),
                                  GlassPill(
                                    icon: Icons.timer_outlined,
                                    label: '${s.durationSec.toStringAsFixed(0)}s',
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                    tooltip: 'Edit scene',
                                    onPressed: () => _openEditSceneDialog(scenes, s),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline_rounded,
                                        size: 18, color: AppColors.dangerRed),
                                    tooltip: 'Hapus scene',
                                    onPressed: () async {
                                      final ok = await showConfirmDialog(
                                        context,
                                        title: 'Hapus Scene ${s.idx}?',
                                        message: 'Scene ini akan dihapus dari daftar.',
                                      );
                                      if (!ok) return;
                                      final remaining =
                                          scenes.where((x) => x.id != s.id).toList();
                                      await _saveUpdatedScenes(remaining);
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Container(
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: (narTooLong
                                              ? AppColors.dangerRed
                                              : AppColors.signalGreen)
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                        color: (narTooLong
                                                ? AppColors.dangerRed
                                                : AppColors.signalGreen)
                                            .withValues(alpha: 0.5),
                                      ),
                                    ),
                                    child: Text(
                                      narTooLong
                                          ? '⚠ Narasi $narWords/$maxNarWords kata (terlalu panjang!)'
                                          : 'Narasi $narWords/$maxNarWords kata',
                                      style: AppTypography.caption.copyWith(
                                        color: narTooLong
                                            ? AppColors.dangerRed
                                            : AppColors.signalGreen,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => _openEditSceneDialog(scenes, s),
                                    borderRadius: BorderRadius.circular(99),
                                    child: Container(
                                      padding:
                                          const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: (s.outfitId != null
                                                ? AppColors.solarOrange
                                                : AppColors.charcoalMid)
                                            .withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(99),
                                        border: Border.all(
                                          color: s.outfitId != null
                                              ? AppColors.solarOrange
                                              : AppColors.strokeSubtle,
                                        ),
                                      ),
                                      child: Text(
                                        outfitLabel,
                                        style: AppTypography.caption.copyWith(
                                          color: s.outfitId != null
                                              ? AppColors.solarOrange
                                              : AppColors.textSecondary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (s.onScreenText != null && s.onScreenText!.isNotEmpty)
                                    Container(
                                      padding:
                                          const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: (words > 5
                                                ? AppColors.dangerRed
                                                : AppColors.solarOrange)
                                            .withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        '"${s.onScreenText}" ($words/5 kata)',
                                        style: AppTypography.caption.copyWith(
                                          color: words > 5
                                              ? AppColors.dangerRed
                                              : AppColors.solarOrange,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text('Narasi: ${s.narration ?? "-"}', style: AppTypography.body),
                              const SizedBox(height: 6),
                              Text('Visual: ${s.visualDescription}', style: AppTypography.bodySmall),
                              if (s.cameraMotion != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Kamera: ${s.cameraMotion}',
                                  style:
                                      AppTypography.caption.copyWith(color: AppColors.electricBlue),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
      loading: () => const SkeletonBox(height: 220),
      error: (e, _) => Text('Error: $e'),
    );
  }
}
