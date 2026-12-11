import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/projects/domain/project_entity.dart';
import '../../features/projects/presentation/providers.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'app_widgets.dart';

/// Shows a live, non-dismissible progress dialog that polls GET /api/v1/jobs/{id}
/// until the job completes, fails, or is cancelled.
Future<JobEntity?> showJobProgressDialog(
  BuildContext context, {
  required WidgetRef ref,
  required JobEntity initialJob,
  required String title,
  String? subtitle,
}) {
  return showDialog<JobEntity>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _JobProgressDialog(
      ref: ref,
      initialJob: initialJob,
      title: title,
      subtitle: subtitle,
    ),
  );
}

/// Shows a simple blocking loading dialog while a synchronous/upload task runs.
Future<T> runWithLoadingDialog<T>(
  BuildContext context, {
  required String message,
  required Future<T> Function() action,
}) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.electricBlue,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(child: Text(message, style: AppTypography.body)),
            ],
          ),
        ),
      ),
    ),
  );

  try {
    final result = await action();
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    return result;
  } catch (e) {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    rethrow;
  }
}

class _JobProgressDialog extends StatefulWidget {
  const _JobProgressDialog({
    required this.ref,
    required this.initialJob,
    required this.title,
    this.subtitle,
  });

  final WidgetRef ref;
  final JobEntity initialJob;
  final String title;
  final String? subtitle;

  @override
  State<_JobProgressDialog> createState() => _JobProgressDialogState();
}

class _JobProgressDialogState extends State<_JobProgressDialog> {
  late JobEntity _job;
  Timer? _timer;
  bool _cancelling = false;

  bool get _isTerminal =>
      _job.status == 'done' || _job.status == 'failed' || _job.status == 'cancelled';

  @override
  void initState() {
    super.initState();
    _job = widget.initialJob;
    _startPolling();
  }

  void _startPolling() {
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      if (_isTerminal) {
        _timer?.cancel();
        return;
      }
      try {
        final repo = await widget.ref.read(projectRepositoryProvider.future);
        final updated = await repo.getJob(_job.id);
        if (!mounted) return;
        setState(() => _job = updated);
        if (_isTerminal) {
          _timer?.cancel();
          widget.ref.invalidate(jobsListProvider);
          if (_job.projectId != null) {
            widget.ref.invalidate(projectAssetsProvider(_job.projectId!));
            widget.ref.invalidate(projectScenesProvider(_job.projectId!));
            widget.ref.invalidate(projectDetailProvider(_job.projectId!));
          }
        }
      } catch (_) {}
    });
  }

  Future<void> _cancelJob() async {
    setState(() => _cancelling = true);
    _timer?.cancel();
    try {
      final repo = await widget.ref.read(projectRepositoryProvider.future);
      final updated = await repo.cancelJob(_job.id).timeout(const Duration(seconds: 4));
      if (mounted) {
        Navigator.of(context).pop(updated);
        return;
      }
    } catch (_) {}
    if (mounted) {
      Navigator.of(context).pop(_job);
    }
  }

  String? get _outputRelativePath {
    final p = _job.payload;
    if (p == null || p.isEmpty) return null;
    try {
      final map = jsonDecode(p) as Map<String, dynamic>;
      return map['path']?.toString();
    } catch (_) {
      return null;
    }
  }

  String? get _outputAbsolutePath {
    final rel = _outputRelativePath;
    if (rel == null || kIsWeb) return null;
    final localAppData = Platform.environment['LOCALAPPDATA'];
    if (localAppData == null) return null;
    final normalized = rel.replaceAll('/', Platform.pathSeparator);
    return '$localAppData${Platform.pathSeparator}AffiliateClip${Platform.pathSeparator}data${Platform.pathSeparator}$normalized';
  }

  Future<void> _openOutputFolder() async {
    final abs = _outputAbsolutePath;
    if (abs == null || !Platform.isWindows) return;
    final file = File(abs);
    if (file.existsSync()) {
      await Process.run('explorer.exe', ['/select,', abs]);
    } else if (file.parent.existsSync()) {
      await Process.run('explorer.exe', [file.parent.path]);
    }
  }

  Future<void> _openOutputFile() async {
    final abs = _outputAbsolutePath;
    if (abs == null || !Platform.isWindows) return;
    if (File(abs).existsSync()) {
      await Process.run('cmd', ['/c', 'start', '', abs]);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pct = (_job.progress * 100).clamp(0, 100).round();
    final Color accent;
    final IconData statusIcon;
    final String statusText;

    switch (_job.status) {
      case 'done':
        accent = AppColors.signalGreen;
        statusIcon = Icons.check_circle_rounded;
        statusText = 'Selesai!';
      case 'failed':
        accent = AppColors.dangerRed;
        statusIcon = Icons.error_rounded;
        statusText = 'Proses gagal';
      case 'cancelled':
        accent = AppColors.solarOrange;
        statusIcon = Icons.cancel_rounded;
        statusText = 'Dibatalkan';
      case 'running':
        accent = AppColors.electricBlue;
        statusIcon = Icons.autorenew_rounded;
        statusText = 'Sedang memproses ($pct%)...';
      default:
        accent = AppColors.solarOrange;
        statusIcon = Icons.schedule_rounded;
        statusText = 'Menunggu antrean...';
    }

    final relPath = _outputRelativePath;
    final absPath = _outputAbsolutePath;

    return PopScope(
      canPop: _isTerminal,
      child: AlertDialog(
        title: Row(
          children: [
            Icon(statusIcon, color: accent, size: 24),
            const SizedBox(width: 10),
            Expanded(child: Text(widget.title, style: AppTypography.sectionTitle)),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.subtitle != null) ...[
                Text(widget.subtitle!, style: AppTypography.bodySmall),
                const SizedBox(height: 14),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(statusText, style: AppTypography.label.copyWith(color: accent)),
                  Text('$pct%', style: AppTypography.timecode.copyWith(color: AppColors.pureWhite)),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: _job.status == 'queued' || (_job.status == 'running' && _job.progress <= 0.01)
                      ? null
                      : _job.progress.clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: AppColors.obsidian,
                  color: accent,
                ),
              ),
              if (_job.status == 'failed' && _job.error != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.dangerRed.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                    border: Border.all(color: AppColors.dangerRed.withValues(alpha: 0.5)),
                  ),
                  child: SelectableText(
                    _job.error!,
                    style: AppTypography.bodySmall.copyWith(color: AppColors.pureWhite),
                  ),
                ),
              ],
              if (_job.status == 'done' && relPath != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.signalGreen.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppDimens.radiusControl),
                    border: Border.all(color: AppColors.signalGreen.withValues(alpha: 0.45)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('File berhasil dibuat:', style: AppTypography.caption),
                      const SizedBox(height: 4),
                      SelectableText(
                        absPath ?? relPath,
                        style: AppTypography.promptMono.copyWith(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          if (!_isTerminal)
            SecondaryButton(
              label: _cancelling ? 'Membatalkan...' : 'Batalkan',
              accentColor: AppColors.dangerRed,
              onPressed: _cancelling ? null : _cancelJob,
            )
          else ...[
            if (_job.status == 'done' && absPath != null && Platform.isWindows) ...[
              SecondaryButton(
                label: 'Buka Folder',
                icon: Icons.folder_open_rounded,
                onPressed: _openOutputFolder,
              ),
              if (absPath.toLowerCase().endsWith('.mp4'))
                SecondaryButton(
                  label: 'Putar Video',
                  icon: Icons.play_arrow_rounded,
                  accentColor: AppColors.electricBlue,
                  onPressed: _openOutputFile,
                ),
            ],
            PrimaryButton(
              label: 'Tutup',
              onPressed: () => Navigator.of(context).pop(_job),
            ),
          ],
        ],
      ),
    );
  }
}
