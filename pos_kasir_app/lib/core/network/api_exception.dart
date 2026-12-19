/// Representasi error API yang seragam, dipetakan dari response Laravel
/// (yang formatnya sudah konsisten sejak backend M1: { "message": ..., "errors"?: ... }).
class ApiException implements Exception {
  ApiException({
    required this.message,
    this.statusCode,
    this.validationErrors,
  });

  final String message;
  final int? statusCode;

  /// Error validasi per-field dari Laravel (422), contoh:
  /// { "email": ["Email wajib diisi."] }
  final Map<String, List<String>>? validationErrors;

  bool get isValidationError => validationErrors != null && validationErrors!.isNotEmpty;

  bool get isUnauthorized => statusCode == 401;

  bool get isNetworkError => statusCode == null;

  /// Pesan error field pertama - berguna untuk ditampilkan langsung di
  /// bawah TextField yang relevan tanpa parsing manual di setiap screen.
  String? firstErrorFor(String field) => validationErrors?[field]?.first;

  @override
  String toString() => message;
}
