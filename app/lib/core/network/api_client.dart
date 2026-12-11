import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../error/app_exception.dart';
import '../platform/sidecar_controller.dart';

class ApiClient {
  ApiClient(this._dio, this.connection);

  final Dio _dio;
  final BackendConnection connection;

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.get<dynamic>(path, queryParameters: query);
      return res.data;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<dynamic> post(String path, {Object? data, Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.post<dynamic>(path, data: data, queryParameters: query);
      return res.data;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<dynamic> put(String path, {Object? data}) async {
    try {
      final res = await _dio.put<dynamic>(path, data: data);
      return res.data;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> delete(String path) async {
    try {
      await _dio.delete<dynamic>(path);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<dynamic> uploadFile(
    String path, {
    required String filePath,
    String? fileName,
    String? label,
    Map<String, dynamic>? query,
    ProgressCallback? onSendProgress,
  }) async {
    try {
      final form = FormData.fromMap({
        'file': await MultipartFile.fromFile(filePath, filename: fileName),
        if (label != null && label.isNotEmpty) 'label': label,
      });
      final res = await _dio.post<dynamic>(
        path,
        data: form,
        queryParameters: query,
        onSendProgress: onSendProgress,
      );
      return res.data;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  AppException _mapError(DioException e) {
    if (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout) {
      return const BackendDownException();
    }
    if (e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return const NetworkException('Koneksi ke backend timeout');
    }

    final status = e.response?.statusCode;
    final data = e.response?.data;
    if (data is Map<String, dynamic> && data['error'] is Map<String, dynamic>) {
      final err = data['error'] as Map<String, dynamic>;
      final code = (err['code'] ?? 'unknown').toString();
      final msg = (err['message'] ?? 'Terjadi kesalahan').toString();
      final fields = err['fields'] is Map
          ? (err['fields'] as Map).map((k, v) => MapEntry(k.toString(), v.toString()))
          : null;

      if (status == 404 || code == 'not_found') {
        return NotFoundException(msg);
      }
      if (status == 422 || code == 'validation_failed') {
        return ValidationException(msg, fields: fields);
      }
      return ApiException(code: code, message: msg, fields: fields);
    }

    return UnknownException(e.message ?? 'Kesalahan tidak diketahui');
  }
}

final apiClientProvider = FutureProvider<ApiClient>((ref) async {
  final conn = await ref.watch(backendConnectionProvider.future);
  final dio = Dio(
    BaseOptions(
      baseUrl: '${conn.baseUrl}/api/v1',
      connectTimeout: const Duration(seconds: 3),
      receiveTimeout: const Duration(seconds: 30),
      headers: {
        if (conn.token.isNotEmpty) 'Authorization': 'Bearer ${conn.token}',
        'Accept': 'application/json',
      },
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        options.headers['X-Request-Id'] = const Uuid().v4();
        handler.next(options);
      },
    ),
  );

  return ApiClient(dio, conn);
});
