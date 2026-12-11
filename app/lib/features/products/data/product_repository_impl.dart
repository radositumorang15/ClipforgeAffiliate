import '../../../core/network/api_client.dart';
import '../domain/product_entity.dart';

class ProductRepositoryImpl implements ProductRepository {
  ProductRepositoryImpl(this._api);
  final ApiClient _api;

  ProductEntity _fromMap(Map<String, dynamic> m) {
    final photos = (m['photos'] as List<dynamic>? ?? [])
        .map((p) => _photoFromMap(p as Map<String, dynamic>))
        .toList();
    return ProductEntity(
      id: m['id'] as String,
      name: m['name'] as String,
      category: m['category'] as String?,
      isWearable: (m['is_wearable'] as bool?) ?? false,
      benefits: (m['benefits'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      price: m['price'] as String?,
      cta: m['cta'] as String?,
      platform: m['platform'] as String?,
      photos: photos,
      createdAt: (m['created_at'] ?? '').toString(),
    );
  }

  ProductPhotoEntity _photoFromMap(Map<String, dynamic> p) => ProductPhotoEntity(
        id: p['id'] as String,
        productId: p['product_id'] as String,
        path: p['path'] as String,
        sortOrder: (p['sort_order'] as num?)?.toInt() ?? 0,
      );

  @override
  Future<List<ProductEntity>> list() async {
    final data = await _api.get('/products') as List<dynamic>;
    return data.map((e) => _fromMap(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<ProductEntity> get(String id) async {
    final data = await _api.get('/products/$id') as Map<String, dynamic>;
    return _fromMap(data);
  }

  @override
  Future<ProductEntity> create({
    required String name,
    String? category,
    required bool isWearable,
    required List<String> benefits,
    String? price,
    String? cta,
    String? platform,
  }) async {
    final data = await _api.post('/products', data: {
      'name': name,
      'category': category,
      'is_wearable': isWearable,
      'benefits': benefits,
      'price': price,
      'cta': cta,
      'platform': platform,
    }) as Map<String, dynamic>;
    return _fromMap(data);
  }

  @override
  Future<ProductEntity> update(
    String id, {
    required String name,
    String? category,
    required bool isWearable,
    required List<String> benefits,
    String? price,
    String? cta,
    String? platform,
  }) async {
    final data = await _api.put('/products/$id', data: {
      'name': name,
      'category': category,
      'is_wearable': isWearable,
      'benefits': benefits,
      'price': price,
      'cta': cta,
      'platform': platform,
    }) as Map<String, dynamic>;
    return _fromMap(data);
  }

  @override
  Future<void> delete(String id) => _api.delete('/products/$id');

  @override
  Future<ProductPhotoEntity> uploadPhoto(String productId, String filePath) async {
    final data = await _api.uploadFile(
      '/products/$productId/photos',
      filePath: filePath,
    ) as Map<String, dynamic>;
    return _photoFromMap(data);
  }
}
