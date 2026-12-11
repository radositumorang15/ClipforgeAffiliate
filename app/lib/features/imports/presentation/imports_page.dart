import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/job_progress_dialog.dart';
import '../../projects/domain/project_entity.dart';
import '../../projects/presentation/providers.dart';

class ImportsPage extends ConsumerStatefulWidget {
  const ImportsPage({super.key});

  @override
  ConsumerState<ImportsPage> createState() => _ImportsPageState();
}

class _ImportsPageState extends ConsumerState<ImportsPage> {
  String _filter = 'all';

  Future<void> _showAssignDialog(ImportCandidateEntity item) async {
    final projects = await ref.read(projectsListProvider.future);
    if (projects.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Buat proyek terlebih dahulu sebelum menempel file.')),
        );
      }
      return;
    }

    String selectedProjectId = projects.first.id;
    List<SceneEntity> scenes = await ref.read(projectScenesProvider(selectedProjectId).future);
    String? selectedSceneId = scenes.firstOrNull?.id;
    String kind = item.sourcePath.toLowerCase().endsWith('.mp4') ||
            item.sourcePath.toLowerCase().endsWith('.mov')
        ? 'clip'
        : 'keyframe';

    if (!mounted) return;
    final assigned = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Tempel ke Scene', style: AppTypography.sectionTitle),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.sourcePath.split('/').last, style: AppTypography.bodySmall),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: selectedProjectId,
                  decoration: const InputDecoration(labelText: 'Pilih Proyek'),
                  items: projects
                      .map((p) => DropdownMenuItem(value: p.id, child: Text(p.title)))
                      .toList(),
                  onChanged: (v) async {
                    if (v == null) return;
                    final loaded = await ref.read(projectScenesProvider(v).future);
                    setDlg(() {
                      selectedProjectId = v;
                      scenes = loaded;
                      selectedSceneId = loaded.firstOrNull?.id;
                    });
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedSceneId,
                  decoration: const InputDecoration(labelText: 'Pilih Scene'),
                  items: scenes
                      .map((s) => DropdownMenuItem(
                            value: s.id,
                            child: Text('Scene ${s.idx} — ${s.visualDescription}',
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setDlg(() => selectedSceneId = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'Jenis Aset'),
                  items: const [
                    DropdownMenuItem(value: 'keyframe', child: Text('Keyframe (Gambar)')),
                    DropdownMenuItem(value: 'clip', child: Text('Klip (Video)')),
                  ],
                  onChanged: (v) => setDlg(() => kind = v ?? 'keyframe'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            PrimaryButton(
              label: 'Tempel',
              onPressed: selectedSceneId == null
                  ? null
                  : () async {
                      final repo = await ref.read(projectRepositoryProvider.future);
                      await repo.assignImport(item.id, selectedSceneId!, kind);
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    },
            ),
          ],
        ),
      ),
    );

    if (assigned == true) {
      ref.invalidate(importsListProvider);
      ref.invalidate(projectScenesProvider(selectedProjectId));
      ref.invalidate(projectAssetsProvider(selectedProjectId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File berhasil ditempel ke scene!')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final importsAsync = ref.watch(importsListProvider);
    final pad = context.pagePadding;

    return Padding(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Inbox Import', style: AppTypography.pageTitle),
                    Text(
                      'File baru dari folder Downloads yang dipantau otomatis oleh backend',
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ),
              ),
              SecondaryButton(
                label: 'Muat Ulang',
                icon: Icons.refresh_rounded,
                onPressed: () => ref.invalidate(importsListProvider),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ('all', 'Semua'),
                ('new', 'Baru'),
                ('assigned', 'Ditempel'),
                ('rejected', 'Ditolak'),
              ].map((f) {
                final active = _filter == f.$1;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f.$2),
                    selected: active,
                    onSelected: (_) => setState(() => _filter = f.$1),
                    selectedColor: AppColors.pureWhite,
                    labelStyle: AppTypography.label.copyWith(
                      color: active ? AppColors.obsidian : AppColors.textSecondary,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: importsAsync.when(
              data: (items) {
                final filtered = _filter == 'all'
                    ? items
                    : items.where((i) => i.status == _filter).toList();
                if (filtered.isEmpty) {
                  return const EmptyState(
                    icon: Icons.inbox_outlined,
                    title: 'Inbox import kosong',
                    description:
                        'Saat kamu mengunduh gambar/video dari Gemini ke folder Downloads, file akan muncul otomatis di sini.',
                  );
                }
                return ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) {
                    final item = filtered[i];
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                        border: Border.all(color: AppColors.strokeSubtle),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.insert_drive_file_outlined,
                              color: AppColors.electricBlue),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.sourcePath.split('/').last,
                                    style: AppTypography.cardTitle, maxLines: 1),
                                Text(
                                  'Status: ${item.status} · Scene terdeteksi: ${item.detectedSceneIdx ?? "-"}',
                                  style: AppTypography.caption,
                                ),
                              ],
                            ),
                          ),
                          if (item.status == 'new') ...[
                            SecondaryButton(
                              label: 'Tempel ke Scene',
                              icon: Icons.attach_file_rounded,
                              accentColor: AppColors.electricBlue,
                              onPressed: () => _showAssignDialog(item),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, color: AppColors.dangerRed),
                              tooltip: 'Tolak',
                              onPressed: () async {
                                await runWithLoadingDialog(
                                  context,
                                  message: 'Menolak kandidat...',
                                  action: () async {
                                    final repo = await ref.read(projectRepositoryProvider.future);
                                    await repo.rejectImport(item.id);
                                  },
                                );
                                ref.invalidate(importsListProvider);
                              },
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                );
              },
              loading: () => const SkeletonBox(height: 160),
              error: (e, _) => Center(child: Text('Error: $e')),
            ),
          ),
        ],
      ),
    );
  }
}
