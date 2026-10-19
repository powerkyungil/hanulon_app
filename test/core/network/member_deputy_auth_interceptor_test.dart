import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/core/network/api_client.dart';
import 'package:odin_guild_app/core/storage/token_storage.dart';

void main() {
  test('회원 부주 모드 요청은 delegated token을 사용하고 401에서 기본 슬롯으로 복귀한다', () async {
    final storage = _FakeSessionTokenSlots()
      ..primary = 'primary-token'
      ..delegated = 'delegated-token'
      ..active = ActiveSessionSlot.memberDeputy;
    RequestOptions? capturedRequest;
    final client = ApiClient(
      baseUrl: 'https://example.test',
      tokenStorage: storage,
    );
    client.raw.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          capturedRequest = options;
          handler.reject(
            DioException(
              requestOptions: options,
              response: Response<Object?>(
                requestOptions: options,
                statusCode: 401,
                data: <String, dynamic>{
                  'error': <String, dynamic>{'code': 'UNAUTHORIZED'},
                },
              ),
              type: DioExceptionType.badResponse,
            ),
            true,
          );
        },
      ),
    );

    await expectLater(
      client.get<Object?>('/protected', decode: (data) => data),
      throwsA(isA<Exception>()),
    );

    expect(capturedRequest?.headers['Authorization'], 'Bearer delegated-token');
    expect(storage.active, ActiveSessionSlot.primary);
    expect(storage.delegated, isNull);
  });

  test('모드 전환 뒤 도착한 오래된 부주 401은 기본 세션을 지우지 않는다', () async {
    final storage = _FakeSessionTokenSlots()
      ..primary = 'primary-token'
      ..delegated = 'old-delegated-token'
      ..active = ActiveSessionSlot.memberDeputy;
    final client = ApiClient(
      baseUrl: 'https://example.test',
      tokenStorage: storage,
    );
    client.raw.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          storage.clearMemberDeputyToken();
          handler.reject(
            DioException(
              requestOptions: options,
              response: Response<Object?>(
                requestOptions: options,
                statusCode: 401,
              ),
              type: DioExceptionType.badResponse,
            ),
            true,
          );
        },
      ),
    );

    await expectLater(
      client.get<Object?>('/protected', decode: (data) => data),
      throwsA(isA<Exception>()),
    );

    expect(storage.primary, 'primary-token');
    expect(storage.active, ActiveSessionSlot.primary);
  });
}

class _FakeSessionTokenSlots implements TokenStorage, SessionTokenSlots {
  String? primary;
  String? delegated;
  ActiveSessionSlot active = ActiveSessionSlot.primary;

  @override
  Future<void> clearToken() async {
    primary = null;
    delegated = null;
    active = ActiveSessionSlot.primary;
  }

  @override
  Future<String?> readToken() => readActiveToken();

  @override
  Future<void> writeToken(String token, {bool persist = true}) async {
    primary = token;
  }

  @override
  Future<String?> readPrimaryToken() async => primary;

  @override
  Future<String?> readMemberDeputyToken() async => delegated;

  @override
  Future<String?> readActiveToken() async =>
      active == ActiveSessionSlot.memberDeputy ? delegated : primary;

  @override
  Future<ActiveSessionSlot> readActiveSessionSlot() async => active;

  @override
  Future<void> writeMemberDeputyToken(
    String token, {
    required bool persist,
  }) async {
    delegated = token;
  }

  @override
  Future<void> activateMemberDeputy({required bool persist}) async {
    active = ActiveSessionSlot.memberDeputy;
  }

  @override
  Future<void> clearMemberDeputyToken() async {
    delegated = null;
    active = ActiveSessionSlot.primary;
  }

  @override
  Future<bool> handleUnauthorized({
    String? requestToken,
    bool primaryTokenOnly = false,
  }) async {
    if (primaryTokenOnly) {
      if (requestToken != primary) return true;
      return false;
    }
    if (requestToken != null && requestToken != await readActiveToken()) {
      return true;
    }
    if (active != ActiveSessionSlot.memberDeputy) return false;
    await clearMemberDeputyToken();
    return true;
  }

  @override
  void setMemberDeputyExpiryHandler(Future<void> Function()? handler) {}

  @override
  void setPrimarySessionExpiryHandler(Future<void> Function()? handler) {}
}
