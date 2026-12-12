import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/platform/sidecar_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../core/widgets/job_progress_dialog.dart';
import '../../domain/project_entity.dart';
import '../providers.dart';

class ProjectsPage extends ConsumerStatefulWidget {
  const ProjectsPage({super.key});

  @override
  ConsumerState<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends ConsumerState<ProjectsPage> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _statusFilter = 'all';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectsListProvider);
    final conn = ref.watch(backendConnectionProvider).asData?.value;
    final pad = context.pagePadding;
    final isMobile = context.isMobile;

    return Padding(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, isMobile ? 16 : pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Recent projects', style: AppTypography.pageTitle),
                    const SizedBox(height: 2),
                    Text(
                      'Kelola video affiliate 9:16 dengan karakter konsisten',
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SecondaryButton(
                label: isMobile ? 'Backup' : 'Backup / Impor ZIP',
                icon: Icons.archive_outlined,
                onPressed: () => context.go('/settings/storage'),
              ),
              const SizedBox(width: 10),
              PrimaryButton(
                label: isMobile ? 'Baru' : 'Proyek baru',
                icon: Icons.add_rounded,
                onPressed: () => context.push('/projects/new'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (isMobile) ...[
            AppSearchBar(
              controller: _searchCtrl,
              hint: 'Search ...',
              onChanged: (v) => setState(() => _query = v.toLowerCase()),
            ),
            const SizedBox(height: 12),
            _StatusFilterRow(
              selected: _statusFilter,
              onSelect: (v) => setState(() => _statusFilter = v),
            ),
          ] else
            Row(
              children: [
                SizedBox(
                  width: 340,
                  child: AppSearchBar(
                    controller: _searchCtrl,
                    hint: 'Search ...',
                    onChanged: (v) => setState(() => _query = v.toLowerCase()),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _StatusFilterRow(
                    selected: _statusFilter,
                    onSelect: (v) => setState(() => _statusFilter = v),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 20),
          Expanded(
            child: projectsAsync.when(
              data: (projects) {
                final filtered = projects.where((p) {
                  final matchQuery = _query.isEmpty ||
                      p.title.toLowerCase().contains(_query) ||
                      p.template.toLowerCase().contains(_query);
                  final matchStatus = switch (_statusFilter) {
                    'draft' => p.status == 'draft' || p.status == 'scripting',
                    'running' => p.status == 'keyframes' ||
                        p.status == 'clips' ||
                        p.status == 'audio' ||
                        p.status == 'rendering',
                    'done' => p.status == 'done',
                    'fav' => p.isFavorite,
                    _ => true,
                  };
                  return matchQuery && matchStatus;
                }).toList();

                if (filtered.isEmpty) {
                  return EmptyState(
                    icon: Icons.movie_filter_rounded,
                    title: projects.isEmpty ? 'Belum ada proyek' : 'Tidak ada proyek cocok',
                    description: projects.isEmpty
                        ? 'Buat proyek video pertamamu dengan memilih karakter, produk, dan template.'
                        : 'Coba ubah kata kunci pencarian atau filter status.',
                    actionLabel: projects.isEmpty ? 'Buat Proyek Pertama' : null,
                    onAction: projects.isEmpty ? () => context.push('/projects/new') : null,
                  );
                }

                return GridView.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: isMobile ? 220 : 260,
                    mainAxisSpacing: 20,
                    crossAxisSpacing: 20,
                    childAspectRatio: 0.66,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final proj = filtered[i];
                    final thumbUrl = (proj.thumbnailPath != null && conn != null)
                        ? conn.fileUrl(proj.thumbnailPath!)
                        : null;
                    return _ProjectCard(
                      project: proj,
                      thumbnailUrl: thumbUrl,
                      authHeaders: conn?.authHeaders,
                      onOpen: () => context.go(
                        '/projects/${proj.id}/${proj.defaultStagePath}',
                      ),
                      onToggleFav: () async {
                        final repo = await ref.read(projectRepositoryProvider.future);
                        await repo.updateProject(
                          proj.id,
                          isFavorite: !proj.isFavorite,
                        );
                        ref.invalidate(projectsListProvider);
                      },
                      onDuplicate: () async {
                        await runWithLoadingDialog(
                          context,
                          message: 'Menduplikasi "${proj.title}"...',
                          action: () async {
                            final repo = await ref.read(projectRepositoryProvider.future);
                            await repo.duplicateProject(proj.id);
                          },
                        );
                        ref.invalidate(projectsListProvider);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Proyek berhasil diduplikasi!')),
                          );
                        }
                      },
                      onExportZip: () async {
                        try {
                          final res = await runWithLoadingDialog(
                            context,
                            message: 'Membuat backup ZIP...',
                            action: () async {
                              final repo = await ref.read(projectRepositoryProvider.future);
                              return repo.exportProjectZip(proj.id);
                            },
                          );
                          final abs = res['absolute_path']?.toString();
                          if (abs != null && Platform.isWindows) {
                            await Process.run('explorer.exe', ['/select,', abs]);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Backup ZIP dibuat: ${abs ?? ""}')),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Gagal ekspor ZIP: $e')),
                            );
                          }
                        }
                      },
                      onDelete: () async {
                        final ok = await showConfirmDialog(
                          context,
                          title: 'Hapus "${proj.title}"?',
                          message: 'Semua scene dan aset proyek ini akan dihapus permanen.',
                        );
                        if (!ok) return;
                        final repo = await ref.read(projectRepositoryProvider.future);
                        await repo.deleteProject(proj.id);
                        ref.invalidate(projectsListProvider);
                      },
                    );
                  },
                );
              },
              loading: () => GridView.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 260,
                  mainAxisSpacing: 20,
                  crossAxisSpacing: 20,
                  childAspectRatio: 0.66,
                ),
                itemCount: 6,
                itemBuilder: (_, _) => const SkeletonBox(),
              ),
              error: (err, _) => EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Backend tidak terjangkau',
                description: '$err',
                actionLabel: 'Coba lagi',
                onAction: () => ref.invalidate(projectsListProvider),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusFilterRow extends StatelessWidget {
  const _StatusFilterRow({required this.selected, required this.onSelect});

  final String selected;
  final ValueChanged<String> onSelect;

  static const _filters = [
    ('all', 'Semua'),
    ('draft', 'Draft'),
    ('running', 'Berjalan'),
    ('done', 'Selesai'),
    ('fav', 'Favorit'),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _filters.map((f) {
          final active = selected == f.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () => onSelect(f.$1),
              borderRadius: BorderRadius.circular(AppDimens.radiusPill),
              child: AnimatedContainer(
                duration: AppMotion.fast,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: active ? AppColors.pureWhite : AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                  border: Border.all(
                    color: active ? AppColors.pureWhite : AppColors.strokeSubtle,
                  ),
                ),
                child: Text(
                  f.$2,
                  style: AppTypography.label.copyWith(
                    color: active ? AppColors.obsidian : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ProjectCard extends StatefulWidget {
  const _ProjectCard({
    required this.project,
    this.thumbnailUrl,
    this.authHeaders,
    required this.onOpen,
    required this.onToggleFav,
    required this.onDuplicate,
    required this.onExportZip,
    required this.onDelete,
  });

  final ProjectEntity project;
  final String? thumbnailUrl;
  final Map<String, String>? authHeaders;
  final VoidCallback onOpen;
  final VoidCallback onToggleFav;
  final VoidCallback onDuplicate;
  final VoidCallback onExportZip;
  final VoidCallback onDelete;

  @override
  State<_ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<_ProjectCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final gradientColors = switch (p.stageIndex % 3) {
      0 => [const Color(0xFFF68540), const Color(0xFF4A2511)],
      1 => [const Color(0xFF4492F1), const Color(0xFF3E1850)],
      _ => [const Color(0xFF3DD68C), const Color(0xFF143531)],
    };

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onOpen,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          transform: Matrix4.translationValues(0, _hovered ? -2 : 0, 0),
          decoration: BoxDecoration(
            color: AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
            border: Border.all(
              color: _hovered
                  ? AppColors.pureWhite.withValues(alpha: 0.32)
                  : AppColors.strokeSubtle,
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
                    if (widget.thumbnailUrl != null)
                      Image.network(
                        widget.thumbnailUrl!,
                        headers: widget.authHeaders,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _gradientCover(gradientColors),
                      )
                    else
                      _gradientCover(gradientColors),
                    Positioned(
                      top: 12,
                      left: 12,
                      child: GlassPill(
                        icon: Icons.schedule_rounded,
                        label: formatDuration(p.targetDurationSec),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Row(
                        children: [
                          GlassCircleButton(
                            size: 34,
                            icon: p.isFavorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            iconColor: p.isFavorite ? AppColors.solarOrange : AppColors.pureWhite,
                            tooltip: 'Favorit',
                            onPressed: widget.onToggleFav,
                          ),
                          const SizedBox(width: 6),
                          PopupMenuButton<String>(
                            tooltip: 'Aksi proyek',
                            color: AppColors.surfaceElevated,
                            onSelected: (v) {
                              if (v == 'open') widget.onOpen();
                              if (v == 'duplicate') widget.onDuplicate();
                              if (v == 'zip') widget.onExportZip();
                              if (v == 'delete') widget.onDelete();
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'open', child: Text('Buka')),
                              PopupMenuItem(value: 'duplicate', child: Text('Duplikat proyek')),
                              PopupMenuItem(value: 'zip', child: Text('Ekspor backup ZIP')),
                              PopupMenuDivider(),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Hapus', style: TextStyle(color: AppColors.dangerRed)),
                              ),
                            ],
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.glassDarkFill,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.glassBorder),
                              ),
                              child: const Icon(
                                Icons.more_horiz_rounded,
                                size: 18,
                                color: AppColors.pureWhite,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.title,
                      style: AppTypography.cardTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          p.status.toUpperCase(),
                          style: AppTypography.caption.copyWith(
                            color: AppColors.electricBlue,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Row(
                          children: List.generate(5, (idx) {
                            final done = idx < p.stageIndex;
                            final current = idx == p.stageIndex;
                            return Container(
                              width: current ? 14 : 6,
                              height: 6,
                              margin: const EdgeInsets.only(left: 3),
                              decoration: BoxDecoration(
                                color: done
                                    ? AppColors.signalGreen
                                    : current
                                        ? AppColors.solarOrange
                                        : AppColors.charcoalMid,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            );
                          }),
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
    );
  }

  Widget _gradientCover(List<Color> gradientColors) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              gradientColors[0].withValues(alpha: 0.85),
              gradientColors[1],
              AppColors.obsidian,
            ],
          ),
        ),
        child: Center(
          child: Icon(
            Icons.play_circle_outline_rounded,
            size: 44,
            color: AppColors.pureWhite.withValues(alpha: 0.45),
          ),
        ),
      );
}
