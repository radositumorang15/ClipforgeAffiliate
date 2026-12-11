import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../providers.dart';

class ProjectWorkspace extends ConsumerWidget {
  const ProjectWorkspace({
    super.key,
    required this.projectId,
    required this.currentStage,
    required this.child,
  });

  final String projectId;
  final String currentStage;
  final Widget child;

  static const _stages = [
    ('script', 'Script', Icons.description_outlined),
    ('keyframes', 'Keyframe', Icons.image_outlined),
    ('clips', 'Klip', Icons.videocam_outlined),
    ('audio', 'Audio', Icons.graphic_eq_rounded),
    ('render', 'Render', Icons.movie_creation_outlined),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectAsync = ref.watch(projectDetailProvider(projectId));
    final scenesAsync = ref.watch(projectScenesProvider(projectId));
    final isMobile = context.isMobile;
    final pad = context.pagePadding;

    final awaitingScene = scenesAsync.asData?.value.where(
      (s) => s.keyframeStatus == 'awaiting' || s.clipStatus == 'awaiting',
    ).firstOrNull;

    final approvedCount = scenesAsync.asData?.value
            .where((s) => s.keyframeStatus == 'approved')
            .length ??
        0;
    final totalScenes = scenesAsync.asData?.value.length ?? 0;

    return Column(
      children: [
        // Project Workspace Header (DESIGN 7.4)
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
                      Text(
                        p.title,
                        style: isMobile ? AppTypography.cardTitle : AppTypography.sectionTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${p.template} · ${formatDuration(p.targetDurationSec)} · Scene siap $approvedCount/$totalScenes',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                  loading: () => const SkeletonBox(width: 200, height: 24, radius: 8),
                  error: (_, __) => Text('Proyek', style: AppTypography.sectionTitle),
                ),
              ),
              if (!isMobile)
                GlassPill(
                  icon: Icons.layers_rounded,
                  label: '$approvedCount/$totalScenes Siap',
                ),
            ],
          ),
        ),

        // Global Awaiting Banner if a scene is awaiting file from Downloads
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
                ref.invalidate(projectScenesProvider(projectId));
              },
            ),
          ),

        // Stage Content + Floating StageDock (DESIGN 4.2 & 7.4)
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 76),
                  child: child,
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
                              final active = st.$1 == currentStage;
                              return InkWell(
                                onTap: () => context.go('/projects/$projectId/${st.$1}'),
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
