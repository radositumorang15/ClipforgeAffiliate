import 'dart:io';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/platform/sidecar_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../core/widgets/job_progress_dialog.dart';
import '../../domain/project_entity.dart';
import '../providers.dart';

/// Unified responsive stage for both Keyframes (kind='keyframe') and Clips (kind='clip'),
/// featuring Drag-and-Drop upload, Compare with Scene 1, Asset Version History,
/// Open Reference Folder, and Ken Burns fallback toggle.
class AssetWorkflowStage extends ConsumerStatefulWidget {
  const AssetWorkflowStage({
    super.key,
    required this.projectId,
    required this.kind,
  });

  final String projectId;
  final String kind;

  bool get isKeyframe => kind == 'keyframe';

  @override
  ConsumerState<AssetWorkflowStage> createState() => _AssetWorkflowStageState();
}

class _AssetWorkflowStageState extends ConsumerState<AssetWorkflowStage> {
  String? _selectedSceneId;
  PromptBundleEntity? _activeBundle;
  bool _loadingPrompt = false;
  bool _dragging = false;
  bool _autoLoadedInitial = false;

  Future<void> _loadPrompt(SceneEntity scene) async {
    setState(() {
      _selectedSceneId = scene.id;
      _loadingPrompt = true;
    });
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      final promptKind = widget.isKeyframe ? 'keyframe' : 'motion';
      final bundle = await repo.createScenePrompt(scene.id, promptKind);
      if (mounted) setState(() => _activeBundle = bundle);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _loadingPrompt = false);
    }
  }

  Future<void> _startAwaiting(SceneEntity scene) async {
    if (_activeBundle != null) {
      await Clipboard.setData(ClipboardData(text: _activeBundle!.promptText));
    }
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      await repo.awaitScene(scene.id, widget.kind);
      ref.invalidate(projectScenesProvider(widget.projectId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Prompt disalin! Scene ${scene.idx} kini menunggu file dari folder Downloads.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _uploadPath(SceneEntity scene, String filePath) async {
    try {
      await runWithLoadingDialog(
        context,
        message: 'Mengunggah ${widget.isKeyframe ? "keyframe" : "klip video"} Scene ${scene.idx}...',
        action: () async {
          final repo = await ref.read(projectRepositoryProvider.future);
          await repo.uploadSceneAsset(scene.id, widget.kind, filePath);
        },
      );
      ref.invalidate(projectScenesProvider(widget.projectId));
      ref.invalidate(projectAssetsProvider(widget.projectId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('File untuk Scene ${scene.idx} berhasil diunggah!')),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _uploadManual(SceneEntity scene) async {
    final res = await FilePicker.pickFiles(
      type: widget.isKeyframe ? FileType.image : FileType.video,
    );
    final path = res.firstOrNull?.path;
    if (path == null || !mounted) return;
    await _uploadPath(scene, path);
  }

  Future<void> _approve(SceneEntity scene, List<SceneEntity> allScenes) async {
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      await repo.approveScene(scene.id, widget.kind);
      ref.invalidate(projectScenesProvider(widget.projectId));

      // Auto-advance to next pending/ready scene (DESIGN 8.1)
      final nextScene = allScenes.where((s) {
        if (s.id == scene.id) return false;
        final st = widget.isKeyframe ? s.keyframeStatus : s.clipStatus;
        final unlocked = widget.isKeyframe || s.keyframeStatus == 'approved';
        return unlocked && st != 'approved';
      }).firstOrNull;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              nextScene != null
                  ? 'Scene ${scene.idx} disetujui! Lanjut ke Scene ${nextScene.idx}.'
                  : 'Scene ${scene.idx} disetujui! Semua scene sudah siap.',
            ),
          ),
        );
        if (nextScene != null) {
          _loadPrompt(nextScene);
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _regenerate(SceneEntity scene) async {
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      await repo.regenerateScene(scene.id, widget.kind);
      ref.invalidate(projectScenesProvider(widget.projectId));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _toggleKenBurns(SceneEntity scene, bool value) async {
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      await repo.setSceneFallback(scene.id, value);
      ref.invalidate(projectScenesProvider(widget.projectId));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _openReferenceInExplorer(String relativePath) async {
    if (kIsWeb || !Platform.isWindows) return;
    final localAppData = Platform.environment['LOCALAPPDATA'];
    if (localAppData == null) return;
    final abs =
        '$localAppData\\AffiliateClip\\data\\${relativePath.replaceAll('/', '\\')}';
    if (File(abs).existsSync()) {
      await Process.run('explorer.exe', ['/select,', abs]);
    }
  }

  Future<void> _showCompareWithScene1(
    SceneEntity current,
    SceneEntity scene1,
    Map<String, AssetEntity> assetById,
    BackendConnection? conn,
  ) async {
    if (conn == null) return;
    final s1Asset = scene1.activeKeyframeId != null ? assetById[scene1.activeKeyframeId] : null;
    final curAsset = current.activeKeyframeId != null ? assetById[current.activeKeyframeId] : null;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Bandingkan Konsistensi: Scene 1 vs Scene ${current.idx}',
            style: AppTypography.sectionTitle),
        content: SizedBox(
          width: 680,
          height: 460,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text('Scene 1 (Acuan)', style: AppTypography.label),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: s1Asset != null
                            ? Image.network(conn.fileUrl(s1Asset.path),
                                headers: conn.authHeaders, fit: BoxFit.cover)
                            : const Center(child: Text('Belum ada keyframe')),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    Text('Scene ${current.idx}', style: AppTypography.label),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: curAsset != null
                            ? Image.network(conn.fileUrl(curAsset.path),
                                headers: conn.authHeaders, fit: BoxFit.cover)
                            : const Center(child: Text('Belum ada keyframe')),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          PrimaryButton(label: 'Tutup', onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }

  Future<void> _showVersionHistory(SceneEntity scene, BackendConnection? conn) async {
    final repo = await ref.read(projectRepositoryProvider.future);
    final versions = await repo.listSceneAssets(scene.id, kind: widget.kind);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Riwayat Versi — Scene ${scene.idx}', style: AppTypography.sectionTitle),
        content: SizedBox(
          width: 440,
          height: 320,
          child: versions.isEmpty
              ? const Center(child: Text('Belum ada riwayat file untuk scene ini.'))
              : ListView.separated(
                  itemCount: versions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final a = versions[i];
                    return ListTile(
                      tileColor: AppColors.obsidian,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      leading: GlassPill(label: 'v${a.version}'),
                      title: Text(a.path.split('/').last, style: AppTypography.cardTitle),
                      subtitle: Text('Sumber: ${a.source}', style: AppTypography.caption),
                      trailing: IconButton(
                        icon: const Icon(Icons.folder_open_rounded, size: 18),
                        tooltip: 'Buka di Explorer',
                        onPressed: () => _openReferenceInExplorer(a.path),
                      ),
                    );
                  },
                ),
        ),
        actions: [
          PrimaryButton(label: 'Tutup', onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scenesAsync = ref.watch(projectScenesProvider(widget.projectId));
    final assetsAsync = ref.watch(projectAssetsProvider(widget.projectId));
    final conn = ref.watch(backendConnectionProvider).asData?.value;
    final pad = context.pagePadding;
    final isDesktop = context.isDesktop;

    return scenesAsync.when(
      data: (scenes) {
        if (scenes.isEmpty) {
          return const EmptyState(
            icon: Icons.image_not_supported_outlined,
            title: 'Belum ada scene',
            description: 'Selesaikan tahap Script terlebih dahulu untuk membuat daftar scene.',
          );
        }

        final firstUnfinished = scenes.where((s) {
          final st = widget.isKeyframe ? s.keyframeStatus : s.clipStatus;
          return st != 'approved';
        }).firstOrNull;
        final selectedScene =
            scenes.where((s) => s.id == _selectedSceneId).firstOrNull ??
                firstUnfinished ??
                scenes.first;

        // Auto-load prompt on first open so user sees prompt immediately without extra click
        if (!_autoLoadedInitial &&
            !_loadingPrompt &&
            (widget.isKeyframe || selectedScene.keyframeStatus == 'approved')) {
          _autoLoadedInitial = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _activeBundle?.sceneId != selectedScene.id) {
              _loadPrompt(selectedScene);
            }
          });
        }

        final scene1 = scenes.first;
        final assets = assetsAsync.asData?.value ?? [];
        final assetById = {for (final a in assets) a.id: a};

        final grid = DropTarget(
          onDragEntered: (_) => setState(() => _dragging = true),
          onDragExited: (_) => setState(() => _dragging = false),
          onDragDone: (details) {
            setState(() => _dragging = false);
            final file = details.files.firstOrNull;
            if (file != null) {
              _uploadPath(selectedScene, file.path);
            }
          },
          child: Stack(
            children: [
              GridView.builder(
                padding: EdgeInsets.all(pad),
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: context.isMobile ? 210 : 250,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: 0.64,
                ),
                itemCount: scenes.length,
                itemBuilder: (ctx, i) {
                  final scene = scenes[i];
                  final statusStr =
                      widget.isKeyframe ? scene.keyframeStatus : scene.clipStatus;
                  final status = SceneStatusStyle.fromString(statusStr);
                  final locked = !widget.isKeyframe && scene.keyframeStatus != 'approved';
                  final selected = scene.id == selectedScene.id;

                  // Always show keyframe thumbnail on both Keyframe & Clip cards!
                  final kfAsset =
                      scene.activeKeyframeId != null ? assetById[scene.activeKeyframeId] : null;
                  final hasClip = scene.activeClipId != null;

                  return _SceneCard(
                    scene: scene,
                    status: status,
                    locked: locked,
                    selected: selected,
                    imageUrl: (kfAsset != null && conn != null)
                        ? conn.fileUrl(kfAsset.path)
                        : null,
                    authHeaders: conn?.authHeaders,
                    isClipStage: !widget.isKeyframe,
                    hasClip: hasClip,
                    onTap: () {
                      _loadPrompt(scene);
                      if (!isDesktop) {
                        _openMobilePromptSheet(context, scene, scene1, scenes, assetById, conn);
                      }
                    },
                    onApprove: status == SceneStatus.ready ? () => _approve(scene, scenes) : null,
                    onRegenerate: (status == SceneStatus.ready || status == SceneStatus.approved)
                        ? () => _regenerate(scene)
                        : null,
                    onUpload: locked ? null : () => _uploadManual(scene),
                  );
                },
              ),
              if (_dragging)
                Positioned.fill(
                  child: Container(
                    margin: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.electricBlue.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                      border: Border.all(color: AppColors.electricBlue, width: 2),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.file_upload_rounded,
                              size: 48, color: AppColors.pureWhite),
                          const SizedBox(height: 10),
                          Text(
                            'Lepaskan file untuk unggah ke Scene ${selectedScene.idx}',
                            style: AppTypography.sectionTitle,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );

        if (!isDesktop) return grid;

        return Row(
          children: [
            Expanded(child: grid),
            Container(
              width: 390,
              height: double.infinity,
              decoration: const BoxDecoration(
                color: AppColors.surfaceElevated,
                border: Border(left: BorderSide(color: AppColors.strokeSubtle)),
              ),
              child: SingleChildScrollView(
                child: _buildPromptPanel(selectedScene, scene1, scenes, assetById, conn),
              ),
            ),
          ],
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: SkeletonBox(height: 260),
      ),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }

  void _openMobilePromptSheet(
    BuildContext context,
    SceneEntity scene,
    SceneEntity scene1,
    List<SceneEntity> allScenes,
    Map<String, AssetEntity> assetById,
    BackendConnection? conn,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppDimens.radiusCard)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, ctrl) => SingleChildScrollView(
          controller: ctrl,
          child: _buildPromptPanel(scene, scene1, allScenes, assetById, conn),
        ),
      ),
    );
  }

  Widget _buildPromptPanel(
    SceneEntity scene,
    SceneEntity scene1,
    List<SceneEntity> allScenes,
    Map<String, AssetEntity> assetById,
    BackendConnection? conn,
  ) {
    final locked = !widget.isKeyframe && scene.keyframeStatus != 'approved';
    final statusStr = widget.isKeyframe ? scene.keyframeStatus : scene.clipStatus;
    final status = SceneStatusStyle.fromString(statusStr);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Scene ${scene.idx} · ${widget.isKeyframe ? "Keyframe" : "Klip"}',
                style: AppTypography.sectionTitle,
              ),
              const Spacer(),
              StatusBadge(status: status, compact: true),
            ],
          ),
          const SizedBox(height: 8),
          Text(scene.visualDescription, style: AppTypography.bodySmall),
          const SizedBox(height: 12),

          if (!widget.isKeyframe && !locked)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Pakai Ken Burns Fallback', style: AppTypography.label),
              subtitle: Text(
                'Animasikan foto keyframe tanpa klip video AI',
                style: AppTypography.caption,
              ),
              value: scene.useKenBurnsFallback,
              activeThumbColor: AppColors.solarOrange,
              onChanged: (v) => _toggleKenBurns(scene, v),
            ),

          if (locked)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.solarOrange.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                border: Border.all(color: AppColors.solarOrange),
              ),
              child: Text(
                'Setujui keyframe Scene ${scene.idx} dulu sebelum membuat klip video.',
                style: AppTypography.bodySmall.copyWith(color: AppColors.pureWhite),
              ),
            )
          else ...[
            if (_loadingPrompt)
              const SkeletonBox(height: 160, radius: 16)
            else if (_activeBundle == null || _activeBundle!.sceneId != scene.id)
              SecondaryButton(
                label: 'Muat Prompt ${widget.isKeyframe ? "Keyframe" : "Motion"}',
                icon: Icons.auto_awesome_rounded,
                onPressed: () => _loadPrompt(scene),
              )
            else ...[
              Row(
                children: [
                  Text('Target file:', style: AppTypography.caption),
                  const SizedBox(width: 6),
                  Text(
                    _activeBundle!.expectedFilename,
                    style: AppTypography.promptMono.copyWith(
                      fontSize: 11.5,
                      color: AppColors.electricBlue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                constraints: const BoxConstraints(maxHeight: 170),
                decoration: BoxDecoration(
                  color: AppColors.obsidian,
                  borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                  border: Border.all(color: AppColors.strokeSubtle),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(_activeBundle!.promptText, style: AppTypography.promptMono),
                ),
              ),
              if (_activeBundle!.referencePaths.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      'Referensi (${_activeBundle!.referencePaths.length})',
                      style: AppTypography.label,
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _openReferenceInExplorer(_activeBundle!.referencePaths.first),
                      icon: const Icon(Icons.folder_open_rounded, size: 15),
                      label: const Text('Buka Folder'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _activeBundle!.referencePaths.map((rel) {
                    final roleLabel = rel.contains('/characters/') && rel.contains('/outfits/')
                        ? 'Outfit'
                        : rel.contains('/characters/')
                            ? 'Karakter'
                            : rel.contains('/products/')
                                ? 'Produk'
                                : rel.contains('/keyframes/')
                                    ? (widget.isKeyframe ? 'Scene 1' : 'Keyframe')
                                    : 'Ref';
                    return Tooltip(
                      message: 'Klik untuk buka file referensi ($roleLabel) di Explorer',
                      child: InkWell(
                        onTap: () => _openReferenceInExplorer(rel),
                        borderRadius: BorderRadius.circular(12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                color: AppColors.obsidian,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.strokeSubtle),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: conn != null
                                  ? Image.network(
                                      conn.fileUrl(rel),
                                      headers: conn.authHeaders,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const Icon(Icons.image_outlined, size: 20),
                                    )
                                  : const Icon(Icons.image_outlined, size: 20),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              roleLabel,
                              style: AppTypography.caption.copyWith(fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Mulai Scene Ini (Salin & Await)',
              icon: Icons.play_arrow_rounded,
              expanded: true,
              onPressed: () => _startAwaiting(scene),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SecondaryButton(
                  label: 'Salin Prompt',
                  icon: Icons.copy_rounded,
                  onPressed: _activeBundle == null
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: _activeBundle!.promptText));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Prompt disalin')),
                          );
                        },
                ),
                SecondaryButton(
                  label: 'Buka Gemini',
                  icon: Icons.open_in_new_rounded,
                  accentColor: AppColors.electricBlue,
                  onPressed: () => launchUrl(Uri.parse('https://gemini.google.com/')),
                ),
                SecondaryButton(
                  label: 'Unggah Manual',
                  icon: Icons.upload_file_rounded,
                  onPressed: () => _uploadManual(scene),
                ),
                if (widget.isKeyframe && scene.idx > 1)
                  SecondaryButton(
                    label: 'Bandingkan S1',
                    icon: Icons.compare_rounded,
                    onPressed: () => _showCompareWithScene1(scene, scene1, assetById, conn),
                  ),
                SecondaryButton(
                  label: 'Riwayat Versi',
                  icon: Icons.history_rounded,
                  onPressed: () => _showVersionHistory(scene, conn),
                ),
              ],
            ),
            if (status == SceneStatus.ready) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: PrimaryButton(
                      label: 'Setujui',
                      icon: Icons.check_rounded,
                      onPressed: () => _approve(scene, allScenes),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SecondaryButton(
                    label: 'Ulangi',
                    icon: Icons.refresh_rounded,
                    accentColor: AppColors.solarOrange,
                    onPressed: () => _regenerate(scene),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SceneCard extends StatelessWidget {
  const _SceneCard({
    required this.scene,
    required this.status,
    required this.locked,
    required this.selected,
    this.imageUrl,
    this.authHeaders,
    required this.isClipStage,
    required this.hasClip,
    required this.onTap,
    this.onApprove,
    this.onRegenerate,
    this.onUpload,
  });

  final SceneEntity scene;
  final SceneStatus status;
  final bool locked;
  final bool selected;
  final String? imageUrl;
  final Map<String, String>? authHeaders;
  final bool isClipStage;
  final bool hasClip;
  final VoidCallback onTap;
  final VoidCallback? onApprove;
  final VoidCallback? onRegenerate;
  final VoidCallback? onUpload;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: AnimatedContainer(
        duration: AppMotion.fast,
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          border: Border.all(
            color: selected ? AppColors.electricBlue : AppColors.strokeSubtle,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (imageUrl != null)
                    Image.network(
                      imageUrl!,
                      headers: authHeaders,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _placeholder(),
                    )
                  else
                    _placeholder(),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: GlassPill(
                      label: 'S${scene.idx} · ${scene.durationSec.toStringAsFixed(0)}s',
                    ),
                  ),
                  if (isClipStage && hasClip)
                    const Positioned(
                      top: 10,
                      right: 10,
                      child: GlassPill(
                        icon: Icons.videocam_rounded,
                        label: 'MP4',
                        textColor: AppColors.signalGreen,
                      ),
                    )
                  else if (isClipStage && scene.useKenBurnsFallback)
                    const Positioned(
                      top: 10,
                      right: 10,
                      child: GlassPill(
                        label: 'Fallback',
                        textColor: AppColors.solarOrange,
                      ),
                    ),
                  if (locked)
                    Container(
                      color: AppColors.obsidian.withValues(alpha: 0.7),
                      child: const Center(
                        child: Icon(Icons.lock_outline_rounded,
                            color: AppColors.textMuted, size: 32),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusBadge(status: status, compact: true),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (onUpload != null)
                        IconButton(
                          icon: const Icon(Icons.upload_rounded, size: 18),
                          tooltip: 'Unggah manual',
                          onPressed: onUpload,
                          visualDensity: VisualDensity.compact,
                        ),
                      if (onApprove != null)
                        IconButton(
                          icon: const Icon(Icons.check_circle_rounded,
                              size: 18, color: AppColors.signalGreen),
                          tooltip: 'Setujui',
                          onPressed: onApprove,
                          visualDensity: VisualDensity.compact,
                        ),
                      if (onRegenerate != null)
                        IconButton(
                          icon: const Icon(Icons.refresh_rounded,
                              size: 18, color: AppColors.solarOrange),
                          tooltip: 'Ulangi',
                          onPressed: onRegenerate,
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() => Container(
        color: AppColors.obsidian,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isClipStage ? Icons.videocam_outlined : Icons.add_photo_alternate_outlined,
                size: 32,
                color: AppColors.charcoalMid,
              ),
              const SizedBox(height: 6),
              Text('Scene ${scene.idx}', style: AppTypography.caption),
            ],
          ),
        ),
      );
}
