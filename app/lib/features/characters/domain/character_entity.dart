class CharacterRefEntity {
  const CharacterRefEntity({
    required this.id,
    required this.characterId,
    required this.path,
    this.label,
    this.sortOrder = 0,
  });

  final String id;
  final String characterId;
  final String path;
  final String? label;
  final int sortOrder;
}

class CharacterEntity {
  const CharacterEntity({
    required this.id,
    required this.name,
    required this.identityPrompt,
    this.negativeNotes,
    this.refs = const [],
    required this.createdAt,
  });

  final String id;
  final String name;
  final String identityPrompt;
  final String? negativeNotes;
  final List<CharacterRefEntity> refs;
  final String createdAt;
}

class OutfitRefEntity {
  const OutfitRefEntity({
    required this.id,
    required this.outfitId,
    required this.path,
    this.sortOrder = 0,
  });

  final String id;
  final String outfitId;
  final String path;
  final int sortOrder;
}

class OutfitEntity {
  const OutfitEntity({
    required this.id,
    this.characterId,
    required this.name,
    required this.outfitType,
    this.description,
    this.refs = const [],
    required this.createdAt,
  });

  final String id;
  final String? characterId;
  final String name;
  final String outfitType;
  final String? description;
  final List<OutfitRefEntity> refs;
  final String createdAt;
}

abstract interface class CharacterRepository {
  Future<List<CharacterEntity>> list();
  Future<CharacterEntity> get(String id);
  Future<CharacterEntity> create({
    required String name,
    required String identityPrompt,
    String? negativeNotes,
  });
  Future<CharacterEntity> update(
    String id, {
    required String name,
    required String identityPrompt,
    String? negativeNotes,
  });
  Future<void> delete(String id);
  Future<CharacterRefEntity> uploadRef(String characterId, String filePath, {String? label});
  Future<List<OutfitEntity>> listOutfits(String characterId);
  Future<OutfitEntity> createOutfit(
    String characterId, {
    required String name,
    String? description,
  });
  Future<void> deleteOutfit(String outfitId);
  Future<OutfitRefEntity> uploadOutfitRef(String outfitId, String filePath);
}
