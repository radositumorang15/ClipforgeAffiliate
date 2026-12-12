import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/platform/secure_storage_service.dart';
import '../../characters/data/character_repository_impl.dart';
import '../../characters/domain/character_entity.dart';
import '../../products/data/product_repository_impl.dart';
import '../../products/domain/product_entity.dart';
import '../data/project_repository_impl.dart';
import '../domain/project_entity.dart';

final projectRepositoryProvider = FutureProvider<ProjectRepositoryImpl>((ref) async {
  final api = await ref.watch(apiClientProvider.future);
  return ProjectRepositoryImpl(api);
});

final characterRepositoryProvider = FutureProvider<CharacterRepository>((ref) async {
  final api = await ref.watch(apiClientProvider.future);
  return CharacterRepositoryImpl(api);
});

final productRepositoryProvider = FutureProvider<ProductRepository>((ref) async {
  final api = await ref.watch(apiClientProvider.future);
  return ProductRepositoryImpl(api);
});

final healthProvider = FutureProvider<HealthEntity>((ref) async {
  final repo = await ref.watch(projectRepositoryProvider.future);
  return repo.health();
});

final settingsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final repo = await ref.watch(projectRepositoryProvider.future);
  final data = await repo.getSettings();
  if (data['gemini_api_key_set'] != true) {
    final cachedKey = await ref.read(secureStorageProvider).readGeminiApiKey();
    if (cachedKey != null && cachedKey.trim().isNotEmpty) {
      return repo.putSettings({'gemini_api_key': cachedKey.trim()});
    }
  }
  return data;
});

final projectsListProvider = FutureProvider<List<ProjectEntity>>((ref) async {
  final repo = await ref.watch(projectRepositoryProvider.future);
  return repo.listProjects();
});

final projectDetailProvider = FutureProvider.family<ProjectEntity, String>((ref, id) async {
  final repo = await ref.watch(projectRepositoryProvider.future);
  return repo.getProject(id);
});

final projectScenesProvider = FutureProvider.family<List<SceneEntity>, String>((ref, id) async {
  final repo = await ref.watch(projectRepositoryProvider.future);
  return repo.listScenes(id);
});

final projectAssetsProvider = FutureProvider.family<List<AssetEntity>, String>((ref, id) async {
  final repo = await ref.watch(projectRepositoryProvider.future);
  return repo.listProjectAssets(id);
});

final charactersListProvider = FutureProvider<List<CharacterEntity>>((ref) async {
  final repo = await ref.watch(characterRepositoryProvider.future);
  return repo.list();
});

final characterDetailProvider = FutureProvider.family<CharacterEntity, String>((ref, id) async {
  final repo = await ref.watch(characterRepositoryProvider.future);
  return repo.get(id);
});

final characterOutfitsProvider = FutureProvider.family<List<OutfitEntity>, String>((ref, id) async {
  final repo = await ref.watch(characterRepositoryProvider.future);
  return repo.listOutfits(id);
});

final productsListProvider = FutureProvider<List<ProductEntity>>((ref) async {
  final repo = await ref.watch(productRepositoryProvider.future);
  return repo.list();
});

final productDetailProvider = FutureProvider.family<ProductEntity, String>((ref, id) async {
  final repo = await ref.watch(productRepositoryProvider.future);
  return repo.get(id);
});

final importsListProvider = FutureProvider<List<ImportCandidateEntity>>((ref) async {
  final repo = await ref.watch(projectRepositoryProvider.future);
  return repo.listImports();
});

final jobsListProvider = FutureProvider<List<JobEntity>>((ref) async {
  final repo = await ref.watch(projectRepositoryProvider.future);
  return repo.listJobs();
});
