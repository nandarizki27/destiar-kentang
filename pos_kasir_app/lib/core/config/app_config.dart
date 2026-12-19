/// Konfigurasi aplikasi yang bisa berubah antar environment (dev/staging/prod).
///
/// Base URL WAJIB di-set via --dart-define saat build/run, contoh:
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
///   (10.0.2.2 = alias localhost host machine dari emulator Android)
///
/// Untuk device fisik di jaringan yang sama, pakai IP lokal komputer, misal:
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000/api/v1
class AppConfig {
  AppConfig._();

  // static const String apiBaseUrl = String.fromEnvironment(
  //   'API_BASE_URL',
  //   defaultValue: 'http://10.0.2.2:8000/api/v1',
  // );

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.18.112:8000/api/v1',
  );

  static const String reverbHost = String.fromEnvironment(
    'REVERB_HOST',
    defaultValue: '10.0.2.2',
  );

  static const int reverbPort = int.fromEnvironment(
    'REVERB_PORT',
    defaultValue: 8080,
  );

  static const int connectTimeoutSeconds = 15;
  static const int receiveTimeoutSeconds = 15;
}
