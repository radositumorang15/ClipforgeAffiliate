import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../characters/domain/character_entity.dart';
import '../../../products/domain/product_entity.dart';
import '../providers.dart';

class NewProjectPage extends ConsumerStatefulWidget {
  const NewProjectPage({super.key});

  @override
  ConsumerState<NewProjectPage> createState() => _NewProjectPageState();
}

class _NewProjectPageState extends ConsumerState<NewProjectPage> {
  int _step = 0;
  CharacterEntity? _character;
  ProductEntity? _product;
  OutfitEntity? _outfit;
  String _template = 'problem_solution';
  int _duration = 30;
  final _titleCtrl = TextEditingController();
  final _settingCtrl = TextEditingController(text: 'Kamar aesthetic terang cahaya matahari');
  bool _creating = false;

  static const _stepLabels = ['Karakter', 'Produk', 'Outfit', 'Gaya', 'Ringkasan'];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _settingCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_character == null || _product == null) return;
    setState(() => _creating = true);
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      final title = _titleCtrl.text.trim().isEmpty
          ? '${_product!.name} — ${_character!.name}'
          : _titleCtrl.text.trim();
      final project = await repo.createProject(
        title: title,
        characterId: _character!.id,
        productId: _product!.id,
        outfitId: _product!.isWearable ? null : _outfit?.id,
        template: _template,
        targetDurationSec: _duration,
        setting: _settingCtrl.text.trim(),
      );
      ref.invalidate(projectsListProvider);
      if (mounted) {
        context.go('/projects/${project.id}/script');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuat proyek: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final charsAsync = ref.watch(charactersListProvider);
    final prodsAsync = ref.watch(productsListProvider);
    final pad = context.pagePadding;

    return Scaffold(
      backgroundColor: AppColors.obsidian,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GlassCircleButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Tutup',
                    onPressed: () => context.pop(),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text('Buat Proyek Video Baru', style: AppTypography.pageTitle),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Stepper pills
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(_stepLabels.length, (i) {
                    final active = i == _step;
                    final done = i < _step;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: active
                              ? AppColors.pureWhite
                              : done
                                  ? AppColors.signalGreen.withValues(alpha: 0.16)
                                  : AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                          border: Border.all(
                            color: active
                                ? AppColors.pureWhite
                                : done
                                    ? AppColors.signalGreen
                                    : AppColors.strokeSubtle,
                          ),
                        ),
                        child: Text(
                          '${i + 1}. ${_stepLabels[i]}',
                          style: AppTypography.label.copyWith(
                            color: active
                                ? AppColors.obsidian
                                : done
                                    ? AppColors.signalGreen
                                    : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 22),

              // Step body
              Expanded(
                child: SingleChildScrollView(
                  child: switch (_step) {
                    0 => _buildCharacterStep(charsAsync),
                    1 => _buildProductStep(prodsAsync),
                    2 => _buildOutfitStep(),
                    3 => _buildStyleStep(),
                    _ => _buildSummaryStep(),
                  },
                ),
              ),

              const SizedBox(height: 16),
              Row(
                children: [
                  if (_step > 0) ...[
                    SecondaryButton(
                      label: 'Kembali',
                      onPressed: () => setState(() => _step--),
                    ),
                    const SizedBox(width: 12),
                  ],
                  const Spacer(),
                  PrimaryButton(
                    label: _step == 4 ? 'Buat dan Lanjut ke Script' : 'Lanjut',
                    loading: _creating,
                    onPressed: _canProceed
                        ? () {
                            if (_step < 4) {
                              setState(() => _step++);
                            } else {
                              _submit();
                            }
                          }
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _canProceed => switch (_step) {
        0 => _character != null,
        1 => _product != null,
        _ => true,
      };

  Widget _buildCharacterStep(AsyncValue<List<CharacterEntity>> charsAsync) {
    return charsAsync.when(
      data: (chars) {
        if (chars.isEmpty) {
          return EmptyState(
            icon: Icons.face_retouching_natural_rounded,
            title: 'Belum ada karakter',
            description: 'Buat karakter AI dulu di menu Karakter sebelum membuat proyek.',
            actionLabel: 'Buka Karakter',
            onAction: () => context.go('/characters'),
          );
        }
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: chars.map((c) {
            final selected = _character?.id == c.id;
            return InkWell(
              onTap: () => setState(() {
                _character = c;
                _outfit = null;
              }),
              borderRadius: BorderRadius.circular(AppDimens.radiusCard),
              child: Container(
                width: 240,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: selected ? AppColors.surfacePressed : AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                  border: Border.all(
                    color: selected ? AppColors.electricBlue : AppColors.strokeSubtle,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: AppColors.charcoalMid,
                          child: Icon(Icons.person_rounded, color: AppColors.pureWhite),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(c.name, style: AppTypography.cardTitle, maxLines: 1),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      c.identityPrompt,
                      style: AppTypography.bodySmall,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
      loading: () => const SkeletonBox(height: 140),
      error: (e, _) => Text('Error: $e'),
    );
  }

  Widget _buildProductStep(AsyncValue<List<ProductEntity>> prodsAsync) {
    return prodsAsync.when(
      data: (prods) {
        if (prods.isEmpty) {
          return EmptyState(
            icon: Icons.shopping_bag_rounded,
            title: 'Belum ada produk',
            description: 'Tambahkan produk affiliate di menu Produk terlebih dahulu.',
            actionLabel: 'Buka Produk',
            onAction: () => context.go('/products'),
          );
        }
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: prods.map((p) {
            final selected = _product?.id == p.id;
            return InkWell(
              onTap: () => setState(() => _product = p),
              borderRadius: BorderRadius.circular(AppDimens.radiusCard),
              child: Container(
                width: 250,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: selected ? AppColors.surfacePressed : AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                  border: Border.all(
                    color: selected ? AppColors.electricBlue : AppColors.strokeSubtle,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(p.name, style: AppTypography.cardTitle, maxLines: 1),
                        ),
                        if (p.isWearable)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.solarOrange.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'Pakaian',
                              style: AppTypography.caption.copyWith(color: AppColors.solarOrange),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(p.price ?? 'Harga fleksibel', style: AppTypography.bodySmall),
                    const SizedBox(height: 6),
                    Text(
                      '${p.benefits.length} keunggulan',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
      loading: () => const SkeletonBox(height: 140),
      error: (e, _) => Text('Error: $e'),
    );
  }

  Widget _buildOutfitStep() {
    if (_product?.isWearable == true) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.electricBlue.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          border: Border.all(color: AppColors.electricBlue),
        ),
        child: Row(
          children: [
            const Icon(Icons.checkroom_rounded, color: AppColors.electricBlue, size: 32),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Outfit Otomatis: Dari Foto Produk', style: AppTypography.sectionTitle),
                  const SizedBox(height: 6),
                  Text(
                    'Karena "${_product!.name}" ditandai sebagai Produk Pakaian, prompt akan otomatis mewajibkan motif, warna, dan potongan sama persis dengan foto produk.',
                    style: AppTypography.bodySmall.copyWith(color: AppColors.pureWhite),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final charId = _character?.id;
    if (charId == null) return const SizedBox.shrink();
    final outfitsAsync = ref.watch(characterOutfitsProvider(charId));

    return outfitsAsync.when(
      data: (outfits) {
        if (outfits.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(AppDimens.radiusCard),
              border: Border.all(color: AppColors.strokeSubtle),
            ),
            child: Text(
              'Lemari ${_character!.name} belum memiliki outfit. Kamu tetap bisa lanjut (outfit kasual netral) atau tambahkan outfit di halaman Karakter nanti.',
              style: AppTypography.bodySmall,
            ),
          );
        }
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: outfits.map((o) {
            final selected = _outfit?.id == o.id;
            return InkWell(
              onTap: () => setState(() => _outfit = selected ? null : o),
              borderRadius: BorderRadius.circular(AppDimens.radiusControl),
              child: Container(
                width: 210,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: selected ? AppColors.surfacePressed : AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                  border: Border.all(
                    color: selected ? AppColors.electricBlue : AppColors.strokeSubtle,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.name, style: AppTypography.cardTitle),
                    const SizedBox(height: 4),
                    Text(o.description ?? 'Lemari', style: AppTypography.bodySmall, maxLines: 2),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
      loading: () => const SkeletonBox(height: 120),
      error: (e, _) => Text('Error: $e'),
    );
  }

  Widget _buildStyleStep() {
    const templates = [
      ('problem_solution', 'Problem–Solution', 'Hook masalah → solusi → fitur → CTA'),
      ('showcase', 'Unboxing / Showcase', 'Hook → tunjukkan produk → detail → CTA'),
      ('review', 'Review Singkat', 'Hook → pengalaman → kelebihan → CTA'),
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _titleCtrl,
            decoration: InputDecoration(
              labelText: 'Judul Proyek',
              hintText: '${_product?.name ?? "Video"} — ${_character?.name ?? ""}',
            ),
          ),
          const SizedBox(height: 18),
          Text('Template Gaya', style: AppTypography.sectionTitle),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: templates.map((t) {
              final active = _template == t.$1;
              return InkWell(
                onTap: () => setState(() => _template = t.$1),
                borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                child: Container(
                  width: 200,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: active ? AppColors.surfacePressed : AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                    border: Border.all(
                      color: active ? AppColors.electricBlue : AppColors.strokeSubtle,
                      width: active ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.$2, style: AppTypography.cardTitle),
                      const SizedBox(height: 4),
                      Text(t.$3, style: AppTypography.caption),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          Text('Durasi Target', style: AppTypography.sectionTitle),
          const SizedBox(height: 10),
          Row(
            children: [15, 30, 45].map((sec) {
              final active = _duration == sec;
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: ChoiceChip(
                  label: Text('$sec detik'),
                  selected: active,
                  onSelected: (_) => setState(() => _duration = sec),
                  selectedColor: AppColors.pureWhite,
                  labelStyle: AppTypography.label.copyWith(
                    color: active ? AppColors.obsidian : AppColors.pureWhite,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _settingCtrl,
            decoration: const InputDecoration(
              labelText: 'Lokasi / Latar',
              hintText: 'Kamar aesthetic terang, ruang tamu minimalis...',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryStep() {
    return Container(
      constraints: const BoxConstraints(maxWidth: 560),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.strokeSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ringkasan Proyek', style: AppTypography.sectionTitle),
          const SizedBox(height: 14),
          _summaryRow('Karakter', _character?.name ?? '-'),
          _summaryRow('Produk', _product?.name ?? '-'),
          _summaryRow(
            'Outfit',
            _product?.isWearable == true
                ? 'Otomatis dari foto produk'
                : (_outfit?.name ?? 'Default kasual netral'),
          ),
          _summaryRow('Template', _template),
          _summaryRow('Durasi Target', '$_duration detik'),
          _summaryRow('Lokasi / Latar', _settingCtrl.text.trim()),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 130, child: Text(label, style: AppTypography.bodySmall)),
          Expanded(child: Text(value, style: AppTypography.cardTitle)),
        ],
      ),
    );
  }
}
