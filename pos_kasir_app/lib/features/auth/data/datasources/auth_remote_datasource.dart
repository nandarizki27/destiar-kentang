import '../../../../core/network/dio_client.dart';
import '../models/user_model.dart';

class AuthRemoteDataSource {
  AuthRemoteDataSource(this._client);

  final DioClient _client;

  /// Mengembalikan record (user, token) - Dart record dipakai untuk return
  /// value sederhana yang tidak perlu jadi class tersendiri.
  Future<({UserModel user, String token})> login({
    required String email,
    required String password,
  }) async {
    final response = await _client.post('/auth/login', data: {
      'email': email,
      'password': password,
    });

    final data = response['data'] as Map<String, dynamic>;

    return (
      user: UserModel.fromJson(data['user'] as Map<String, dynamic>),
      token: data['token'] as String,
    );
  }

  Future<void> logout() => _client.post('/auth/logout');

  Future<UserModel> getCurrentUser() async {
    final response = await _client.get('/auth/me');
    return UserModel.fromJson(response['data'] as Map<String, dynamic>);
  }
}
