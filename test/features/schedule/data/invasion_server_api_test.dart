import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/core/network/api_client.dart';
import 'package:odin_guild_app/core/network/api_exception.dart';
import 'package:odin_guild_app/core/storage/token_storage.dart';
import 'package:odin_guild_app/core/time/server_clock.dart';
import 'package:odin_guild_app/features/boss_vote/data/boss_vote_repository.dart';
import 'package:odin_guild_app/features/schedule/application/invasion_server_controller.dart';
import 'package:odin_guild_app/features/schedule/data/invasion_server_repository.dart';
import 'package:odin_guild_app/features/schedule/data/schedule_repository.dart';
import 'package:odin_guild_app/features/schedule/domain/boss_schedule.dart';

const _spawnTime = 1_786_406_400_000;

BossSchedule _schedule({required String type, int? invasionServer}) {
  return BossSchedule(
    id: 11,
    bossDefinitionId: 7,
    type: type,
    region: '미드가르드',
    boss: '파르바',
    spawnTime: _spawnTime,
    isMung: false,
    invasionServer: invasionServer,
  );
}

void main() {
  test('일정 응답의 침공 서버 필드를 파싱하고 서버별 참여·마감 상태를 매칭한다', () async {
    final client = _client((options, handler) {
      final data = switch (options.path) {
        '/api/v1/schedules' => <String, dynamic>{
          'data': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 1,
              'bossDefinitionId': 7,
              'type': '침공',
              'region': '미드가르드',
              'boss': '파르바',
              'spawnTime': _spawnTime,
              'invasionServer': 1,
              'invasionServerName': '강글',
            },
            <String, dynamic>{
              'id': 2,
              'bossDefinitionId': 7,
              'type': '침공',
              'region': '미드가르드',
              'boss': '파르바',
              'spawnTime': _spawnTime,
              'invasionServer': 2,
              'invasionServerName': null,
            },
            <String, dynamic>{
              'id': 3,
              'bossDefinitionId': 3,
              'type': '본섭',
              'region': '요툰하임',
              'boss': '파르바',
              'spawnTime': _spawnTime,
              'invasionServer': null,
              'invasionServerName': null,
            },
          ],
        },
        '/api/v1/participation-targets' => <String, dynamic>{
          'data': <String, dynamic>{
            'bossDefinitionIds': <int>[7],
          },
        },
        '/api/v1/participants' => <String, dynamic>{
          'data': <String, dynamic>{
            '침공|미드가르드|파르바|$_spawnTime': <String>['프레이야'],
            '침공#2|미드가르드|파르바|$_spawnTime': <String>['토르', '로키'],
          },
        },
        '/api/v1/participation-states' => <String, dynamic>{
          'data': <String>['침공#2|미드가르드|파르바|$_spawnTime'],
        },
        '/api/v1/time' => <String, dynamic>{
          'data': <String, dynamic>{'epochMs': _spawnTime - 60_000},
        },
        '/api/v1/bosses' => <String, dynamic>{'data': <dynamic>[]},
        _ => throw StateError('예상하지 못한 경로: ${options.path}'),
      };
      handler.resolve(
        Response<Object?>(requestOptions: options, statusCode: 200, data: data),
      );
    });

    final overview = await ApiScheduleRepository(
      client,
      ServerClock(),
    ).fetchOverview();
    final byId = {for (final item in overview.schedules) item.id: item};

    expect(byId[1]!.invasionServer, 1);
    expect(byId[1]!.invasionServerLabel, '강글');
    expect(byId[2]!.invasionServer, 2);
    expect(byId[2]!.invasionServerName, isNull);
    expect(byId[2]!.invasionServerLabel, '침공2');
    expect(byId[3]!.invasionServer, isNull);
    expect(byId[3]!.invasionServerLabel, isNull);

    expect(overview.participantsFor(byId[1]!), <String>['프레이야']);
    expect(overview.participantsFor(byId[2]!), <String>['토르', '로키']);
    expect(overview.closedVoteKeys.contains(byId[1]!.voteKey), isFalse);
    expect(overview.closedVoteKeys.contains(byId[2]!.voteKey), isTrue);
  });

  test('침공 서버가 있는 침공 일정에만 invasionServer를 요청 body에 넣는다', () async {
    final requests = <RequestOptions>[];
    final client = _client((options, handler) {
      requests.add(options);
      handler.resolve(
        Response<Object?>(
          requestOptions: options,
          statusCode: 200,
          data: <String, dynamic>{
            'data': <String, dynamic>{'joined': true},
          },
        ),
      );
    });
    final repository = ApiScheduleRepository(client, ServerClock());
    final invasion2 = _schedule(type: '침공', invasionServer: 2);
    final invasionOmitted = _schedule(type: '침공');
    final main = _schedule(type: '본섭', invasionServer: 2);

    await repository.createSchedules(<BossSchedule>[
      invasion2,
      invasionOmitted,
      main,
    ]);
    await repository.cut(invasion2);
    await repository.mung(invasion2);
    await repository.toggleParticipation(invasion2);
    await repository.cut(main);
    await repository.mung(main);
    await repository.toggleParticipation(main);

    final created =
        (requests[0].data as Map<String, dynamic>)['schedules']
            as List<dynamic>;
    expect((created[0] as Map<String, dynamic>)['invasionServer'], 2);
    expect(
      (created[1] as Map<String, dynamic>).containsKey('invasionServer'),
      isFalse,
    );
    expect(
      (created[2] as Map<String, dynamic>).containsKey('invasionServer'),
      isFalse,
    );
    for (final request in requests.sublist(1, 4)) {
      expect(
        (request.data as Map<String, dynamic>)['invasionServer'],
        2,
        reason: request.path,
      );
    }
    for (final request in requests.sublist(4)) {
      expect(
        (request.data as Map<String, dynamic>).containsKey('invasionServer'),
        isFalse,
        reason: request.path,
      );
    }
  });

  test('투표 응답의 침공 서버 필드와 서버가 내려준 voteKey를 그대로 쓴다', () async {
    final requests = <RequestOptions>[];
    final client = _client((options, handler) {
      requests.add(options);
      final data = options.method == 'GET'
          ? <String, dynamic>{
              'data': <Map<String, dynamic>>[
                <String, dynamic>{
                  'voteKey': '침공#3|미드가르드|파르바|$_spawnTime',
                  'type': '침공',
                  'region': '미드가르드',
                  'boss': '파르바',
                  'spawnTime': _spawnTime,
                  'participants': <dynamic>[],
                  'invasionServer': 3,
                  'invasionServerName': '성울',
                },
                <String, dynamic>{
                  'voteKey': '본섭|요툰하임|파르바|$_spawnTime',
                  'type': '본섭',
                  'region': '요툰하임',
                  'boss': '파르바',
                  'spawnTime': _spawnTime,
                  'participants': <dynamic>[],
                  'invasionServer': null,
                  'invasionServerName': null,
                },
              ],
            }
          : <String, dynamic>{
              'data': <String, dynamic>{'joined': true},
            };
      handler.resolve(
        Response<Object?>(requestOptions: options, statusCode: 200, data: data),
      );
    });
    final repository = ApiBossVoteRepository(client);

    final votes = await repository.fetchVoteBosses();
    await repository.toggleParticipation(votes.first);

    expect(votes.first.invasionServer, 3);
    expect(votes.first.invasionServerLabel, '성울');
    expect(votes.first.voteKey, '침공#3|미드가르드|파르바|$_spawnTime');
    expect(votes.last.invasionServer, isNull);
    expect(votes.last.invasionServerLabel, isNull);
    expect(requests.last.path, contains('%233'));
  });

  test('침공 서버 목록 조회와 추가·이름 변경·삭제 요청을 V1 계약으로 보낸다', () async {
    final requests = <RequestOptions>[];
    final client = _client((options, handler) {
      requests.add(options);
      final data = switch ((options.method, options.path)) {
        ('GET', '/api/v1/invasion-servers') => <String, dynamic>{
          'data': <Map<String, dynamic>>[
            <String, dynamic>{'slot': 2, 'name': '빵글'},
            <String, dynamic>{'slot': 1, 'name': '강글'},
          ],
        },
        ('POST', '/api/v1/invasion-servers') => <String, dynamic>{
          'data': <String, dynamic>{'slot': 3, 'name': '성울'},
        },
        ('PATCH', '/api/v1/invasion-servers/2') => <String, dynamic>{
          'data': <String, dynamic>{'slot': 2, 'name': '빵글2'},
        },
        ('DELETE', '/api/v1/invasion-servers/2') => null,
        _ => throw StateError('예상하지 못한 요청: ${options.method} ${options.path}'),
      };
      handler.resolve(
        Response<Object?>(
          requestOptions: options,
          statusCode: options.method == 'DELETE' ? 204 : 200,
          data: data,
        ),
      );
    });
    final repository = ApiInvasionServerRepository(client);

    final servers = await repository.fetchAll();
    final created = await repository.create('  성울 ');
    final renamed = await repository.rename(2, '빵글2');
    await repository.delete(2);

    expect(servers.map((server) => server.slot), <int>[1, 2]);
    expect(servers.first.name, '강글');
    expect(created.slot, 3);
    expect(requests[1].data, <String, dynamic>{'name': '성울'});
    expect(renamed.name, '빵글2');
    expect(requests[2].data, <String, dynamic>{'name': '빵글2'});
    expect(requests[3].method, 'DELETE');
  });

  test('침공 서버 오류 코드를 한국어 안내로 바꾼다', () {
    ApiException error(int status, String code) => ApiException(
      type: status == 403 ? ApiErrorType.forbidden : ApiErrorType.validation,
      message: 'server message',
      statusCode: status,
      code: code,
    );

    expect(
      invasionServerErrorMessage(error(409, 'INVASION_SERVER_LIMIT')),
      '침공 서버는 최대 5개까지 만들 수 있습니다.',
    );
    expect(
      invasionServerErrorMessage(error(409, 'INVASION_SERVER_NAME_DUPLICATED')),
      '이미 같은 이름의 침공 서버가 있습니다.',
    );
    expect(
      invasionServerErrorMessage(error(422, 'INVASION_SERVER_NAME_INVALID')),
      contains('1~20자'),
    );
    expect(
      invasionServerErrorMessage(
        error(409, 'INVASION_SERVER_DEFAULT_REQUIRED'),
      ),
      '1번 서버는 삭제할 수 없습니다.',
    );
    expect(
      invasionServerErrorMessage(error(404, 'INVASION_SERVER_NOT_FOUND')),
      contains('찾을 수 없습니다'),
    );
    expect(
      invasionServerErrorMessage(error(403, 'FORBIDDEN')),
      contains('길드장과 부길드장'),
    );
  });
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
