import 'package:virtual_bank_app/core/api/api_client.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/core/storage/token_storage.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';

class AuthRepository {
  AuthRepository(this._api, this._tokens);

  final ApiClient _api;
  final TokenStorage _tokens;

  /// Fires when the server ends the session (refresh token rejected).
  Stream<void> get sessionExpired => _api.sessionExpired;

  Future<void> register({
    required String fullName,
    required String email,
    required String mobile,
    required String password,
  }) =>
      _api.post('/api/v1/auth/register', data: {
        'fullName': fullName,
        'email': email,
        'mobile': mobile,
        'password': password,
      });

  Future<void> verifyEmail(String token) =>
      _api.get('/api/v1/auth/verify-email', query: {'token': token});

  Future<void> verifyMobileCode({required String email, required String code}) =>
      _api.post('/api/v1/auth/verify-mobile', data: {'email': email, 'code': code});

  Future<void> resendActivation({required String email, required String channel}) =>
      _api.post('/api/v1/auth/resend-activation', data: {'email': email, 'channel': channel});

  Future<void> login({required String email, required String password}) async {
    final res = await _api.post('/api/v1/auth/login', data: {'email': email, 'password': password});
    final body = res.data as Map<String, dynamic>;
    await _tokens.save(
      accessToken: body['accessToken'] as String,
      refreshToken: body['refreshToken'] as String,
    );
  }

  Future<void> forgotPassword(String email) =>
      _api.post('/api/v1/auth/forgot-password', data: {'email': email});

  Future<void> resetPassword({required String token, required String newPassword}) =>
      _api.post('/api/v1/auth/reset-password', data: {'token': token, 'newPassword': newPassword});

  Future<void> logout() async {
    final refresh = await _tokens.refreshToken;
    try {
      if (refresh != null) {
        await _api.post('/api/v1/auth/logout', data: {'refreshToken': refresh});
      }
    } on ApiException {
      // Even if the server cannot be reached, this device must forget the session.
    } finally {
      await _tokens.clear();
    }
  }

  Future<bool> hasStoredSession() async => (await _tokens.refreshToken) != null;

  /// Silent sign-in at start-up: trades the stored refresh token for fresh tokens.
  Future<bool> restoreSession() => _api.refreshSession();

  Future<UserProfile> fetchProfile() async {
    final res = await _api.get('/api/v1/me', auth: true);
    return UserProfile.fromJson(res.data as Map<String, dynamic>);
  }

  Future<AccountInfo> fetchAccount() async {
    final res = await _api.get('/api/v1/accounts/me', auth: true);
    return AccountInfo.fromJson(res.data as Map<String, dynamic>);
  }
}
