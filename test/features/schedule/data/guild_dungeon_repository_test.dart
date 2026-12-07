import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/core/network/api_client.dart';
import 'package:odin_guild_app/core/network/api_exception.dart';
import 'package:odin_guild_app/core/storage/token_storage.dart';
import 'package:odin_guild_app/core/time/server_clock.dart';
import 'package:odin_guild_app/features/schedule/data/guild_dungeon_repository.dart';
import 'package:odin_guild_app/features/schedule/data/schedule_repository.dart';

void main() {
  const path = '/api/v1/guild/fixed-schedules/guild-dungeon';

  test('미설정 길드는 {"data":null}을 null로 읽는다', () async {
    final requests = <RequestOptions>[];
    final repository = ApiGuildDungeonRepository(
      _client((options, handler) {
        requests.add(options);
        handler.resolve(_ok(options, <String, dynamic>{'data': null}));
      }),
    );

    expect(await repository.fetch(), isNull);
    expect(requests.single.method, 'GET');
    expect(requests.single.path, path);
  });

  test('설정된 길드의 요일·시각·적용 시작 시각을 읽는다', () async {
    final repository = ApiGuildDungeonRepository(
      _client((options, handler) {
        handler.resolve(
          _ok(options, <String, dynamic>{
            'data': <String, dynamic>{
              'id': 105,
              'dayOfWeek': 1,
              'timeText': '21:30:00',
              'effectiveAt': 1796641200001,
            },
          }),
        );
      }),
    );

    final setting = await repository.fetch();

    expect(setting!.id, 105);
    expect(setting.dayOfWeek, 1);
    expect(setting.timeText, '21:30:00');
    expect(setting.effectiveAt, 1796641200001);
    expect(setting.summary, '매주 월요일 21:30');
  });

  test('저장은 PUT으로 요일 번호와 HH:mm:ss를 보내고 저장된 설정을 돌려준다', () async {
    final requests = <RequestOptions>[];
    final repository = ApiGuildDungeonRepository(
      _client((options, handler) {
        requests.add(options);
        handler.resolve(
          _ok(options, <String, dynamic>{
            'data': <String, dynamic>{
              'id': 105,
              'dayOfWeek': 7,
              'timeText': '20:00:00',
              'effectiveAt': 1796641200002,
            },
          }),
        );
      }),
    );

    final saved = await repository.save(dayOfWeek: 7, timeText: '20:00:00');

    expect(requests.single.method, 'PUT');
    expect(requests.single.path, path);
    expect(requests.single.data, <String, dynamic>{
      'dayOfWeek': 7,
      'timeText': '20:00:00',
    });
    expect(saved.summary, '매주 일요일 20:00');
  });

  test('부주 계정의 403 DEPUTY_FEATURE_FORBIDDEN은 서버 메시지와 코드를 그대로 전달한다', () async {
    final repository = ApiGuildDungeonRepository(
      _client((options, handler) {
        handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response<Object?>(
              requestOptions: options,
              statusCode: 403,
              data: <String, dynamic>{
                'code': 'DEPUTY_FEATURE_FORBIDDEN',
                'message': '부주 계정에서는 사용할 수 없는 기능입니다.',
              },
            ),
          ),
        );
      }),
    );

    await expectLater(
      repository.save(dayOfWeek: 1, timeText: '21:30:00'),
      throwsA(
        isA<ApiException>()
            .having((error) => error.code, 'code', 'DEPUTY_FEATURE_FORBIDDEN')
            .having((error) => error.statusCode, 'statusCode', 403),
      ),
    );
  });

  test('보스 목록의 길던 항목은 effectiveAt을 함께 읽는다', () async {
    final repository = ApiScheduleRepository(
      _client((options, handler) {
        handler.resolve(
          _ok(options, <String, dynamic>{
            'data': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 3,
                'type': '본섭',
                'region': '요툰하임',
                'boss': '파르바',
                'cooldownHours': 12,
                'days': <String>[],
              },
              <String, dynamic>{
                'id': 105,
                'type': '고정',
                'region': '공통',
                'boss': '길던',
                'cooldownHours': 0,
                'timeText': '21:30:00',
                'days': <String>['월'],
                'effectiveAt': 1796641200001,
              },
            ],
          }),
        );
      }),
      ServerClock(),
    );

    final definitions = await repository.fetchBossDefinitions();

    expect(definitions.first.effectiveAt, isNull);
    expect(definitions.last.boss, '길던');
    expect(definitions.last.days, <String>['월']);
    expect(definitions.last.effectiveAt, 1796641200001);
  });
}

Response<Object?> _ok(RequestOptions options, Object? data) {
  return Response<Object?>(
    requestOptions: options,
    statusCode: 200,
    data: data,
  );
}

ApiClient _client(
  void Function(RequestOptions, RequestInterceptorHandler) onRequest,
) {
  final client = ApiClient(
    baseUrl: 'https://example.test',
    tokenStorage: _FakeTokenStorage(),
  );
  client.raw.interceptors.add(InterceptorsWrapper(onRequest: onRequest));
  return client;
}

class _FakeTokenStorage implements TokenStorage {
  @override
  Future<void> clearToken() async {}

  @override
  Future<String?> readToken() async => 'test-token';

  @override
  Future<void> writeToken(String token, {bool persist = true}) async {}
}
