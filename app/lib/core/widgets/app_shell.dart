import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/projects/presentation/providers.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../utils/responsive.dart';
import 'app_widgets.dart';

class _NavItem {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.path,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final String path;
}

const _navItems = [
  _NavItem(
    label: 'Proyek',
    icon: Icons.movie_creation_outlined,
    activeIcon: Icons.movie_creation_rounded,
    path: '/projects',
  ),
  _NavItem(
    label: 'Karakter',
    icon: Icons.face_retouching_natural_outlined,
    activeIcon: Icons.face_retouching_natural_rounded,
    path: '/characters',
  ),
  _NavItem(
    label: 'Produk',
    icon: Icons.shopping_bag_outlined,
    activeIcon: Icons.shopping_bag_rounded,
    path: '/products',
  ),
  _NavItem(
    label: 'Import',
    icon: Icons.download_for_offline_outlined,
    activeIcon: Icons.download_for_offline_rounded,
    path: '/imports',
  ),
  _NavItem(
    label: 'Pengaturan',
    icon: Icons.settings_outlined,
    activeIcon: Icons.settings_rounded,
    path: '/settings/general',
  ),
];

/// Responsive AppShell:
/// - Mobile (<600): Floating dark pill bottom navigation dock (inspired by Screenshot 1)
/// - Tablet (600-1100): Compact 72px SideRail
/// - Desktop (>1100): Expandable 240px/72px SideRail
class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    this.pendingImportsCount = 0,
    this.activeJobsCount = 0,
  });

  final StatefulNavigationShell navigationShell;
  final int pendingImportsCount;
  final int activeJobsCount;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _railExpanded = true;

  void _goBranch(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  void _showJobsModal() {
    ref.invalidate(jobsListProvider);
    showDialog<void>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final jobsAsync = ref.watch(jobsListProvider);
          return AlertDialog(
            title: Row(
              children: [
                Text('Antrean & Riwayat Job', style: AppTypography.sectionTitle),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  onPressed: () => ref.invalidate(jobsListProvider),
                ),
              ],
            ),
            content: SizedBox(
              width: 480,
              height: 360,
              child: jobsAsync.when(
                data: (jobs) {
                  if (jobs.isEmpty) {
                    return const Center(child: Text('Belum ada job yang dijalankan.'));
                  }
                  return ListView.separated(
                    itemCount: jobs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final j = jobs[i];
                      final color = switch (j.status) {
                        'done' => AppColors.signalGreen,
                        'failed' => AppColors.dangerRed,
                        'running' => AppColors.electricBlue,
                        _ => AppColors.solarOrange,
                      };
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.obsidian,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.strokeSubtle),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(j.kind.toUpperCase(), style: AppTypography.label),
                                const Spacer(),
                                Text(
                                  '${j.status} (${(j.progress * 100).round()}%)',
                                  style: AppTypography.caption.copyWith(
                                    color: color,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            if (j.error != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                j.error!,
                                style: AppTypography.caption.copyWith(color: AppColors.dangerRed),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
                },
                loading: () => const SkeletonBox(height: 120),
                error: (e, _) => Center(child: Text('Error: $e')),
              ),
            ),
            actions: [
              PrimaryButton(label: 'Tutup', onPressed: () => Navigator.pop(ctx)),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = context.screenClass;
    final isMobile = screen == ScreenClass.mobile;
    final canExpandRail = screen == ScreenClass.desktop || screen == ScreenClass.wide;
    final expanded = canExpandRail && _railExpanded;

    final bodyWidget = isMobile
        ? Scaffold(
            backgroundColor: AppColors.obsidian,
            body: SafeArea(
              bottom: false,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 78),
                      child: widget.navigationShell,
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 14,
                    child: _MobileFloatingDock(
                      currentIndex: widget.navigationShell.currentIndex,
                      pendingImportsCount: widget.pendingImportsCount,
                      onTap: _goBranch,
                    ),
                  ),
                ],
              ),
            ),
          )
        : Scaffold(
            backgroundColor: AppColors.obsidian,
            body: Row(
              children: [
                AnimatedContainer(
                  duration: AppMotion.base,
                  curve: AppMotion.curve,
                  width: expanded ? AppDimens.railExpanded : AppDimens.railCollapsed,
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceElevated,
                    border: Border(
                      right: BorderSide(color: AppColors.strokeSubtle),
                    ),
                  ),
                  child: SafeArea(
                    child: Column(
                      children: [
                        const SizedBox(height: 16),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [AppColors.electricBlue, AppColors.solarOrange],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.auto_awesome_motion_rounded,
                                  color: AppColors.pureWhite,
                                  size: 22,
                                ),
                              ),
                              if (expanded) ...[
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'AffiliateClip',
                                    style: AppTypography.sectionTitle.copyWith(fontSize: 16),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Expanded(
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            itemCount: _navItems.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 6),
                            itemBuilder: (context, index) {
                              final item = _navItems[index];
                              final selected = widget.navigationShell.currentIndex == index;
                              final badge = index == 3 ? widget.pendingImportsCount : 0;

                              return Tooltip(
                                message: expanded ? '' : item.label,
                                child: InkWell(
                                  onTap: () => _goBranch(index),
                                  borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                                  child: AnimatedContainer(
                                    duration: AppMotion.fast,
                                    height: 46,
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? AppColors.surfacePressed
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                                    ),
                                    child: Row(
                                      children: [
                                        AnimatedContainer(
                                          duration: AppMotion.fast,
                                          width: 3,
                                          height: selected ? 20 : 0,
                                          margin: const EdgeInsets.only(right: 10),
                                          decoration: BoxDecoration(
                                            color: AppColors.pureWhite,
                                            borderRadius: BorderRadius.circular(2),
                                          ),
                                        ),
                                        Badge(
                                          isLabelVisible: badge > 0,
                                          backgroundColor: AppColors.solarOrange,
                                          label: Text('$badge'),
                                          child: Icon(
                                            selected ? item.activeIcon : item.icon,
                                            size: 21,
                                            color: selected
                                                ? AppColors.pureWhite
                                                : AppColors.textSecondary,
                                          ),
                                        ),
                                        if (expanded) ...[
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              item.label,
                                              style: AppTypography.label.copyWith(
                                                color: selected
                                                    ? AppColors.pureWhite
                                                    : AppColors.textSecondary,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: InkWell(
                            onTap: _showJobsModal,
                            borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                            child: Container(
                              height: 42,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: AppColors.obsidian,
                                borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                                border: Border.all(color: AppColors.strokeSubtle),
                              ),
                              child: Row(
                                mainAxisAlignment: expanded
                                    ? MainAxisAlignment.start
                                    : MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.bolt_rounded,
                                      size: 18, color: AppColors.electricBlue),
                                  if (expanded) ...[
                                    const SizedBox(width: 10),
                                    Text('Antrean Job', style: AppTypography.label),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (canExpandRail)
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: IconButton(
                              onPressed: () => setState(() => _railExpanded = !_railExpanded),
                              tooltip: expanded ? 'Perkecil sidebar' : 'Perluas sidebar',
                              icon: Icon(
                                expanded
                                    ? Icons.keyboard_double_arrow_left_rounded
                                    : Icons.keyboard_double_arrow_right_rounded,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: SafeArea(
                    left: false,
                    child: widget.navigationShell,
                  ),
                ),
              ],
            ),
          );

    // Global Keyboard Shortcuts (DESIGN 10: Ctrl+N new project, Ctrl+1..5 rail navigation)
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
            context.push('/projects/new'),
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () => _goBranch(0),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () => _goBranch(1),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () => _goBranch(2),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () => _goBranch(3),
        const SingleActivator(LogicalKeyboardKey.digit5, control: true): () => _goBranch(4),
      },
      child: Focus(autofocus: true, child: bodyWidget),
    );
  }
}

class _MobileFloatingDock extends StatelessWidget {
  const _MobileFloatingDock({
    required this.currentIndex,
    required this.pendingImportsCount,
    required this.onTap,
  });

  final int currentIndex;
  final int pendingImportsCount;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: AppColors.surfaceElevated.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(_navItems.length, (i) {
              final item = _navItems[i];
              final selected = i == currentIndex;
              final badge = i == 3 ? pendingImportsCount : 0;
              return Expanded(
                child: InkWell(
                  onTap: () => onTap(i),
                  borderRadius: BorderRadius.circular(18),
                  child: AnimatedContainer(
                    duration: AppMotion.fast,
                    margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.surfacePressed : Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Badge(
                          isLabelVisible: badge > 0,
                          backgroundColor: AppColors.solarOrange,
                          label: Text('$badge'),
                          child: Icon(
                            selected ? item.activeIcon : item.icon,
                            size: 20,
                            color: selected ? AppColors.pureWhite : AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.label,
                          style: AppTypography.caption.copyWith(
                            fontSize: 10,
                            color: selected ? AppColors.pureWhite : AppColors.textMuted,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
