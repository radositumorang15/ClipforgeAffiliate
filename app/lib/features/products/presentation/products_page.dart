import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/platform/sidecar_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../projects/presentation/providers.dart';
import '../domain/product_entity.dart';

class ProductsPage extends ConsumerWidget {
  const ProductsPage({super.key});

  Future<void> _showProductDialog(
    BuildContext context,
    WidgetRef ref, {
    ProductEntity? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final catCtrl = TextEditingController(text: existing?.category ?? '');
    final priceCtrl = TextEditingController(text: existing?.price ?? '');
    final ctaCtrl = TextEditingController(
      text: existing?.cta ?? 'Cek keranjang kuning sekarang!',
    );
    final benefitsCtrl = TextEditingController(
      text: existing?.benefits.join('\n') ?? '',
    );
    bool isWearable = existing?.isWearable ?? false;
    String platform = existing?.platform ?? 'tiktok';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(
            existing == null ? 'Tambah Produk Affiliate' : 'Edit Produk',
            style: AppTypography.sectionTitle,
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Nama Produk')),
                  const SizedBox(height: 10),
                  TextField(
                      controller: catCtrl,
                      decoration: const InputDecoration(labelText: 'Kategori')),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Produk Pakaian (is_wearable)', style: AppTypography.body),
                    subtitle: Text(
                      'Aktifkan jika produk adalah baju/busana agar outfit karakter otomatis memakai foto produk.',
                      style: AppTypography.caption,
                    ),
                    value: isWearable,
                    activeThumbColor: AppColors.solarOrange,
                    onChanged: (v) => setDlg(() => isWearable = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: benefitsCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Keunggulan (pisahkan per baris)',
                      hintText: 'Muat laptop 15 inci\nBahan anti air\nResleting YKK',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Hanya keunggulan yang kamu isi di sini yang boleh dipakai di script.',
                    style: AppTypography.caption.copyWith(color: AppColors.electricBlue),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Harga', hintText: 'Rp149.000'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: platform,
                          decoration: const InputDecoration(labelText: 'Platform'),
                          items: const [
                            DropdownMenuItem(value: 'tiktok', child: Text('TikTok')),
                            DropdownMenuItem(value: 'shopee', child: Text('Shopee Video')),
                            DropdownMenuItem(value: 'instagram', child: Text('Instagram Reels')),
                          ],
                          onChanged: (v) => setDlg(() => platform = v ?? 'tiktok'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: ctaCtrl, decoration: const InputDecoration(labelText: 'CTA')),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            PrimaryButton(
              label: 'Simpan',
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final benefits = benefitsCtrl.text
                    .split('\n')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
                final repo = await ref.read(productRepositoryProvider.future);
                if (existing == null) {
                  await repo.create(
                    name: nameCtrl.text.trim(),
                    category: catCtrl.text.trim().isEmpty ? null : catCtrl.text.trim(),
                    isWearable: isWearable,
                    benefits: benefits,
                    price: priceCtrl.text.trim().isEmpty ? null : priceCtrl.text.trim(),
                    cta: ctaCtrl.text.trim().isEmpty ? null : ctaCtrl.text.trim(),
                    platform: platform,
                  );
                } else {
                  await repo.update(
                    existing.id,
                    name: nameCtrl.text.trim(),
                    category: catCtrl.text.trim().isEmpty ? null : catCtrl.text.trim(),
                    isWearable: isWearable,
                    benefits: benefits,
                    price: priceCtrl.text.trim().isEmpty ? null : priceCtrl.text.trim(),
                    cta: ctaCtrl.text.trim().isEmpty ? null : ctaCtrl.text.trim(),
                    platform: platform,
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
            ),
          ],
        ),
      ),
    );
    if (ok == true) ref.invalidate(productsListProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsAsync = ref.watch(productsListProvider);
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
                    Text('Produk', style: AppTypography.pageTitle),
                    Text('Katalog produk & klaim resmi untuk script', style: AppTypography.bodySmall),
                  ],
                ),
              ),
              PrimaryButton(
                label: context.isMobile ? 'Baru' : 'Tambah Produk',
                icon: Icons.add_rounded,
                onPressed: () => _showProductDialog(context, ref),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: productsAsync.when(
              data: (products) {
                if (products.isEmpty) {
                  return EmptyState(
                    icon: Icons.shopping_bag_outlined,
                    title: 'Belum ada produk',
                    description: 'Masukkan foto, keunggulan, harga, dan CTA produk affiliate-mu.',
                    actionLabel: 'Tambah Produk',
                    onAction: () => _showProductDialog(context, ref),
                  );
                }
                return GridView.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 320,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    childAspectRatio: 0.92,
                  ),
                  itemCount: products.length,
                  itemBuilder: (ctx, i) {
                    final p = products[i];
                    final thumb = p.photos.isNotEmpty && conn != null ? conn.fileUrl(p.photos.first.path) : null;
                    return Container(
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
                                  Image.network(thumb, headers: conn?.authHeaders, fit: BoxFit.cover)
                                else
                                  Container(
                                    color: AppColors.obsidian,
                                    child: const Icon(Icons.inventory_2_outlined,
                                        size: 42, color: AppColors.charcoalMid),
                                  ),
                                if (p.isWearable)
                                  const Positioned(
                                    top: 10,
                                    left: 10,
                                    child: GlassPill(
                                      icon: Icons.checkroom_rounded,
                                      label: 'Pakaian',
                                      textColor: AppColors.solarOrange,
                                    ),
                                  ),
                                Positioned(
                                  top: 10,
                                  right: 10,
                                  child: Row(
                                    children: [
                                      GlassCircleButton(
                                        size: 32,
                                        icon: Icons.add_a_photo_outlined,
                                        tooltip: 'Unggah foto produk',
                                        onPressed: () async {
                                          final res =
                                              await FilePicker.pickFiles(type: FileType.image);
                                          final path = res.firstOrNull?.path;
                                          if (path == null) return;
                                          final repo =
                                              await ref.read(productRepositoryProvider.future);
                                          await repo.uploadPhoto(p.id, path);
                                          ref.invalidate(productsListProvider);
                                        },
                                      ),
                                      const SizedBox(width: 6),
                                      GlassCircleButton(
                                        size: 32,
                                        icon: Icons.edit_outlined,
                                        tooltip: 'Edit produk',
                                        onPressed: () =>
                                            _showProductDialog(context, ref, existing: p),
                                      ),
                                      const SizedBox(width: 6),
                                      GlassCircleButton(
                                        size: 32,
                                        icon: Icons.delete_outline_rounded,
                                        iconColor: AppColors.dangerRed,
                                        tooltip: 'Hapus produk',
                                        onPressed: () async {
                                          final ok = await showConfirmDialog(
                                            context,
                                            title: 'Hapus "${p.name}"?',
                                            message:
                                                'Produk beserta fotonya akan dihapus permanen.',
                                          );
                                          if (!ok) return;
                                          try {
                                            final repo =
                                                await ref.read(productRepositoryProvider.future);
                                            await repo.delete(p.id);
                                            ref.invalidate(productsListProvider);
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
                                Text(p.name, style: AppTypography.cardTitle, maxLines: 1),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Text(
                                      p.price ?? '-',
                                      style: AppTypography.label.copyWith(color: AppColors.electricBlue),
                                    ),
                                    const Spacer(),
                                    Text('${p.benefits.length} keunggulan', style: AppTypography.caption),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
              loading: () => const SkeletonBox(height: 220),
              error: (e, _) => EmptyState(
                icon: Icons.error_outline,
                title: 'Gagal memuat produk',
                description: '$e',
                actionLabel: 'Coba lagi',
                onAction: () => ref.invalidate(productsListProvider),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
