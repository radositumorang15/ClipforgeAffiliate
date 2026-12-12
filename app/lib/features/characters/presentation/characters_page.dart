import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/platform/sidecar_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../projects/presentation/providers.dart';
import '../domain/character_entity.dart';

class CharactersPage extends ConsumerWidget {
  const CharactersPage({super.key});

  Future<void> _showCharacterDialog(
    BuildContext context,
    WidgetRef ref, {
    CharacterEntity? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final promptCtrl = TextEditingController(text: existing?.identityPrompt ?? '');
    final negCtrl = TextEditingController(
      text: existing?.negativeNotes ?? 'tanpa kacamata tambahan, tidak ada teks di gambar',
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          existing == null ? 'Karakter Baru' : 'Edit Karakter',
          style: AppTypography.sectionTitle,
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Karakter', hintText: 'Rina'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: promptCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Identity Prompt (tanpa pakaian!)',
                    hintText: 'Wanita Indonesia 25 tahun, wajah ramah, rambut sebahu hitam lurus...',
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Tip: Jangan sebutkan pakaian di sini agar outfit bisa berganti-ganti antar video.',
                  style: AppTypography.caption.copyWith(color: AppColors.solarOrange),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: negCtrl,
                  decoration: const InputDecoration(labelText: 'Negative Notes (opsional)'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          PrimaryButton(
            label: 'Simpan',
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty || promptCtrl.text.trim().isEmpty) return;
              final repo = await ref.read(characterRepositoryProvider.future);
              if (existing == null) {
                await repo.create(
                  name: nameCtrl.text.trim(),
                  identityPrompt: promptCtrl.text.trim(),
                  negativeNotes: negCtrl.text.trim(),
                );
              } else {
                await repo.update(
                  existing.id,
                  name: nameCtrl.text.trim(),
                  identityPrompt: promptCtrl.text.trim(),
                  negativeNotes: negCtrl.text.trim(),
                );
              }
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
          ),
        ],
      ),
    );
    if (saved == true) {
      ref.invalidate(charactersListProvider);
      if (existing != null) ref.invalidate(characterDetailProvider(existing.id));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final charsAsync = ref.watch(charactersListProvider);
    final conn = ref.watch(backendConnectionProvider).asData?.value;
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
                    Text('Karakter', style: AppTypography.pageTitle),
                    Text('Identitas wajah konsisten & lemari outfit', style: AppTypography.bodySmall),
                  ],
                ),
              ),
              PrimaryButton(
                label: context.isMobile ? 'Baru' : 'Tambah Karakter',
                icon: Icons.add_rounded,
                onPressed: () => _showCharacterDialog(context, ref),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: charsAsync.when(
              data: (chars) {
                if (chars.isEmpty) {
                  return EmptyState(
                    icon: Icons.face_retouching_natural_rounded,
                    title: 'Belum ada karakter',
                    description: 'Buat karakter AI pertamamu lengkap dengan identity_prompt dan foto referensi.',
                    actionLabel: 'Buat Karakter',
                    onAction: () => _showCharacterDialog(context, ref),
                  );
                }
                return GridView.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 320,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    childAspectRatio: 0.9,
                  ),
                  itemCount: chars.length,
                  itemBuilder: (ctx, i) {
                    final c = chars[i];
                    final thumb = c.refs.isNotEmpty && conn != null ? conn.fileUrl(c.refs.first.path) : null;
                    return InkWell(
                      onTap: () => context.push('/characters/${c.id}'),
                      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                          border: Border.all(color: AppColors.strokeSubtle),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (thumb != null)
                                    Image.network(thumb,
                                        headers: conn?.authHeaders, fit: BoxFit.cover)
                                  else
                                    Container(
                                      color: AppColors.obsidian,
                                      child: const Icon(Icons.person_rounded,
                                          size: 48, color: AppColors.charcoalMid),
                                    ),
                                  Positioned(
                                    top: 10,
                                    right: 10,
                                    child: Row(
                                      children: [
                                        GlassCircleButton(
                                          size: 32,
                                          icon: Icons.edit_outlined,
                                          tooltip: 'Edit karakter',
                                          onPressed: () =>
                                              _showCharacterDialog(context, ref, existing: c),
                                        ),
                                        const SizedBox(width: 6),
                                        GlassCircleButton(
                                          size: 32,
                                          icon: Icons.delete_outline_rounded,
                                          iconColor: AppColors.dangerRed,
                                          tooltip: 'Hapus karakter',
                                          onPressed: () async {
                                            final ok = await showConfirmDialog(
                                              context,
                                              title: 'Hapus "${c.name}"?',
                                              message:
                                                  'Karakter beserta foto referensi & lemarinya akan dihapus.',
                                            );
                                            if (!ok) return;
                                            try {
                                              final repo = await ref
                                                  .read(characterRepositoryProvider.future);
                                              await repo.delete(c.id);
                                              ref.invalidate(charactersListProvider);
                                            } catch (e) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(content: Text('Gagal hapus: $e')),
                                                );
                                              }
                                            }
                                          },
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
                                  Row(
                                    children: [
                                      Expanded(child: Text(c.name, style: AppTypography.cardTitle, maxLines: 1)),
                                      GlassPill(label: '${c.refs.length} foto'),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    c.identityPrompt,
                                    style: AppTypography.bodySmall,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const SkeletonBox(height: 220),
              error: (e, _) => EmptyState(
                icon: Icons.error_outline,
                title: 'Gagal memuat karakter',
                description: '$e',
                actionLabel: 'Coba lagi',
                onAction: () => ref.invalidate(charactersListProvider),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CharacterDetailPage extends ConsumerStatefulWidget {
  const CharacterDetailPage({super.key, required this.characterId});
  final String characterId;

  @override
  ConsumerState<CharacterDetailPage> createState() => _CharacterDetailPageState();
}

class _CharacterDetailPageState extends ConsumerState<CharacterDetailPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _uploadRef() async {
    final res = await FilePicker.pickFiles(type: FileType.image);
    final path = res.firstOrNull?.path;
    if (path == null) return;
    final repo = await ref.read(characterRepositoryProvider.future);
    await repo.uploadRef(widget.characterId, path);
    ref.invalidate(characterDetailProvider(widget.characterId));
    ref.invalidate(charactersListProvider);
  }

  Future<void> _addOutfit() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Tambah Outfit ke Lemari', style: AppTypography.sectionTitle),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nama Outfit')),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi Pakaian',
                  hintText: 'Kaos oversize putih polos, celana jeans biru muda...',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          PrimaryButton(
            label: 'Simpan',
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              final repo = await ref.read(characterRepositoryProvider.future);
              await repo.createOutfit(
                widget.characterId,
                name: nameCtrl.text.trim(),
                description: descCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
          ),
        ],
      ),
    );
    if (ok == true) ref.invalidate(characterOutfitsProvider(widget.characterId));
  }

  @override
  Widget build(BuildContext context) {
    final charAsync = ref.watch(characterDetailProvider(widget.characterId));
    final outfitsAsync = ref.watch(characterOutfitsProvider(widget.characterId));
    final conn = ref.watch(backendConnectionProvider).asData?.value;
    final pad = context.pagePadding;

    return Scaffold(
      backgroundColor: AppColors.obsidian,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: charAsync.when(
            data: (CharacterEntity c) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GlassCircleButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onPressed: () => context.pop(),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(c.name, style: AppTypography.pageTitle)),
                    SecondaryButton(
                      label: 'Salin Identity',
                      icon: Icons.copy_rounded,
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: c.identityPrompt));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Identity prompt disalin')),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(c.identityPrompt, style: AppTypography.bodySmall),
                const SizedBox(height: 16),
                TabBar(
                  controller: _tabs,
                  indicatorColor: AppColors.pureWhite,
                  labelColor: AppColors.pureWhite,
                  unselectedLabelColor: AppColors.textMuted,
                  tabs: const [
                    Tab(text: 'Referensi Wajah'),
                    Tab(text: 'Lemari Outfit'),
                  ],
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      // Tab 1: Character Refs
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Gunakan 3–8 foto referensi berbaju polos netral agar baju tidak bocor ke hasil.',
                                  style: AppTypography.caption,
                                ),
                              ),
                              PrimaryButton(
                                label: 'Unggah Foto',
                                icon: Icons.upload_rounded,
                                onPressed: _uploadRef,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Expanded(
                            child: c.refs.isEmpty
                                ? EmptyState(
                                    icon: Icons.photo_library_outlined,
                                    title: 'Belum ada foto referensi',
                                    description: 'Unggah foto wajah karakter dari beberapa sudut.',
                                    actionLabel: 'Unggah Foto',
                                    onAction: _uploadRef,
                                  )
                                : GridView.builder(
                                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                      maxCrossAxisExtent: 200,
                                      mainAxisSpacing: 12,
                                      crossAxisSpacing: 12,
                                    ),
                                    itemCount: c.refs.length,
                                    itemBuilder: (_, i) => Container(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(color: AppColors.strokeSubtle),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: conn != null
                                          ? Image.network(
                                              conn.fileUrl(c.refs[i].path),
                                              headers: conn.authHeaders,
                                              fit: BoxFit.cover,
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ),
                          ),
                        ],
                      ),

                      // Tab 2: Wardrobe Outfits
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: PrimaryButton(
                              label: 'Tambah Outfit',
                              icon: Icons.checkroom_rounded,
                              onPressed: _addOutfit,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Expanded(
                            child: outfitsAsync.when(
                              data: (outfits) {
                                if (outfits.isEmpty) {
                                  return EmptyState(
                                    icon: Icons.checkroom_outlined,
                                    title: 'Lemari masih kosong',
                                    description: 'Tambahkan outfit untuk dipakai di proyek produk non-pakaian.',
                                    actionLabel: 'Tambah Outfit',
                                    onAction: _addOutfit,
                                  );
                                }
                                return GridView.builder(
                                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                    maxCrossAxisExtent: 240,
                                    mainAxisSpacing: 14,
                                    crossAxisSpacing: 14,
                                    childAspectRatio: 1.1,
                                  ),
                                  itemCount: outfits.length,
                                  itemBuilder: (_, i) {
                                    final o = outfits[i];
                                    return Container(
                                      padding: const EdgeInsets.all(14),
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
                                              Expanded(child: Text(o.name, style: AppTypography.cardTitle)),
                                              IconButton(
                                                icon: const Icon(Icons.upload_rounded, size: 18),
                                                tooltip: 'Unggah foto outfit',
                                                onPressed: () async {
                                                  final r = await FilePicker.pickFiles(type: FileType.image);
                                                  final p = r.firstOrNull?.path;
                                                  if (p == null) return;
                                                  final repo = await ref.read(characterRepositoryProvider.future);
                                                  await repo.uploadOutfitRef(o.id, p);
                                                  ref.invalidate(characterOutfitsProvider(widget.characterId));
                                                },
                                              ),
                                            ],
                                          ),
                                          Text(o.description ?? '-', style: AppTypography.bodySmall, maxLines: 3),
                                          const Spacer(),
                                          Text('${o.refs.length} foto referensi', style: AppTypography.caption),
                                        ],
                                      ),
                                    );
                                  },
                                );
                              },
                              loading: () => const SkeletonBox(height: 160),
                              error: (e, _) => Text('Error: $e'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            loading: () => const SkeletonBox(height: 240),
            error: (e, _) => Center(child: Text('Error: $e')),
          ),
        ),
      ),
    );
  }
}
