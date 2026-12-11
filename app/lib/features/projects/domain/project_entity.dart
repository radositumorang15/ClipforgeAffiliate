class ProjectEntity {
  const ProjectEntity({
    required this.id,
    required this.title,
    required this.characterId,
    required this.productId,
    this.outfitId,
    required this.template,
    required this.targetDurationSec,
    required this.language,
    this.setting,
    required this.status,
    this.stylePreset,
    required this.aiLabel,
    required this.isFavorite,
    this.thumbnailPath,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String characterId;
  final String productId;
  final String? outfitId;
  final String template;
  final int targetDurationSec;
  final String language;
  final String? setting;
  final String status;
  final String? stylePreset;
  final bool aiLabel;
  final bool isFavorite;
  final String? thumbnailPath;
  final String createdAt;
  final String updatedAt;

  int get stageIndex => switch (status) {
        'draft' || 'scripting' => 0,
        'keyframes' => 1,
        'clips' => 2,
        'audio' => 3,
        'rendering' || 'done' => 4,
        _ => 0,
      };

  String get defaultStagePath => switch (status) {
        'draft' || 'scripting' => 'script',
        'keyframes' => 'keyframes',
        'clips' => 'clips',
        'audio' => 'audio',
        'rendering' || 'done' => 'render',
        _ => 'script',
      };
}

class SceneEntity {
  const SceneEntity({
    required this.id,
    required this.projectId,
    required this.idx,
    this.narration,
    this.onScreenText,
    required this.visualDescription,
    this.cameraMotion,
    this.outfitId,
    required this.durationSec,
    required this.keyframeStatus,
    required this.clipStatus,
    this.activeKeyframeId,
    this.activeClipId,
    this.useKenBurnsFallback = false,
  });

  final String id;
  final String projectId;
  final int idx;
  final String? narration;
  final String? onScreenText;
  final String visualDescription;
  final String? cameraMotion;
  final String? outfitId;
  final double durationSec;
  final String keyframeStatus;
  final String clipStatus;
  final String? activeKeyframeId;
  final String? activeClipId;
  final bool useKenBurnsFallback;

  SceneEntity copyWith({
    int? idx,
    String? narration,
    String? onScreenText,
    String? visualDescription,
    String? cameraMotion,
    String? outfitId,
    double? durationSec,
    String? keyframeStatus,
    String? clipStatus,
    String? activeKeyframeId,
    String? activeClipId,
    bool? useKenBurnsFallback,
  }) {
    return SceneEntity(
      id: id,
      projectId: projectId,
      idx: idx ?? this.idx,
      narration: narration ?? this.narration,
      onScreenText: onScreenText ?? this.onScreenText,
      visualDescription: visualDescription ?? this.visualDescription,
      cameraMotion: cameraMotion ?? this.cameraMotion,
      outfitId: outfitId ?? this.outfitId,
      durationSec: durationSec ?? this.durationSec,
      keyframeStatus: keyframeStatus ?? this.keyframeStatus,
      clipStatus: clipStatus ?? this.clipStatus,
      activeKeyframeId: activeKeyframeId ?? this.activeKeyframeId,
      activeClipId: activeClipId ?? this.activeClipId,
      useKenBurnsFallback: useKenBurnsFallback ?? this.useKenBurnsFallback,
    );
  }
}

class AssetEntity {
  const AssetEntity({
    required this.id,
    required this.projectId,
    this.sceneId,
    required this.kind,
    required this.version,
    required this.path,
    this.width,
    this.height,
    this.durationSec,
    required this.source,
    required this.createdAt,
  });

  final String id;
  final String projectId;
  final String? sceneId;
  final String kind;
  final int version;
  final String path;
  final int? width;
  final int? height;
  final double? durationSec;
  final String source;
  final String createdAt;
}

class PromptBundleEntity {
  const PromptBundleEntity({
    required this.id,
    required this.sceneId,
    required this.kind,
    required this.promptText,
    required this.referencePaths,
    required this.expectedFilename,
    required this.createdAt,
  });

  final String id;
  final String sceneId;
  final String kind;
  final String promptText;
  final List<String> referencePaths;
  final String expectedFilename;
  final String createdAt;
}

class ImportCandidateEntity {
  const ImportCandidateEntity({
    required this.id,
    required this.sourcePath,
    required this.sha256,
    this.detectedSceneIdx,
    this.assignedSceneId,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String sourcePath;
  final String sha256;
  final int? detectedSceneIdx;
  final String? assignedSceneId;
  final String status;
  final String createdAt;
}

class JobEntity {
  const JobEntity({
    required this.id,
    this.projectId,
    required this.kind,
    required this.status,
    required this.progress,
    this.payload,
    this.error,
    required this.attempts,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? projectId;
  final String kind;
  final String status;
  final double progress;
  final String? payload;
  final String? error;
  final int attempts;
  final String createdAt;
  final String updatedAt;
}

class HealthEntity {
  const HealthEntity({
    required this.status,
    required this.apiVersion,
    required this.backendVersion,
    required this.ffmpegAvailable,
    this.ffmpegVersion,
    required this.watcherActive,
    this.watchFolder,
  });

  final String status;
  final String apiVersion;
  final String backendVersion;
  final bool ffmpegAvailable;
  final String? ffmpegVersion;
  final bool watcherActive;
  final String? watchFolder;
}
