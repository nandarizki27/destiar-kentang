import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../storage/secure_storage_service.dart';
import 'api_exception.dart';

/// Wrapper di atas Dio yang menangani 2 hal secara terpusat, supaya setiap
/// data source TIDAK perlu mengulang logic yang sama:
/// 1. Auto-attach header "Authorization: Bearer {token}" di setiap request.
/// 2. Mapping semua jenis error (network, timeout, response error dari
///    Laravel) menjadi satu bentuk [ApiException] yang seragam.
class DioClient {
  DioClient(this._secureStorage, {this.onUnauthorized}) {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.apiBaseUrl,
        connectTimeout: const Duration(seconds: AppConfig.connectTimeoutSeconds),
        receiveTimeout: const Duration(seconds: AppConfig.receiveTimeoutSeconds),
        headers: {'Accept': 'application/json'},
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _secureStorage.getToken();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) {
          if (error.response?.statusCode == 401) {
            // Token invalid/expired - beri tahu layer atas (biasanya
            // AuthProvider) supaya bisa paksa logout & redirect ke login,
            // tanpa DioClient perlu tahu apapun soal navigasi/state auth.
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  late final Dio _dio;
  final SecureStorageService _secureStorage;

  /// Callback dipanggil saat request manapun mengembalikan 401.
  final void Function()? onUnauthorized;

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? queryParameters}) async {
    try {
      final response = await _dio.get(path, queryParameters: queryParameters);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> post(String path, {Map<String, dynamic>? data}) async {
    try {
      final response = await _dio.post(path, data: data);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> put(String path, {Map<String, dynamic>? data}) async {
    try {
      final response = await _dio.put(path, data: data);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Map<String, dynamic>> delete(String path) async {
    try {
      final response = await _dio.delete(path);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// Dipakai untuk request multipart (upload gambar produk) - dipisah dari
  /// method lain karena butuh Content-Type & payload yang beda (FormData).
  Future<Map<String, dynamic>> postMultipart(String path, FormData formData) async {
    try {
      final response = await _dio.post(
        path,
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
      );
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  ApiException _mapError(DioException error) {
    // Tidak ada response sama sekali -> masalah jaringan (timeout, tidak ada
    // internet, server down) - bukan error dari Laravel.
    if (error.response == null) {
      return ApiException(
        message: switch (error.type) {
          DioExceptionType.connectionTimeout ||
          DioExceptionType.sendTimeout ||
          DioExceptionType.receiveTimeout =>
            'Koneksi timeout. Periksa jaringan internet Anda.',
          DioExceptionType.connectionError => 'Tidak dapat terhubung ke server.',
          _ => 'Terjadi kesalahan jaringan.',
        },
      );
    }

    final statusCode = error.response!.statusCode;
    final body = error.response!.data;

    final message = (body is Map && body['message'] is String)
        ? body['message'] as String
        : 'Terjadi kesalahan pada server.';

    Map<String, List<String>>? validationErrors;
    if (body is Map && body['errors'] is Map) {
      validationErrors = (body['errors'] as Map).map(
        (key, value) => MapEntry(key.toString(), List<String>.from(value as List)),
      );
    }

    return ApiException(
      message: message,
      statusCode: statusCode,
      validationErrors: validationErrors,
    );
  }
}
