class ProductPhotoEntity {
  const ProductPhotoEntity({
    required this.id,
    required this.productId,
    required this.path,
    this.sortOrder = 0,
  });

  final String id;
  final String productId;
  final String path;
  final int sortOrder;
}

class ProductEntity {
  const ProductEntity({
    required this.id,
    required this.name,
    this.category,
    required this.isWearable,
    this.benefits = const [],
    this.price,
    this.cta,
    this.platform,
    this.photos = const [],
    required this.createdAt,
  });

  final String id;
  final String name;
  final String? category;
  final bool isWearable;
  final List<String> benefits;
  final String? price;
  final String? cta;
  final String? platform;
  final List<ProductPhotoEntity> photos;
  final String createdAt;
}

abstract interface class ProductRepository {
  Future<List<ProductEntity>> list();
  Future<ProductEntity> get(String id);
  Future<ProductEntity> create({
    required String name,
    String? category,
    required bool isWearable,
    required List<String> benefits,
    String? price,
    String? cta,
    String? platform,
  });
  Future<ProductEntity> update(
    String id, {
    required String name,
    String? category,
    required bool isWearable,
    required List<String> benefits,
    String? price,
    String? cta,
    String? platform,
  });
  Future<void> delete(String id);
  Future<ProductPhotoEntity> uploadPhoto(String productId, String filePath);
}
