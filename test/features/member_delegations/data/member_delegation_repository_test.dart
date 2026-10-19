import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/core/network/api_client.dart';
import 'package:odin_guild_app/core/storage/token_storage.dart';
import 'package:odin_guild_app/features/member_delegations/data/member_delegation_repository.dart';
import 'package:odin_guild_app/features/member_delegations/domain/member_delegation.dart';

void main() {
  test('활성 상태 필드가 생략된 미해제 관계는 활성으로 취급한다', () {
    final lists = MemberDelegationLists.fromJson(<String, dynamic>{
      'owned': <Map<String, dynamic>>[
        <String, dynamic>{'deputyUserId': 20, 'revokedAt': null},
      ],
      'received': <dynamic>[],
    });

    expect(lists.owned, hasLength(1));
    expect(lists.owned.single.isActive, isTrue);
  });

  test('owned와 received 관계 응답을 정확히 파싱한다', () async {
    final client = _client((options, handler) {
      handler.resolve(
        Response<Object?>(
          requestOptions: options,
          statusCode: 200,
          data: <String, dynamic>{
            'data': <String, dynamic>{
              'owned': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 1,
                  'guildId': 7,
                  'ownerUserId': 10,
                  'ownerUsername': 'owner',
                  'ownerNickname': '대상회원',
                  'deputyUserId': 20,
                  'deputyUsername': 'deputy',
                  'deputyNickname': '부주회원',
                  'isActive': true,
                  'createdAt': '2026-10-07T00:00:00.000Z',
                  'updatedAt': '2026-10-07T00:00:00.000Z',
                  'revokedAt': null,
                },
                <String, dynamic>{
                  'id': 2,
                  'guildId': 7,
                  'ownerUserId': 10,
                  'ownerUsername': 'owner',
                  'ownerNickname': '대상회원',
                  'deputyUserId': 30,
                  'deputyUsername': 'london',
                  'deputyNickname': '런던이',
                  'isActive': false,
                  'createdAt': '2026-10-07T00:00:00.000Z',
                  'updatedAt': '2026-10-07T00:00:00.000Z',
                  'revokedAt': '2026-10-07T01:00:00.000Z',
                },
              ],
              'received': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 3,
                  'guildId': 7,
                  'ownerUserId': 40,
                  'ownerUsername': 'owner2',
                  'ownerNickname': '대상회원2',
                  'deputyUserId': 20,
                  'deputyUsername': 'deputy',
                  'deputyNickname': '부주회원',
                  'isActive': false,
                  'revokedAt': '2026-10-07T01:00:00.000Z',
                },
              ],
            },
          },
        ),
      );
    });

    final lists = await ApiMemberDelegationRepository(
      client,
    ).fetchDelegations();

    expect(lists.owned.single.ownerNickname, '대상회원');
    expect(lists.owned.single.deputyUsername, 'deputy');
    expect(lists.owned.single.createdAt, isNotNull);
    expect(lists.owned, hasLength(1));
    expect(lists.received, isEmpty);
  });

  test('부주 등록·세션 발급 요청을 API 계약대로 보낸다', () async {
    final requests = <RequestOptions>[];
    final client = _client((options, handler) {
      requests.add(options);
      final data = options.path == '/api/v1/member-delegations/session'
          ? <String, dynamic>{
              'data': <String, dynamic>{
                'token': 'delegated-token',
                'guildId': 7,
                'ownerUserId': 10,
                'ownerUsername': 'owner',
                'ownerNickname': '대상회원',
                'deputyUserId': 20,
                'deputyUsername': 'deputy',
                'deputyNickname': '부주회원',
                'activeCharacter': <String, dynamic>{
                  'characterKey': 'MAIN:10',
                  'characterType': 'MAIN',
                  'ownerUserId': 10,
                  'ownerNickname': '대상회원',
                  'characterName': '대상캐릭터',
                  'mainClass': '직업',
                  'combatPower': 100000,
                },
                'principalType': 'MEMBER_DEPUTY',
              },
            }
          : <String, dynamic>{
              'data': <String, dynamic>{
                'id': 1,
                'guildId': 7,
                'ownerUserId': 10,
                'ownerUsername': 'owner',
                'ownerNickname': '대상회원',
                'deputyUserId': 20,
                'deputyUsername': 'deputy',
                'deputyNickname': '부주회원',
                'isActive': true,
              },
            };
      handler.resolve(
        Response<Object?>(
          requestOptions: options,
          statusCode: options.method == 'POST' ? 201 : 204,
          data: data,
        ),
      );
    });

    final repository = ApiMemberDelegationRepository(client);
    await repository.createDelegation(deputyUserId: 20);
    await repository.revokeDelegation(deputyUserId: 20);
    final session = await repository.createSession(
      ownerUserId: 10,
      characterKey: 'MAIN:10',
    );

    expect(requests[0].method, 'POST');
    expect(requests[0].path, '/api/v1/member-delegations');
    expect(requests[0].data, <String, int>{'deputyUserId': 20});
    expect(requests[1].method, 'DELETE');
    expect(requests[1].path, '/api/v1/member-delegations/20');
    expect(requests[2].data, <String, dynamic>{
      'ownerUserId': 10,
      'characterKey': 'MAIN:10',
    });
    expect(session.principalType.apiValue, 'MEMBER_DEPUTY');
    expect(session.activeCharacter?.characterKey, 'MAIN:10');
  });

  test('부주 모드에서도 대상 조회와 세션 발급은 기본 MEMBER token을 쓴다', () async {
    final storage = _DeputyActiveTokenStorage();
    final requests = <RequestOptions>[];
    final client = _clientWithStorage(storage, (options, handler) {
      requests.add(options);
      final data = options.path == '/api/v1/member-delegations/targets'
          ? <String, dynamic>{
              'data': <Map<String, dynamic>>[
                <String, dynamic>{
                  'ownerUserId': 10,
                  'ownerNickname': '대상회원',
                  'characters': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'characterKey': 'MAIN:10',
                      'characterType': 'MAIN',
                      'ownerUserId': 10,
                      'ownerNickname': '대상회원',
                      'characterName': '본캐',
                      'mainClass': '전사',
                      'combatPower': 120000,
                    },
                    <String, dynamic>{
                      'characterKey': 'ALTERNATE:10',
                      'characterType': 'ALTERNATE',
                      'ownerUserId': 10,
                      'ownerNickname': '대상회원',
                      'characterName': '부캐',
                      'mainClass': '마법사',
                      'combatPower': 90000,
                    },
                  ],
                },
              ],
            }
          : <String, dynamic>{
              'data': <String, dynamic>{
                'token': 'new-delegated-token',
                'guildId': 7,
                'ownerUserId': 10,
                'ownerUsername': 'owner',
                'ownerNickname': '대상회원',
                'deputyUserId': 20,
                'deputyUsername': 'deputy',
                'deputyNickname': '부주회원',
                'activeCharacter': <String, dynamic>{
                  'characterKey': 'ALTERNATE:10',
                  'characterType': 'ALTERNATE',
                  'ownerUserId': 10,
                  'ownerNickname': '대상회원',
                  'characterName': '부캐',
                  'mainClass': '마법사',
                  'combatPower': 90000,
                },
                'principalType': 'MEMBER_DEPUTY',
              },
            };
      handler.resolve(
        Response<Object?>(
          requestOptions: options,
          statusCode: options.method == 'POST' ? 201 : 200,
          data: data,
        ),
      );
    });
    final repository = ApiMemberDelegationRepository(client);

    final targets = await repository.fetchTargets();
    final session = await repository.createSession(
      ownerUserId: 10,
      characterKey: 'ALTERNATE:10',
    );

    expect(targets.single.characters, hasLength(2));
    expect(targets.single.characters.last.characterName, '부캐');
    expect(requests.map((request) => request.path), <String>[
      '/api/v1/member-delegations/targets',
      '/api/v1/member-delegations/session',
    ]);
    expect(
      requests.map((request) => request.headers['Authorization']),
      everyElement('Bearer primary-token'),
    );
    expect(requests.last.data, <String, dynamic>{
      'ownerUserId': 10,
      'characterKey': 'ALTERNATE:10',
    });
    expect(session.activeCharacter?.characterKey, 'ALTERNATE:10');
    expect(storage.primary, 'primary-token');
    expect(storage.delegated, 'delegated-token');
    expect(storage.active, ActiveSessionSlot.memberDeputy);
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

ApiClient _clientWithStorage(
  TokenStorage storage,
  void Function(RequestOptions, RequestInterceptorHandler) onRequest,
) {
  final client = ApiClient(
    baseUrl: 'https://example.test',
    tokenStorage: storage,
  );
  client.raw.interceptors.add(InterceptorsWrapper(onRequest: onRequest));
  return client;
}

class _FakeTokenStorage implements TokenStorage {
  @override
  Future<void> clearToken() async {}

  @override
  Future<String?> readToken() async => 'primary-token';

  @override
  Future<void> writeToken(String token, {bool persist = true}) async {}
}

class _DeputyActiveTokenStorage implements TokenStorage, SessionTokenSlots {
  String? primary = 'primary-token';
  String? delegated = 'delegated-token';
  ActiveSessionSlot active = ActiveSessionSlot.memberDeputy;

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
    active = ActiveSessionSlot.primary;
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
  }) async => false;

  @override
  void setMemberDeputyExpiryHandler(Future<void> Function()? handler) {}

  @override
  void setPrimarySessionExpiryHandler(Future<void> Function()? handler) {}
}
