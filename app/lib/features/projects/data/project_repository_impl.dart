import '../../../core/network/api_client.dart';
import '../domain/project_entity.dart';

class ProjectRepositoryImpl {
  ProjectRepositoryImpl(this._api);
  final ApiClient _api;

  ProjectEntity _projectFromMap(Map<String, dynamic> m) => ProjectEntity(
        id: m['id'] as String,
        title: m['title'] as String,
        characterId: m['character_id'] as String,
        productId: m['product_id'] as String,
        outfitId: m['outfit_id'] as String?,
        template: (m['template'] ?? 'problem_solution').toString(),
        targetDurationSec: (m['target_duration_sec'] as num?)?.toInt() ?? 30,
        language: (m['language'] ?? 'id').toString(),
        setting: m['setting'] as String?,
        status: (m['status'] ?? 'draft').toString(),
        stylePreset: m['style_preset'] as String?,
        aiLabel: (m['ai_label'] as bool?) ?? true,
        isFavorite: (m['is_favorite'] as bool?) ?? false,
        thumbnailPath: m['thumbnail_path'] as String?,
        createdAt: (m['created_at'] ?? '').toString(),
        updatedAt: (m['updated_at'] ?? '').toString(),
      );

  SceneEntity _sceneFromMap(Map<String, dynamic> m) => SceneEntity(
        id: m['id'] as String,
        projectId: m['project_id'] as String,
        idx: (m['idx'] as num).toInt(),
        narration: m['narration'] as String?,
        onScreenText: m['on_screen_text'] as String?,
        visualDescription: (m['visual_description'] ?? '').toString(),
        cameraMotion: m['camera_motion'] as String?,
        outfitId: m['outfit_id'] as String?,
        durationSec: (m['duration_sec'] as num).toDouble(),
        keyframeStatus: (m['keyframe_status'] ?? 'pending').toString(),
        clipStatus: (m['clip_status'] ?? 'pending').toString(),
        activeKeyframeId: m['active_keyframe_id'] as String?,
        activeClipId: m['active_clip_id'] as String?,
        useKenBurnsFallback: (m['use_ken_burns_fallback'] as bool?) ?? false,
      );

  Map<String, dynamic> _sceneToMap(SceneEntity s) => {
        'id': s.id,
        'project_id': s.projectId,
        'idx': s.idx,
        'narration': s.narration,
        'on_screen_text': s.onScreenText,
        'visual_description': s.visualDescription,
        'camera_motion': s.cameraMotion,
        'outfit_id': s.outfitId,
        'duration_sec': s.durationSec,
        'keyframe_status': s.keyframeStatus,
        'clip_status': s.clipStatus,
        'active_keyframe_id': s.activeKeyframeId,
        'active_clip_id': s.activeClipId,
        'use_ken_burns_fallback': s.useKenBurnsFallback,
      };

  AssetEntity _assetFromMap(Map<String, dynamic> m) => AssetEntity(
        id: m['id'] as String,
        projectId: m['project_id'] as String,
        sceneId: m['scene_id'] as String?,
        kind: (m['kind'] ?? '').toString(),
        version: (m['version'] as num?)?.toInt() ?? 1,
        path: m['path'] as String,
        width: (m['width'] as num?)?.toInt(),
        height: (m['height'] as num?)?.toInt(),
        durationSec: (m['duration_sec'] as num?)?.toDouble(),
        source: (m['source'] ?? 'upload').toString(),
        createdAt: (m['created_at'] ?? '').toString(),
      );

  PromptBundleEntity _bundleFromMap(Map<String, dynamic> m) => PromptBundleEntity(
        id: m['id'] as String,
        sceneId: m['scene_id'] as String,
        kind: (m['kind'] ?? 'keyframe').toString(),
        promptText: (m['prompt_text'] ?? '').toString(),
        referencePaths: (m['reference_paths'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        expectedFilename: (m['expected_filename'] ?? '').toString(),
        createdAt: (m['created_at'] ?? '').toString(),
      );

  ImportCandidateEntity _importFromMap(Map<String, dynamic> m) => ImportCandidateEntity(
        id: m['id'] as String,
        sourcePath: (m['source_path'] ?? '').toString(),
        sha256: (m['sha256'] ?? '').toString(),
        detectedSceneIdx: (m['detected_scene_idx'] as num?)?.toInt(),
        assignedSceneId: m['assigned_scene_id'] as String?,
        status: (m['status'] ?? 'new').toString(),
        createdAt: (m['created_at'] ?? '').toString(),
      );

  JobEntity _jobFromMap(Map<String, dynamic> m) => JobEntity(
        id: m['id'] as String,
        projectId: m['project_id'] as String?,
        kind: (m['kind'] ?? '').toString(),
        status: (m['status'] ?? 'queued').toString(),
        progress: (m['progress'] as num?)?.toDouble() ?? 0.0,
        payload: m['payload'] as String?,
        error: m['error'] as String?,
        attempts: (m['attempts'] as num?)?.toInt() ?? 0,
        createdAt: (m['created_at'] ?? '').toString(),
        updatedAt: (m['updated_at'] ?? '').toString(),
      );

  Future<HealthEntity> health() async {
    final m = await _api.get('/health') as Map<String, dynamic>;
    return HealthEntity(
      status: (m['status'] ?? 'ok').toString(),
      apiVersion: (m['api_version'] ?? '1').toString(),
      backendVersion: (m['backend_version'] ?? '0.1.0').toString(),
      ffmpegAvailable: (m['ffmpeg_available'] as bool?) ?? false,
      ffmpegVersion: m['ffmpeg_version'] as String?,
      watcherActive: (m['watcher_active'] as bool?) ?? false,
      watchFolder: m['watch_folder'] as String?,
    );
  }

  Future<List<ProjectEntity>> listProjects() async {
    final data = await _api.get('/projects') as List<dynamic>;
    return data.map((e) => _projectFromMap(e as Map<String, dynamic>)).toList();
  }

  Future<ProjectEntity> getProject(String id) async {
    final data = await _api.get('/projects/$id') as Map<String, dynamic>;
    return _projectFromMap(data);
  }

  Future<ProjectEntity> createProject({
    required String title,
    required String characterId,
    required String productId,
    String? outfitId,
    required String template,
    required int targetDurationSec,
    String language = 'id',
    String? setting,
    bool aiLabel = true,
  }) async {
    final data = await _api.post('/projects', data: {
      'title': title,
      'character_id': characterId,
      'product_id': productId,
      'outfit_id': outfitId,
      'template': template,
      'target_duration_sec': targetDurationSec,
      'language': language,
      'setting': setting,
      'ai_label': aiLabel,
    }) as Map<String, dynamic>;
    return _projectFromMap(data);
  }

  Future<ProjectEntity> updateProject(
    String id, {
    String? title,
    String? status,
    bool? aiLabel,
    bool? isFavorite,
    String? setting,
  }) async {
    final data = await _api.put('/projects/$id', data: {
      'title': ?title,
      'status': ?status,
      'ai_label': ?aiLabel,
      'is_favorite': ?isFavorite,
      'setting': ?setting,
    }) as Map<String, dynamic>;
    return _projectFromMap(data);
  }

  Future<void> deleteProject(String id) => _api.delete('/projects/$id');

  Future<ProjectEntity> duplicateProject(String id) async {
    final data = await _api.post('/projects/$id/duplicate') as Map<String, dynamic>;
    return _projectFromMap(data);
  }

  Future<Map<String, dynamic>> exportProjectZip(String id) async {
    final data = await _api.get('/projects/$id/export-zip') as Map<String, dynamic>;
    return data;
  }

  Future<Map<String, dynamic>> generateScript(String projectId, {String mode = 'manual'}) async {
    final data = await _api.post('/projects/$projectId/script', data: {'mode': mode});
    return data as Map<String, dynamic>;
  }

  Future<List<SceneEntity>> importScript(String projectId, String rawJson) async {
    final data = await _api.post('/projects/$projectId/script/import', data: {'raw_json': rawJson})
        as List<dynamic>;
    return data.map((e) => _sceneFromMap(e as Map<String, dynamic>)).toList();
  }

  Future<List<SceneEntity>> listScenes(String projectId) async {
    final data = await _api.get('/projects/$projectId/scenes') as List<dynamic>;
    return data.map((e) => _sceneFromMap(e as Map<String, dynamic>)).toList();
  }

  Future<List<SceneEntity>> saveScenes(String projectId, List<SceneEntity> scenes) async {
    final data = await _api.put('/projects/$projectId/scenes', data: {
      'scenes': scenes.map(_sceneToMap).toList(),
    }) as List<dynamic>;
    return data.map((e) => _sceneFromMap(e as Map<String, dynamic>)).toList();
  }

  Future<List<AssetEntity>> listProjectAssets(String projectId) async {
    final data = await _api.get('/projects/$projectId/assets') as List<dynamic>;
    return data.map((e) => _assetFromMap(e as Map<String, dynamic>)).toList();
  }

  Future<PromptBundleEntity> createScenePrompt(String sceneId, String kind) async {
    final data = await _api.post('/scenes/$sceneId/prompts', data: {'kind': kind})
        as Map<String, dynamic>;
    return _bundleFromMap(data);
  }

  Future<SceneEntity> awaitScene(String sceneId, String kind, {bool cancel = false}) async {
    final data = await _api.post('/scenes/$sceneId/await', data: {
      'kind': kind,
      'cancel': cancel,
    }) as Map<String, dynamic>;
    return _sceneFromMap(data);
  }

  Future<AssetEntity> uploadSceneAsset(String sceneId, String kind, String filePath) async {
    final data = await _api.uploadFile(
      '/scenes/$sceneId/assets',
      filePath: filePath,
      query: {'kind': kind},
    ) as Map<String, dynamic>;
    return _assetFromMap(data);
  }

  Future<SceneEntity> approveScene(String sceneId, String kind) async {
    final data = await _api.post('/scenes/$sceneId/approve', data: {'kind': kind})
        as Map<String, dynamic>;
    return _sceneFromMap(data);
  }

  Future<SceneEntity> regenerateScene(String sceneId, String kind) async {
    final data = await _api.post('/scenes/$sceneId/regenerate', data: {'kind': kind})
        as Map<String, dynamic>;
    return _sceneFromMap(data);
  }

  Future<SceneEntity> setSceneOutfit(String sceneId, String? outfitId) async {
    final data = await _api.put('/scenes/$sceneId/outfit', data: {'outfit_id': outfitId})
        as Map<String, dynamic>;
    return _sceneFromMap(data);
  }

  Future<SceneEntity> setSceneFallback(String sceneId, bool useKenBurns) async {
    final data = await _api.put('/scenes/$sceneId/fallback', data: {
      'use_ken_burns_fallback': useKenBurns,
    }) as Map<String, dynamic>;
    return _sceneFromMap(data);
  }

  Future<List<AssetEntity>> listSceneAssets(String sceneId, {String? kind}) async {
    final data = await _api.get(
      '/scenes/$sceneId/assets',
      query: kind != null ? {'kind': kind} : null,
    ) as List<dynamic>;
    return data.map((e) => _assetFromMap(e as Map<String, dynamic>)).toList();
  }

  Future<JobEntity> triggerVoiceover(String projectId) async {
    final data = await _api.post('/projects/$projectId/voiceover') as Map<String, dynamic>;
    return _jobFromMap(data);
  }

  Future<AssetEntity> uploadVoiceover(String projectId, String filePath) async {
    final data = await _api.uploadFile('/projects/$projectId/voiceover/upload', filePath: filePath)
        as Map<String, dynamic>;
    return _assetFromMap(data);
  }

  Future<AssetEntity> uploadMusic(String projectId, String filePath) async {
    final data = await _api.uploadFile('/projects/$projectId/music', filePath: filePath)
        as Map<String, dynamic>;
    return _assetFromMap(data);
  }

  Future<JobEntity> triggerRender(
    String projectId, {
    String mode = 'preview',
    double? musicVolume,
    String? editingPreset,
    bool? keepClipAudio,
  }) async {
    final data = await _api.post('/projects/$projectId/render', data: {
      'mode': mode,
      'music_volume': ?musicVolume,
      'editing_preset': ?editingPreset,
      'keep_clip_audio': ?keepClipAudio,
    }) as Map<String, dynamic>;
    return _jobFromMap(data);
  }

  Future<List<ImportCandidateEntity>> listImports({String? status}) async {
    final data = await _api.get(
      '/imports',
      query: status != null ? {'status': status} : null,
    ) as List<dynamic>;
    return data.map((e) => _importFromMap(e as Map<String, dynamic>)).toList();
  }

  Future<void> assignImport(String importId, String sceneId, String kind) async {
    await _api.post('/imports/$importId/assign', data: {
      'scene_id': sceneId,
      'kind': kind,
    });
  }

  Future<void> rejectImport(String importId) async {
    await _api.post('/imports/$importId/reject');
  }

  Future<List<JobEntity>> listJobs() async {
    final data = await _api.get('/jobs') as List<dynamic>;
    return data.map((e) => _jobFromMap(e as Map<String, dynamic>)).toList();
  }

  Future<JobEntity> getJob(String jobId) async {
    final data = await _api.get('/jobs/$jobId') as Map<String, dynamic>;
    return _jobFromMap(data);
  }

  Future<JobEntity> cancelJob(String jobId) async {
    final data = await _api.post('/jobs/$jobId/cancel') as Map<String, dynamic>;
    return _jobFromMap(data);
  }

  Future<Map<String, dynamic>> getSettings() async {
    final data = await _api.get('/settings') as Map<String, dynamic>;
    return data;
  }

  Future<Map<String, dynamic>> putSettings(Map<String, String> values) async {
    final data = await _api.put('/settings', data: values) as Map<String, dynamic>;
    return data;
  }

  Future<Map<String, dynamic>> testGeminiConnection() async {
    final data = await _api.post('/settings/test-gemini') as Map<String, dynamic>;
    return data;
  }

  Future<Map<String, dynamic>> exportFullBackup({String? destinationPath}) async {
    final data = await _api.post(
      '/backup/export',
      data: destinationPath != null ? {'destination_path': destinationPath} : <String, dynamic>{},
    ) as Map<String, dynamic>;
    return data;
  }

  Future<Map<String, dynamic>> importFullBackup(String zipPath) async {
    final data = await _api.post(
      '/backup/import',
      data: {'zip_path': zipPath},
    ) as Map<String, dynamic>;
    return data;
  }
}
