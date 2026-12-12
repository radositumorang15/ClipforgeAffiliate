import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../domain/project_entity.dart';
import '../providers.dart';

class ProjectWorkspace extends ConsumerStatefulWidget {
  const ProjectWorkspace({
    super.key,
    required this.projectId,
    required this.currentStage,
    required this.child,
  });

  final String projectId;
  final String currentStage;
  final Widget child;

  @override
  ConsumerState<ProjectWorkspace> createState() => _ProjectWorkspaceState();
}

class _ProjectWorkspaceState extends ConsumerState<ProjectWorkspace> {
  Timer? _pollTimer;
  String? _lastAwaitingSceneId;
  String? _lastAwaitingKind;

  static const _stages = [
    ('script', 'Script', Icons.description_outlined),
    ('keyframes', 'Keyframe', Icons.image_outlined),
    ('clips', 'Klip', Icons.videocam_outlined),
    ('audio', 'Audio', Icons.graphic_eq_rounded),
    ('render', 'Render', Icons.movie_creation_outlined),
  ];

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _syncPolling(List<SceneEntity> scenes) {
    final awaiting = scenes
        .where((s) => s.keyframeStatus == 'awaiting' || s.clipStatus == 'awaiting')
        .firstOrNull;

    if (awaiting != null) {
      _lastAwaitingSceneId = awaiting.id;
      _lastAwaitingKind = awaiting.keyframeStatus == 'awaiting' ? 'keyframe' : 'clip';
      _pollTimer ??= Timer.periodic(const Duration(seconds: 2), (_) {
        if (!mounted) return;
        ref.invalidate(projectScenesProvider(widget.projectId));
        ref.invalidate(projectAssetsProvider(widget.projectId));
        ref.invalidate(importsListProvider);
      });
    } else {
      if (_pollTimer != null) {
        _pollTimer?.cancel();
        _pollTimer = null;
      }
      // If previously awaiting scene just became 'ready', show ImportToast!
      if (_lastAwaitingSceneId != null) {
        final prevId = _lastAwaitingSceneId!;
        final prevKind = _lastAwaitingKind ?? 'keyframe';
        final arrived = scenes.where((s) => s.id == prevId).firstOrNull;
        final becameReady = arrived != null &&
            ((prevKind == 'keyframe' && arrived.keyframeStatus == 'ready') ||
                (prevKind == 'clip' && arrived.clipStatus == 'ready'));
        _lastAwaitingSceneId = null;
        _lastAwaitingKind = null;
        if (becameReady && mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                duration: const Duration(seconds: 5),
                content: Text('File baru masuk → Scene ${arrived.idx} siap direview!'),
                action: SnackBarAction(
                  label: 'Setujui',
                  textColor: AppColors.signalGreen,
                  onPressed: () async {
                    final repo = await ref.read(projectRepositoryProvider.future);
                    await repo.approveScene(arrived.id, prevKind);
                    ref.invalidate(projectScenesProvider(widget.projectId));
                  },
                ),
              ),
            );
          });
        }
      }
    }
  }

  Future<void> _editTitleDialog(ProjectEntity project) async {
    final ctrl = TextEditingController(text: project.title);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ubah Judul Proyek', style: AppTypography.sectionTitle),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Judul Proyek'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          PrimaryButton(
            label: 'Simpan',
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          ),
        ],
      ),
    );
    if (updated != null && updated.isNotEmpty && updated != project.title) {
      final repo = await ref.read(projectRepositoryProvider.future);
      await repo.updateProject(project.id, title: updated);
      ref.invalidate(projectDetailProvider(widget.projectId));
      ref.invalidate(projectsListProvider);
    }
  }

  Color? _stageIndicatorColor(
    String stageKey,
    List<SceneEntity> scenes,
    List<AssetEntity> assets,
  ) {
    if (stageKey == 'script') {
      return scenes.isNotEmpty ? AppColors.signalGreen : null;
    }
    if (stageKey == 'keyframes') {
      if (scenes.isEmpty) return null;
      if (scenes.any((s) => s.keyframeStatus == 'awaiting')) return AppColors.solarOrange;
      if (scenes.any((s) => s.keyframeStatus == 'ready')) return AppColors.electricBlue;
      if (scenes.every((s) => s.keyframeStatus == 'approved')) return AppColors.signalGreen;
      return null;
    }
    if (stageKey == 'clips') {
      if (scenes.isEmpty) return null;
      if (scenes.any((s) => s.clipStatus == 'awaiting')) return AppColors.solarOrange;
      if (scenes.any((s) => s.clipStatus == 'ready')) return AppColors.electricBlue;
      if (scenes.every((s) => s.clipStatus == 'approved' || s.useKenBurnsFallback)) {
        return AppColors.signalGreen;
      }
      return null;
    }
    if (stageKey == 'audio') {
      return assets.any((a) => a.kind == 'voiceover') ? AppColors.signalGreen : null;
    }
    if (stageKey == 'render') {
      return assets.any((a) => a.kind == 'render') ? AppColors.signalGreen : null;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final projectAsync = ref.watch(projectDetailProvider(widget.projectId));
    final scenesAsync = ref.watch(projectScenesProvider(widget.projectId));
    final assetsAsync = ref.watch(projectAssetsProvider(widget.projectId));
    final isMobile = context.isMobile;
    final pad = context.pagePadding;

    final scenes = scenesAsync.asData?.value ?? [];
    final assets = assetsAsync.asData?.value ?? [];
    _syncPolling(scenes);

    final awaitingScene = scenes
        .where((s) => s.keyframeStatus == 'awaiting' || s.clipStatus == 'awaiting')
        .firstOrNull;
    final kfApproved = scenes.where((s) => s.keyframeStatus == 'approved').length;
    final clipReadyOrDone =
        scenes.where((s) => s.clipStatus == 'approved' || s.useKenBurnsFallback).length;
    final totalScenes = scenes.length;
    final hasVoiceover = assets.any((a) => a.kind == 'voiceover');
    final hasRender = assets.any((a) => a.kind == 'render');

    final stageBadgeLabel = switch (widget.currentStage) {
      'script' => '$totalScenes Scene',
      'keyframes' => 'Keyframe $kfApproved/$totalScenes',
      'clips' => 'Klip $clipReadyOrDone/$totalScenes',
      'audio' => hasVoiceover ? 'Audio Siap' : 'Audio Belum',
      'render' => hasRender ? 'MP4 Siap' : 'Belum Render',
      _ => '$kfApproved/$totalScenes Siap',
    };

    return Column(
      children: [
        // Project Workspace Header with inline editable title
        Container(
          padding: EdgeInsets.symmetric(horizontal: pad, vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.strokeSubtle)),
          ),
          child: Row(
            children: [
              GlassCircleButton(
                size: 36,
                icon: Icons.arrow_back_ios_new_rounded,
                tooltip: 'Kembali ke Proyek',
                onPressed: () => context.go('/projects'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: projectAsync.when(
                  data: (p) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              p.title,
                              style:
                                  isMobile ? AppTypography.cardTitle : AppTypography.sectionTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined,
                                size: 16, color: AppColors.textMuted),
                            tooltip: 'Ubah judul proyek',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _editTitleDialog(p),
                          ),
                        ],
                      ),
                      Text(
                        '${p.template} · ${formatDuration(p.targetDurationSec)} · $stageBadgeLabel',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                  loading: () => const SkeletonBox(width: 200, height: 24, radius: 8),
                  error: (_, _) => Text('Proyek', style: AppTypography.sectionTitle),
                ),
              ),
              if (!isMobile)
                GlassPill(
                  icon: Icons.layers_rounded,
                  label: stageBadgeLabel,
                ),
            ],
          ),
        ),

        if (awaitingScene != null)
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 10, pad, 0),
            child: AwaitingBanner(
              sceneIdx: awaitingScene.idx,
              kindLabel: awaitingScene.keyframeStatus == 'awaiting' ? 'keyframe' : 'klip',
              onCancel: () async {
                final repo = await ref.read(projectRepositoryProvider.future);
                final kind = awaitingScene.keyframeStatus == 'awaiting' ? 'keyframe' : 'clip';
                await repo.awaitScene(awaitingScene.id, kind, cancel: true);
                ref.invalidate(projectScenesProvider(widget.projectId));
              },
            ),
          ),

        // Stage Content + Floating StageDock with live status dots
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 76),
                  child: widget.child,
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                          border: Border.all(color: AppColors.glassBorder),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: _stages.map((st) {
                              final active = st.$1 == widget.currentStage;
                              final dotColor = _stageIndicatorColor(st.$1, scenes, assets);
                              return InkWell(
                                onTap: () =>
                                    context.go('/projects/${widget.projectId}/${st.$1}'),
                                borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                                child: AnimatedContainer(
                                  duration: AppMotion.fast,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: isMobile ? 12 : 16,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active ? AppColors.pureWhite : Colors.transparent,
                                    borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        st.$3,
                                        size: 16,
                                        color: active
                                            ? AppColors.obsidian
                                            : AppColors.textSecondary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        st.$2,
                                        style: AppTypography.label.copyWith(
                                          fontSize: isMobile ? 11.5 : 13,
                                          color: active
                                              ? AppColors.obsidian
                                              : AppColors.textSecondary,
                                        ),
                                      ),
                                      if (dotColor != null) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          width: 7,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            color: dotColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
