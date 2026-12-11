import '../../../core/network/api_client.dart';
import '../domain/character_entity.dart';

class CharacterRepositoryImpl implements CharacterRepository {
  CharacterRepositoryImpl(this._api);
  final ApiClient _api;

  CharacterEntity _fromMap(Map<String, dynamic> m) {
    final refs = (m['refs'] as List<dynamic>? ?? [])
        .map((r) => _refFromMap(r as Map<String, dynamic>))
        .toList();
    return CharacterEntity(
      id: m['id'] as String,
      name: m['name'] as String,
      identityPrompt: m['identity_prompt'] as String,
      negativeNotes: m['negative_notes'] as String?,
      refs: refs,
      createdAt: (m['created_at'] ?? '').toString(),
    );
  }

  CharacterRefEntity _refFromMap(Map<String, dynamic> r) => CharacterRefEntity(
        id: r['id'] as String,
        characterId: r['character_id'] as String,
        path: r['path'] as String,
        label: r['label'] as String?,
        sortOrder: (r['sort_order'] as num?)?.toInt() ?? 0,
      );

  OutfitEntity _outfitFromMap(Map<String, dynamic> m) {
    final refs = (m['refs'] as List<dynamic>? ?? [])
        .map((r) => _outfitRefFromMap(r as Map<String, dynamic>))
        .toList();
    return OutfitEntity(
      id: m['id'] as String,
      characterId: m['character_id'] as String?,
      name: m['name'] as String,
      outfitType: (m['outfit_type'] ?? 'wardrobe').toString(),
      description: m['description'] as String?,
      refs: refs,
      createdAt: (m['created_at'] ?? '').toString(),
    );
  }

  OutfitRefEntity _outfitRefFromMap(Map<String, dynamic> r) => OutfitRefEntity(
        id: r['id'] as String,
        outfitId: r['outfit_id'] as String,
        path: r['path'] as String,
        sortOrder: (r['sort_order'] as num?)?.toInt() ?? 0,
      );

  @override
  Future<List<CharacterEntity>> list() async {
    final data = await _api.get('/characters') as List<dynamic>;
    return data.map((e) => _fromMap(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<CharacterEntity> get(String id) async {
    final data = await _api.get('/characters/$id') as Map<String, dynamic>;
    return _fromMap(data);
  }

  @override
  Future<CharacterEntity> create({
    required String name,
    required String identityPrompt,
    String? negativeNotes,
  }) async {
    final data = await _api.post('/characters', data: {
      'name': name,
      'identity_prompt': identityPrompt,
      'negative_notes': negativeNotes,
    }) as Map<String, dynamic>;
    return _fromMap(data);
  }

  @override
  Future<CharacterEntity> update(
    String id, {
    required String name,
    required String identityPrompt,
    String? negativeNotes,
  }) async {
    final data = await _api.put('/characters/$id', data: {
      'name': name,
      'identity_prompt': identityPrompt,
      'negative_notes': negativeNotes,
    }) as Map<String, dynamic>;
    return _fromMap(data);
  }

  @override
  Future<void> delete(String id) => _api.delete('/characters/$id');

  @override
  Future<CharacterRefEntity> uploadRef(
    String characterId,
    String filePath, {
    String? label,
  }) async {
    final data = await _api.uploadFile(
      '/characters/$characterId/refs',
      filePath: filePath,
      label: label,
    ) as Map<String, dynamic>;
    return _refFromMap(data);
  }

  @override
  Future<List<OutfitEntity>> listOutfits(String characterId) async {
    final data = await _api.get('/characters/$characterId/outfits') as List<dynamic>;
    return data.map((e) => _outfitFromMap(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<OutfitEntity> createOutfit(
    String characterId, {
    required String name,
    String? description,
  }) async {
    final data = await _api.post('/characters/$characterId/outfits', data: {
      'name': name,
      'description': description,
      'outfit_type': 'wardrobe',
    }) as Map<String, dynamic>;
    return _outfitFromMap(data);
  }

  @override
  Future<void> deleteOutfit(String outfitId) => _api.delete('/outfits/$outfitId');

  @override
  Future<OutfitRefEntity> uploadOutfitRef(String outfitId, String filePath) async {
    final data = await _api.uploadFile(
      '/outfits/$outfitId/refs',
      filePath: filePath,
    ) as Map<String, dynamic>;
    return _outfitRefFromMap(data);
  }
}
