import 'dart:async';

import 'package:dio/dio.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/core/storage/token_storage.dart';

/// Thin wrapper around Dio.
///
/// * Requests made with `auth: true` get the access token added.
/// * If such a request returns 401, the refresh token is exchanged once (even if several
///   requests fail at the same time) and the request is retried with the new token.
/// * If the refresh token is rejected, tokens are wiped and [sessionExpired] fires.
class ApiClient {
  ApiClient({required String baseUrl, required TokenStorage tokenStorage})
    : _tokens = tokenStorage,
      dio = Dio(_options(baseUrl)),
      _plain = Dio(_options(baseUrl)) {
    dio.interceptors.add(InterceptorsWrapper(onRequest: _onRequest, onError: _onError));
  }

  static BaseOptions _options(String baseUrl) => BaseOptions(
    baseUrl: baseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    contentType: 'application/json',
    headers: const {'Accept': 'application/json'},
  );

  final Dio dio;
  final Dio _plain; // no interceptors: used for the refresh call itself
  final TokenStorage _tokens;
  final _sessionExpired = StreamController<void>.broadcast();
  Future<bool>? _refreshing;

  Stream<void> get sessionExpired => _sessionExpired.stream;

  Future<Response<dynamic>> get(String path, {Map<String, dynamic>? query, bool auth = false}) => _send(
    () => dio.get<dynamic>(
      path,
      queryParameters: query,
      options: Options(extra: {'auth': auth}),
    ),
  );

  Future<Response<dynamic>> post(String path, {Object? data, bool auth = false, Map<String, String>? headers}) => _send(
    () => dio.post<dynamic>(
      path,
      data: data,
      options: Options(extra: {'auth': auth}, headers: headers),
    ),
  );

  Future<Response<dynamic>> put(String path, {Object? data, bool auth = false}) => _send(
    () => dio.put<dynamic>(
      path,
      data: data,
      options: Options(extra: {'auth': auth}),
    ),
  );

  Future<Response<dynamic>> _send(Future<Response<dynamic>> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Exchanges the stored refresh token. Returns false if there is no valid session.
  Future<bool> refreshSession() {
    final inFlight = _refreshing;
    if (inFlight != null) return inFlight;
    final future = _doRefresh().whenComplete(() => _refreshing = null);
    _refreshing = future;
    return future;
  }

  Future<bool> _doRefresh() async {
    final refresh = await _tokens.refreshToken;
    if (refresh == null) {
      return false;
    }
    try {
      final res = await _plain.post<dynamic>('/api/v1/auth/refresh', data: {'refreshToken': refresh});
      final body = res.data as Map<String, dynamic>;
      await _tokens.save(accessToken: body['accessToken'] as String, refreshToken: body['refreshToken'] as String);
      return true;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        // The server says this session is over (expired, revoked or reused).
        await _tokens.clear();
        _sessionExpired.add(null);
      }
      // Network errors keep the tokens, so the next launch can try again.
      return false;
    }
  }

  Future<void> _onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.extra['auth'] == true) {
      final token = await _tokens.accessToken;
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  Future<void> _onError(DioException err, ErrorInterceptorHandler handler) async {
    final req = err.requestOptions;
    final isAuthRequest = req.extra['auth'] == true;
    final alreadyRetried = req.extra['retried'] == true;
    if (err.response?.statusCode == 401 && isAuthRequest && !alreadyRetried) {
      final refreshed = await refreshSession();
      if (refreshed) {
        req.extra['retried'] = true;
        try {
          final response = await dio.fetch<dynamic>(req);
          return handler.resolve(response);
        } on DioException catch (retryError) {
          return handler.next(retryError);
        }
      }
    }
    handler.next(err);
  }
}
