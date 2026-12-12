import 'dart:async';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../../../core/platform/sidecar_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../core/widgets/job_progress_dialog.dart';
import '../../domain/project_entity.dart';
import '../providers.dart';

/// Audio & Render Editor Stage with real in-app media_kit 9:16 Video Player,
/// Indonesian Neural TTS, custom Voiceover Upload, Music Mix, and live Timeline.
class EditorTimelineStage extends ConsumerStatefulWidget {
  const EditorTimelineStage({
    super.key,
    required this.projectId,
    required this.isRenderMode,
  });

  final String projectId;
  final bool isRenderMode;

  @override
  ConsumerState<EditorTimelineStage> createState() => _EditorTimelineStageState();
}

class _EditorTimelineStageState extends ConsumerState<EditorTimelineStage> {
  late final Player _player;
  late final VideoController _videoCtrl;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<bool>? _playSub;

  double _playheadSec = 0.0;
  double _speed = 1.0;
  bool _playing = false;
  double _musicVolume = 0.14;
  double _sceneGapSec = 0.25;
  String _subtitleStyle = 'orange_bold'; // orange_bold | minimal_white | electric_blue
  String _editingPreset = 'showcase'; // cepat | showcase | santai
  bool _rendering = false;
  bool _autoSyncing = false;
  double _autoSyncProgress = 0.0;
  String? _autoSyncLabel;
  bool _autoSyncedOnOpen = false;
  String? _loadedAssetId;
  String _ttsVoice = 'id-ID-GadisNeural';
  bool _keepClipAudio = false;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _videoCtrl = VideoController(_player);
    _posSub = _player.stream.position.listen((pos) {
      if (mounted) {
        setState(() => _playheadSec = pos.inMilliseconds / 1000.0);
      }
    });
    _playSub = _player.stream.playing.listen((isPlaying) {
      if (mounted) setState(() => _playing = isPlaying);
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _playSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  bool _playAfterReload = false;
  int _reloadNonce = 0;

  void _syncVideoSource(List<AssetEntity> assets, BackendConnection? conn) {
    if (conn == null) return;
    final renders = assets.where((a) => a.kind == 'render').toList();
    if (renders.isEmpty) return;
    final latest = renders.first;
    final cacheKey = '${latest.id}_$_reloadNonce';
    if (_loadedAssetId == cacheKey) return;
    _loadedAssetId = cacheKey;
    final shouldPlay = _playAfterReload;
    _playAfterReload = false;
    final url = '${conn.fileUrl(latest.path)}?v=${latest.id}&t=$_reloadNonce';
    _player.open(Media(url, httpHeaders: conn.authHeaders), play: shouldPlay);
  }

  /// Automatically merges clips + voiceover + music into preview.mp4 and loads it
  /// directly into the 9:16 preview frame without popping up an export dialog.
  Future<void> _autoSyncPreview({
    String label = 'Menyinkronkan video, TTS & musik...',
    bool autoPlay = true,
  }) async {
    if (_autoSyncing || _rendering || !mounted) return;
    setState(() {
      _autoSyncing = true;
      _autoSyncProgress = 0.0;
      _autoSyncLabel = label;
    });
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      final job = await repo.triggerRender(
        widget.projectId,
        mode: 'preview',
        musicVolume: _musicVolume,
        editingPreset: _editingPreset,
        keepClipAudio: _keepClipAudio,
      );
      ref.invalidate(jobsListProvider);

      for (var i = 0; i < 180; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (!mounted) return;
        final updated = await repo.getJob(job.id);
        setState(() => _autoSyncProgress = updated.progress);
        if (updated.status == 'done') {
          _playAfterReload = autoPlay;
          _reloadNonce++;
          _loadedAssetId = null; // force media_kit reload directly in the 9:16 frame
          ref.invalidate(projectScenesProvider(widget.projectId));
          ref.invalidate(projectAssetsProvider(widget.projectId));
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Preview siap & langsung diputar di bingkai 9:16!'),
              ),
            );
          }
          break;
        } else if (updated.status == 'failed' || updated.status == 'cancelled') {
          if (mounted && updated.error != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Gagal preview: ${updated.error}')),
            );
          }
          break;
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _autoSyncing = false;
          _autoSyncLabel = null;
        });
      }
    }
  }

  Future<void> _generateVoiceover() async {
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      await repo.putSettings({'tts_voice': _ttsVoice});
      final job = await repo.triggerVoiceover(widget.projectId);
      ref.invalidate(jobsListProvider);
      if (mounted) {
        final done = await showJobProgressDialog(
          context,
          ref: ref,
          initialJob: job,
          title: 'Generate Voiceover AI ($_ttsVoice)',
          subtitle: 'Membuat suara narasi bahasa Indonesia lalu menyinkronkan ke preview...',
        );
        if (done?.status == 'done' && mounted) {
          ref.invalidate(projectScenesProvider(widget.projectId));
          ref.invalidate(projectAssetsProvider(widget.projectId));
          await _autoSyncPreview(label: 'Menyinkronkan TTS + Musik ke Preview...');
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _uploadVoiceover() async {
    final res = await FilePicker.pickFiles(type: FileType.audio);
    final path = res.firstOrNull?.path;
    if (path == null || !mounted) return;
    try {
      await runWithLoadingDialog(
        context,
        message: 'Mengunggah rekaman voiceover...',
        action: () async {
          final repo = await ref.read(projectRepositoryProvider.future);
          await repo.uploadVoiceover(widget.projectId, path);
        },
      );
      ref.invalidate(projectAssetsProvider(widget.projectId));
      if (mounted) {
        await _autoSyncPreview(label: 'Menyinkronkan Rekaman + Musik ke Preview...');
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _uploadMusic() async {
    final res = await FilePicker.pickFiles(type: FileType.audio);
    final path = res.firstOrNull?.path;
    if (path == null || !mounted) return;
    try {
      await runWithLoadingDialog(
        context,
        message: 'Mengunggah musik latar...',
        action: () async {
          final repo = await ref.read(projectRepositoryProvider.future);
          await repo.uploadMusic(widget.projectId, path);
        },
      );
      ref.invalidate(projectAssetsProvider(widget.projectId));
      if (mounted) {
        await _autoSyncPreview(label: 'Menyinkronkan Musik + Voiceover ke Preview...');
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _triggerRender(String mode) async {
    setState(() => _rendering = true);
    try {
      final repo = await ref.read(projectRepositoryProvider.future);
      final job = await repo.triggerRender(
        widget.projectId,
        mode: mode,
        musicVolume: _musicVolume,
        editingPreset: _editingPreset,
        keepClipAudio: _keepClipAudio,
      );
      ref.invalidate(jobsListProvider);
      if (mounted) {
        final done = await showJobProgressDialog(
          context,
          ref: ref,
          initialJob: job,
          title: mode == 'final' ? 'Export Final 1080p' : 'Render Preview 540p',
          subtitle: mode == 'final'
              ? 'Normalisasi klip 1080x1920, mix audio, burn subtitle ASS & overlay teks...'
              : 'Merender preview cepat 540x960 dengan FFmpeg...',
        );
        if (done?.status == 'done') {
          _playAfterReload = true;
          _reloadNonce++;
          _loadedAssetId = null;
          ref.invalidate(projectAssetsProvider(widget.projectId));
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _rendering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final projectAsync = ref.watch(projectDetailProvider(widget.projectId));
    final scenesAsync = ref.watch(projectScenesProvider(widget.projectId));
    final assetsAsync = ref.watch(projectAssetsProvider(widget.projectId));
    final conn = ref.watch(backendConnectionProvider).asData?.value;

    final scenes = scenesAsync.asData?.value ?? [];
    final assets = assetsAsync.asData?.value ?? [];
    _syncVideoSource(assets, conn);

    final hasVoiceover = assets.any((a) => a.kind == 'voiceover');
    final hasMusic = assets.any((a) => a.kind == 'music');
    final hasRender = assets.any((a) => a.kind == 'render');

    // Auto-build preview on first open if scenes are ready and no preview exists yet
    if (!_autoSyncedOnOpen &&
        !hasRender &&
        scenes.isNotEmpty &&
        scenes.every((s) => s.activeKeyframeId != null || s.activeClipId != null)) {
      _autoSyncedOnOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _autoSyncPreview(label: 'Menyiapkan Preview 9:16 otomatis...');
      });
    }

    final totalSec = scenes.isEmpty
        ? 30.0
        : scenes.fold<double>(0, (s, e) => s + e.durationSec).clamp(5.0, 120.0);
    final isDesktop = context.isDesktop;
    final pad = context.pagePadding;

    final previewCanvas = _buildPreviewCanvas(totalSec, hasRender);
    final inspector = _buildInspector(projectAsync.asData?.value, hasVoiceover, hasMusic);
    final timeline = _buildTimeline(scenes, totalSec, hasVoiceover, hasMusic);
    final actionDock = _buildBottomTools(context, inspector);

    if (isDesktop) {
      return Padding(
        padding: EdgeInsets.all(pad),
        child: Column(
          children: [
            Expanded(
              flex: 6,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 240, child: previewCanvas),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        border: Border.all(color: AppColors.strokeSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.isRenderMode ? 'Ringkasan Render' : 'Naskah & Audio Scene',
                            style: AppTypography.sectionTitle,
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: scenes.isEmpty
                                ? const Center(
                                    child: Text('Belum ada scene',
                                        style: TextStyle(color: AppColors.textMuted)),
                                  )
                                : ListView.separated(
                                    itemCount: scenes.length,
                                    separatorBuilder: (_, _) => const Divider(height: 16),
                                    itemBuilder: (_, i) => Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        GlassPill(label: 'S${scenes[i].idx}'),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            scenes[i].narration ?? scenes[i].visualDescription,
                                            style: AppTypography.bodySmall
                                                .copyWith(color: AppColors.pureWhite),
                                          ),
                                        ),
                                        Text(
                                          '${scenes[i].durationSec.toStringAsFixed(0)}s',
                                          style: AppTypography.timecode
                                              .copyWith(color: AppColors.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  SizedBox(width: 320, child: inspector),
                ],
              ),
            ),
            const SizedBox(height: 16),
            timeline,
            const SizedBox(height: 12),
            actionDock,
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: SizedBox(width: 220, height: 430, child: previewCanvas)),
          const SizedBox(height: 16),
          timeline,
          const SizedBox(height: 14),
          actionDock,
        ],
      ),
    );
  }

  void _openFullViewDialog(double totalSec) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.90),
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: AppColors.obsidian,
        child: SafeArea(
          child: StreamBuilder<Duration>(
            stream: _player.stream.position,
            initialData: _player.state.position,
            builder: (ctx, posSnap) {
              final curSec = (posSnap.data?.inMilliseconds ?? 0) / 1000.0;
              return StreamBuilder<bool>(
                stream: _player.stream.playing,
                initialData: _player.state.playing,
                builder: (ctx, playSnap) {
                  final isPlaying = playSnap.data ?? false;
                  return Stack(
                    children: [
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 56, 24, 96),
                          child: AspectRatio(
                            aspectRatio: 9 / 16,
                            child: GestureDetector(
                              onTap: () => _player.playOrPause(),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                child: Video(
                                  controller: _videoCtrl,
                                  fit: BoxFit.contain,
                                  controls: NoVideoControls,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 16,
                        left: 20,
                        right: 20,
                        child: Row(
                          children: [
                            const GlassPill(
                              icon: Icons.fullscreen_rounded,
                              label: 'Full View 9:16',
                            ),
                            const Spacer(),
                            GlassCircleButton(
                              icon: Icons.close_rounded,
                              tooltip: 'Tutup Full View',
                              onPressed: () => Navigator.of(ctx).pop(),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 24,
                        right: 24,
                        bottom: 18,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                border: Border.all(color: AppColors.glassBorder),
                              ),
                              child: Row(
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                      size: 26,
                                    ),
                                    onPressed: () => _player.playOrPause(),
                                  ),
                                  Text(formatDuration(curSec), style: AppTypography.timecode),
                                  Expanded(
                                    child: Slider(
                                      value: curSec.clamp(0.0, totalSec),
                                      max: totalSec,
                                      activeColor: AppColors.electricBlue,
                                      onChanged: (v) => _player.seek(
                                        Duration(milliseconds: (v * 1000).round()),
                                      ),
                                    ),
                                  ),
                                  Text(formatDuration(totalSec), style: AppTypography.caption),
                                  const SizedBox(width: 8),
                                  GlassPill(
                                    label: '${_speed.toStringAsFixed(1)}x',
                                    onTap: () {
                                      final next = _speed >= 2.0 ? 1.0 : _speed + 0.5;
                                      setState(() => _speed = next);
                                      _player.setRate(next);
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewCanvas(double totalSec, bool hasRender) {
    return Column(
      children: [
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 9 / 16,
              child: GestureDetector(
                onTap: hasRender && !_autoSyncing ? () => _player.playOrPause() : null,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                    color: AppColors.obsidian,
                    border: Border.all(color: AppColors.strokeSubtle),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (hasRender && _loadedAssetId != null)
                        Video(
                          controller: _videoCtrl,
                          fit: BoxFit.contain,
                          controls: NoVideoControls,
                        )
                      else
                        Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFFCC7B49), Color(0xFF4B2818), AppColors.obsidian],
                            ),
                          ),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.movie_filter_rounded,
                                      size: 42, color: AppColors.pureWhite),
                                  const SizedBox(height: 8),
                                  Text('Preview 9:16', style: AppTypography.cardTitle),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Preview otomatis menyatu langsung di bingkai ini',
                                    style: AppTypography.caption,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (_autoSyncing)
                        Container(
                          color: AppColors.obsidian.withValues(alpha: 0.72),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(
                                    width: 26,
                                    height: 26,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: AppColors.electricBlue,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    _autoSyncLabel ?? 'Menyinkronkan...',
                                    style: AppTypography.caption.copyWith(color: AppColors.pureWhite),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${(_autoSyncProgress * 100).round()}%',
                                    style: AppTypography.timecode
                                        .copyWith(color: AppColors.electricBlue),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (hasRender && !_autoSyncing)
                        Positioned(
                          top: 10,
                          left: 10,
                          child: GlassCircleButton(
                            size: 34,
                            icon: Icons.fullscreen_rounded,
                            tooltip: 'Full View 9:16',
                            onPressed: () => _openFullViewDialog(totalSec),
                          ),
                        ),
                      if (hasRender)
                        const Positioned(
                          top: 10,
                          right: 10,
                          child: GlassPill(
                            icon: Icons.check_circle_rounded,
                            label: '9:16',
                            textColor: AppColors.signalGreen,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            GlassPill(
              icon: Icons.speed_rounded,
              label: '${_speed.toStringAsFixed(1)}x',
              onTap: () {
                final next = _speed >= 2.0 ? 1.0 : _speed + 0.5;
                setState(() => _speed = next);
                _player.setRate(next);
              },
            ),
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.undo_rounded, size: 20),
                  tooltip: 'Ulang dari 00:00',
                  onPressed: () {
                    setState(() => _playheadSec = 0);
                    _player.seek(Duration.zero);
                  },
                ),
                IconButton(
                  icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 24),
                  tooltip: _playing ? 'Jeda' : 'Putar',
                  onPressed: hasRender ? () => _player.playOrPause() : null,
                ),
                IconButton(
                  icon: const Icon(Icons.fullscreen_rounded, size: 22),
                  tooltip: 'Full View 9:16',
                  onPressed: hasRender ? () => _openFullViewDialog(totalSec) : null,
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTimeline(
    List<SceneEntity> scenes,
    double totalSec,
    bool hasVoiceover,
    bool hasMusic,
  ) {
    final progress = (_playheadSec / totalSec).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.strokeSubtle),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 30,
            child: LayoutBuilder(
              builder: (ctx, c) {
                final pillX = (c.maxWidth * progress).clamp(28.0, c.maxWidth - 28.0);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) {
                    final target = (d.localPosition.dx / c.maxWidth).clamp(0.0, 1.0) * totalSec;
                    setState(() => _playheadSec = target);
                    _player.seek(Duration(milliseconds: (target * 1000).round()));
                  },
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('0s', style: AppTypography.caption),
                          Text('····', style: AppTypography.caption),
                          Text('${(totalSec / 3).round()}s', style: AppTypography.caption),
                          Text('····', style: AppTypography.caption),
                          Text('${(totalSec * 2 / 3).round()}s', style: AppTypography.caption),
                          Text('····', style: AppTypography.caption),
                          Text('${totalSec.round()}s', style: AppTypography.caption),
                        ],
                      ),
                      Positioned(
                        left: pillX - 28,
                        child: Container(
                          width: 56,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.pureWhite,
                            borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                          ),
                          child: Text(
                            formatDuration(_playheadSec),
                            style: AppTypography.timecode.copyWith(color: AppColors.obsidian),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          _trackRow(
            icon: Icons.photo_library_outlined,
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.obsidian,
                borderRadius: BorderRadius.circular(AppDimens.radiusTrack),
                border: Border.all(color: AppColors.pureWhite.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: List.generate(
                  math.max(scenes.length, 4),
                  (i) => Expanded(
                    child: Container(
                      margin: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: AppColors.surfacePressed,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'S${i + 1}',
                        style: AppTypography.caption.copyWith(color: AppColors.pureWhite),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Per-scene Narration track with red overflow warning if narration > scene duration (DESIGN 7.8)
          _trackRow(
            icon: Icons.mic_none_rounded,
            child: scenes.isEmpty
                ? _WaveformTrackBar(
                    label: hasVoiceover ? 'Narration (Siap)' : 'Narration (Belum ada)',
                    icon: Icons.record_voice_over_rounded,
                    color: hasVoiceover
                        ? AppColors.electricBlue
                        : AppColors.electricBlue.withValues(alpha: 0.35),
                  )
                : SizedBox(
                    height: 36,
                    child: Row(
                      children: scenes.map((s) {
                        final words = (s.narration ?? '').trim().isEmpty
                            ? 0
                            : s.narration!.trim().split(RegExp(r'\s+')).length;
                        final estSpeechSec = words / 2.5;
                        final overflows = estSpeechSec > s.durationSec;
                        final barColor = overflows
                            ? AppColors.dangerRed
                            : hasVoiceover
                                ? AppColors.electricBlue
                                : AppColors.electricBlue.withValues(alpha: 0.45);
                        return Expanded(
                          flex: s.durationSec.round().clamp(2, 12),
                          child: Tooltip(
                            message:
                                'S${s.idx}: $words kata (~${estSpeechSec.toStringAsFixed(1)}s / ${s.durationSec.toStringAsFixed(0)}s)${overflows ? " — TERLALU PANJANG!" : ""}',
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              decoration: BoxDecoration(
                                color: barColor,
                                borderRadius: BorderRadius.circular(AppDimens.radiusTrack),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                overflows
                                    ? '⚠ S${s.idx} ${estSpeechSec.toStringAsFixed(1)}s'
                                    : 'S${s.idx} · ${words}k',
                                style: AppTypography.caption.copyWith(
                                  color: AppColors.pureWhite,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 10.5,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          _trackRow(
            icon: Icons.music_note_rounded,
            child: _WaveformTrackBar(
              label: hasMusic
                  ? 'Harmony (Siap · ${(_musicVolume * 100).round()}%)'
                  : 'Harmony (Belum diimpor)',
              icon: Icons.music_note_rounded,
              color: hasMusic
                  ? AppColors.solarOrange
                  : AppColors.solarOrange.withValues(alpha: 0.28),
              hasAudio: hasMusic,
            ),
          ),
        ],
      ),
    );
  }

  Widget _trackRow({required IconData icon, required Widget child}) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.obsidian,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.strokeSubtle),
          ),
          child: Icon(icon, size: 16, color: AppColors.textSecondary),
        ),
        const SizedBox(width: 10),
        Expanded(child: child),
      ],
    );
  }

  Widget _buildInspector(ProjectEntity? project, bool hasVoiceover, bool hasMusic) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.strokeSubtle),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Inspector', style: AppTypography.sectionTitle),
            const SizedBox(height: 12),
            if (!widget.isRenderMode) ...[
              Text('Gaya Subtitle & Overlay', style: AppTypography.label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ('orange_bold', 'Oranye Bold', AppColors.solarOrange),
                  ('minimal_white', 'Minimal Putih', AppColors.pureWhite),
                  ('electric_blue', 'Karaoke Biru', AppColors.electricBlue),
                ].map((st) {
                  final active = _subtitleStyle == st.$1;
                  return InkWell(
                    onTap: () => setState(() => _subtitleStyle = st.$1),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: active ? AppColors.surfacePressed : AppColors.obsidian,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: active ? st.$3 : AppColors.strokeSubtle,
                          width: active ? 1.8 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(color: st.$3, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          Text(st.$2, style: AppTypography.caption.copyWith(color: AppColors.pureWhite)),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              Text(
                'Jeda Maks Antar Kalimat (${_sceneGapSec.toStringAsFixed(2)}s)',
                style: AppTypography.caption,
              ),
              Slider(
                value: _sceneGapSec,
                min: 0.15,
                max: 0.50,
                divisions: 7,
                activeColor: AppColors.electricBlue,
                onChanged: (v) => setState(() => _sceneGapSec = v),
              ),
              const Divider(height: 16),
            ] else ...[
              Text('Gaya Editing & Pacing', style: AppTypography.label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ('cepat', 'Cepat (2.5–3s)'),
                  ('showcase', 'Showcase (3–4s)'),
                  ('santai', 'Santai (4–5s)'),
                ].map((p) {
                  final active = _editingPreset == p.$1;
                  return ChoiceChip(
                    label: Text(p.$2),
                    selected: active,
                    selectedColor: AppColors.pureWhite,
                    labelStyle: AppTypography.caption.copyWith(
                      color: active ? AppColors.obsidian : AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) {
                      setState(() => _editingPreset = p.$1);
                      _autoSyncPreview(label: 'Menerapkan preset ${p.$2}...');
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 6),
              Text(
                'Otomatis: trim jeda >0.35s, multi-shot punch-in, J-cut 0.25s, karaoke ASS & sidechain ducking.',
                style: AppTypography.caption,
              ),
              const Divider(height: 20),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Pakai Suara Asli Video (Klip)', style: AppTypography.body),
              subtitle: Text(
                'Pertahankan suara bawaan klip video (Veo / rekaman HP) tanpa TTS',
                style: AppTypography.caption,
              ),
              value: _keepClipAudio,
              activeThumbColor: AppColors.solarOrange,
              onChanged: (v) {
                setState(() => _keepClipAudio = v);
                _autoSyncPreview(
                  label: v
                      ? 'Merender dengan suara asli video klip...'
                      : 'Kembali ke suara voiceover TTS...',
                  autoPlay: true,
                );
              },
            ),
            const Divider(height: 16),
            Text('Suara Voiceover AI (Indonesia)', style: AppTypography.label),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _ttsVoice,
              decoration: const InputDecoration(isDense: true),
              items: const [
                DropdownMenuItem(value: 'id-ID-GadisNeural', child: Text('Gadis (Wanita Indonesia)')),
                DropdownMenuItem(value: 'id-ID-ArdiNeural', child: Text('Ardi (Pria Indonesia)')),
              ],
              onChanged: (v) => setState(() => _ttsVoice = v ?? 'id-ID-GadisNeural'),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SecondaryButton(
                  label: 'Generate TTS AI',
                  icon: Icons.record_voice_over_rounded,
                  accentColor: AppColors.electricBlue,
                  onPressed: _generateVoiceover,
                ),
                SecondaryButton(
                  label: 'Impor Rekaman',
                  icon: Icons.mic_rounded,
                  onPressed: _uploadVoiceover,
                ),
                SecondaryButton(
                  label: 'Impor Musik',
                  icon: Icons.library_music_rounded,
                  accentColor: AppColors.solarOrange,
                  onPressed: _uploadMusic,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Volume Musik (${(_musicVolume * 100).round()}%)', style: AppTypography.caption),
            Slider(
              value: _musicVolume,
              activeColor: AppColors.solarOrange,
              onChanged: (v) => setState(() => _musicVolume = v),
              onChangeEnd: hasMusic
                  ? (_) => _autoSyncPreview(label: 'Menyesuaikan volume musik...')
                  : null,
            ),
            const Divider(height: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Label "Konten dibuat dengan AI"', style: AppTypography.body),
              subtitle: Text('Direkomendasikan untuk kebijakan platform', style: AppTypography.caption),
              value: project?.aiLabel ?? true,
              activeThumbColor: AppColors.electricBlue,
              onChanged: project == null
                  ? null
                  : (v) async {
                      final repo = await ref.read(projectRepositoryProvider.future);
                      await repo.updateProject(project.id, aiLabel: v);
                      ref.invalidate(projectDetailProvider(widget.projectId));
                    },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomTools(BuildContext context, Widget inspector) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconToolButton(icon: Icons.add_rounded, tooltip: 'Impor musik', onPressed: _uploadMusic),
            const SizedBox(width: 8),
            IconToolButton(
              icon: Icons.record_voice_over_rounded,
              tooltip: 'Generate TTS AI',
              onPressed: _generateVoiceover,
            ),
            const SizedBox(width: 8),
            IconToolButton(
              icon: Icons.mic_rounded,
              tooltip: 'Impor rekaman suara sendiri',
              onPressed: _uploadVoiceover,
            ),
            const SizedBox(width: 8),
            if (!context.isDesktop)
              IconToolButton(
                icon: Icons.tune_rounded,
                tooltip: 'Inspector',
                active: true,
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    backgroundColor: AppColors.surfaceElevated,
                    builder: (_) => Padding(
                      padding: const EdgeInsets.all(16),
                      child: inspector,
                    ),
                  );
                },
              ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: widget.isRenderMode
              ? [
                  SecondaryButton(
                    label: 'Render Ulang',
                    icon: Icons.refresh_rounded,
                    accentColor: AppColors.solarOrange,
                    onPressed: _autoSyncing || _rendering
                        ? null
                        : () => _autoSyncPreview(
                              label: 'Merender ulang preview 9:16...',
                              autoPlay: true,
                            ),
                  ),
                  const SizedBox(width: 10),
                  PrimaryButton(
                    label: 'Render 1080p',
                    icon: Icons.movie_creation_rounded,
                    loading: _rendering,
                    onPressed: () => _triggerRender('final'),
                  ),
                ]
              : [
                  SecondaryButton(
                    label: 'Render Ulang',
                    icon: Icons.refresh_rounded,
                    accentColor: AppColors.solarOrange,
                    onPressed: _autoSyncing || _rendering
                        ? null
                        : () => _autoSyncPreview(
                              label: 'Merender ulang preview 9:16...',
                              autoPlay: true,
                            ),
                  ),
                  const SizedBox(width: 10),
                  PrimaryButton(
                    label: 'Lanjut ke Render',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: () => context.go('/projects/${widget.projectId}/render'),
                  ),
                ],
        ),
      ],
    );
  }
}

class _WaveformTrackBar extends StatelessWidget {
  const _WaveformTrackBar({
    required this.label,
    required this.icon,
    required this.color,
    this.hasAudio = true,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool hasAudio;

  static const _bars = [5, 11, 18, 9, 15, 20, 7, 14, 19, 10, 6, 16, 13, 20, 8, 12, 17, 6, 15, 11];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppDimens.radiusTrack),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.pureWhite),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTypography.label.copyWith(fontSize: 12, color: AppColors.pureWhite),
          ),
          const SizedBox(width: 12),
          if (hasAudio)
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: _bars
                    .map(
                      (h) => Container(
                        width: 2.5,
                        height: h.toDouble(),
                        decoration: BoxDecoration(
                          color: AppColors.pureWhite.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}
