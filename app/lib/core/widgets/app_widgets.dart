import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

class GlassPill extends StatelessWidget {
  const GlassPill({
    super.key,
    required this.label,
    this.icon,
    this.light = false,
    this.textColor = AppColors.pureWhite,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool light;
  final Color textColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = ClipRRect(
      borderRadius: BorderRadius.circular(AppDimens.radiusPill),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: light ? AppColors.glassLightFill : AppColors.glassDarkFill,
            borderRadius: BorderRadius.circular(AppDimens.radiusPill),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13, color: textColor),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: AppTypography.timecode.copyWith(color: textColor),
              ),
            ],
          ),
        ),
      ),
    );

    if (onTap == null) return pill;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: pill),
    );
  }
}

class GlassCircleButton extends StatelessWidget {
  const GlassCircleButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 38,
    this.iconColor = AppColors.pureWhite,
    this.light = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final Color iconColor;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final btn = ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Material(
          color: light ? AppColors.glassLightFill : AppColors.glassDarkFill,
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
          ),
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: btn) : btn;
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final child = SizedBox(
      height: 44,
      width: expanded ? double.infinity : null,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.pureWhite,
          foregroundColor: AppColors.obsidian,
          disabledBackgroundColor: AppColors.charcoalMid,
          disabledForegroundColor: AppColors.textMuted,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimens.radiusPill),
          ),
        ),
        child: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.obsidian,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    label,
                    style: AppTypography.label.copyWith(
                      color: AppColors.obsidian,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
      ),
    );
    return child;
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.accentColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final fg = accentColor ?? AppColors.pureWhite;
    return SizedBox(
      height: 42,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surfaceElevated,
          foregroundColor: fg,
          side: BorderSide(
            color: accentColor?.withValues(alpha: 0.6) ?? AppColors.strokeSubtle,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimens.radiusPill),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: fg),
              const SizedBox(width: 8),
            ],
            Text(label, style: AppTypography.label.copyWith(color: fg)),
          ],
        ),
      ),
    );
  }
}

class IconToolButton extends StatelessWidget {
  const IconToolButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppDimens.radiusControl),
        child: AnimatedContainer(
          duration: AppMotion.fast,
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: active ? AppColors.surfacePressed : AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(AppDimens.radiusControl),
            border: Border.all(
              color: active ? AppColors.electricBlue : AppColors.strokeSubtle,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Icon(
            icon,
            size: 22,
            color: active ? AppColors.pureWhite : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class AppSearchBar extends StatelessWidget {
  const AppSearchBar({
    super.key,
    required this.controller,
    this.hint = 'Cari proyek...',
    this.onChanged,
    this.onFilterTap,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onFilterTap;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: AppTypography.body,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMuted, size: 20),
        suffixIcon: onFilterTap != null
            ? IconButton(
                icon: const Icon(Icons.tune_rounded, color: AppColors.textSecondary, size: 20),
                onPressed: onFilterTap,
                tooltip: 'Filter',
              )
            : null,
      ),
    );
  }
}

class StatusBadge extends StatefulWidget {
  const StatusBadge({
    super.key,
    required this.status,
    this.compact = false,
  });

  final SceneStatus status;
  final bool compact;

  @override
  State<StatusBadge> createState() => _StatusBadgeState();
}

class _StatusBadgeState extends State<StatusBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    if (widget.status == SceneStatus.awaiting) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant StatusBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.status == SceneStatus.awaiting && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (widget.status != SceneStatus.awaiting && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.status.color;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 8 : 10,
        vertical: widget.compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppDimens.radiusPill),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ScaleTransition(
            scale: Tween(begin: 1.0, end: 1.4).animate(
              CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
            ),
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            widget.status.label,
            style: AppTypography.caption.copyWith(
              color: widget.status == SceneStatus.pending
                  ? AppColors.textSecondary
                  : color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class AwaitingBanner extends StatelessWidget {
  const AwaitingBanner({
    super.key,
    required this.sceneIdx,
    required this.kindLabel,
    required this.onCancel,
  });

  final int sceneIdx;
  final String kindLabel;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.solarOrange.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppDimens.radiusControl),
        border: Border.all(color: AppColors.solarOrange.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const StatusBadge(status: SceneStatus.awaiting, compact: true),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Menunggu file untuk Scene $sceneIdx ($kindLabel) dari folder Downloads',
              style: AppTypography.bodySmall.copyWith(color: AppColors.pureWhite),
            ),
          ),
          TextButton(
            onPressed: onCancel,
            child: Text(
              'Batal',
              style: AppTypography.label.copyWith(color: AppColors.solarOrange),
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.strokeSubtle),
                ),
                child: Icon(icon, size: 36, color: AppColors.charcoalMid),
              ),
              const SizedBox(height: 16),
              Text(title, style: AppTypography.sectionTitle, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                description,
                style: AppTypography.bodySmall,
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                PrimaryButton(label: actionLabel!, onPressed: onAction),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 180,
    this.radius = AppDimens.radiusCard,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.strokeSubtle),
      ),
    );
  }
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Hapus',
  bool destructive = true,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: AppTypography.sectionTitle),
      content: Text(message, style: AppTypography.bodySmall),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('Batal', style: AppTypography.label.copyWith(color: AppColors.textSecondary)),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: destructive ? AppColors.dangerRed : AppColors.pureWhite,
            foregroundColor: destructive ? AppColors.pureWhite : AppColors.obsidian,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDimens.radiusPill),
            ),
          ),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return res ?? false;
}
