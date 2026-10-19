import 'package:dio/dio.dart';

import '../storage/token_storage.dart';

enum ApiAuthTokenMode { active, primary }

const apiAuthTokenModeExtraKey = 'odinApiAuthTokenMode';

class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._tokenStorage);

  final TokenStorage _tokenStorage;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final primaryOnly =
        options.extra[apiAuthTokenModeExtraKey] == ApiAuthTokenMode.primary;
    final token = _tokenStorage is SessionTokenSlots
        ? primaryOnly
              ? await (_tokenStorage as SessionTokenSlots).readPrimaryToken()
              : await (_tokenStorage as SessionTokenSlots).readActiveToken()
        : await _tokenStorage.readToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode == 401) {
      final authorization = err.requestOptions.headers['Authorization']
          ?.toString();
      final requestToken = authorization?.replaceFirst(
        RegExp(r'^Bearer\s+', caseSensitive: false),
        '',
      );
      final primaryOnly =
          err.requestOptions.extra[apiAuthTokenModeExtraKey] ==
          ApiAuthTokenMode.primary;
      final recovered = _tokenStorage is SessionTokenSlots
          ? await (_tokenStorage as SessionTokenSlots).handleUnauthorized(
              requestToken: requestToken,
              primaryTokenOnly: primaryOnly,
            )
          : false;
      if (!recovered) await _tokenStorage.clearToken();
    }
    handler.next(err);
  }
}
