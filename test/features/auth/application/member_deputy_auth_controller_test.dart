import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/core/storage/session_metadata_storage.dart';
import 'package:odin_guild_app/core/storage/token_storage.dart';
import 'package:odin_guild_app/features/auth/application/auth_controller.dart';
import 'package:odin_guild_app/features/auth/data/auth_repository.dart';
import 'package:odin_guild_app/features/auth/domain/profile_settings.dart';
import 'package:odin_guild_app/features/auth/domain/profile_update_request.dart';
import 'package:odin_guild_app/features/auth/domain/registration_request.dart';
import 'package:odin_guild_app/features/auth/domain/session.dart';
import 'package:odin_guild_app/features/auth/domain/user_profile.dart';
import 'package:odin_guild_app/features/auth/domain/user_role.dart';
import 'package:odin_guild_app/features/member_delegations/domain/member_delegation.dart';
import 'package:odin_guild_app/features/push_notifications/application/push_notification_service.dart';
import 'package:odin_guild_app/features/deputy/domain/deputy_character.dart';

void main() {
  test('회원 부주 세션은 delegated token을 별도 저장하고 종료 시 기본 세션을 복구한다', () async {
    final tokenStorage = _MemorySessionTokenSlots();
    final container = _container(tokenStorage);
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    final auth = container.read(authControllerProvider.notifier);
    final primary = await auth.login(
      username: 'deputy',
      password: 'password',
      autoLogin: true,
    );
    expect(primary.isMemberDeputy, isFalse);
    expect(await tokenStorage.readActiveToken(), 'primary-token');
    final selectedCharacter = _delegatedSession().activeCharacter;
    final delegated = await auth.startMemberDeputySession(
      MemberDelegationSession.fromJson(<String, dynamic>{
        'token': 'delegated-token',
      }),
      selectedCharacter: selectedCharacter,
    );

    expect(delegated.isMemberDeputy, isTrue);
    expect(tokenStorage.primary, 'primary-token');
    expect(tokenStorage.delegated, 'delegated-token');
    expect(await tokenStorage.readActiveToken(), 'delegated-token');
    expect(container.read(authControllerProvider).value?.ownerNickname, '대상회원');

    await container
        .read(authControllerProvider.notifier)
        .exitMemberDeputyMode();

    expect(
      container.read(authControllerProvider).value?.isMemberDeputy,
      isFalse,
    );
    expect(container.read(authControllerProvider).value?.userId, 20);
    expect(tokenStorage.delegated, isNull);
    expect(await tokenStorage.readActiveToken(), 'primary-token');
  });

  test('부주 모드에서 대상 캐릭터를 바꿔도 기본 세션을 보존하고 종료할 수 있다', () async {
    final tokenStorage = _MemorySessionTokenSlots();
    final container = _container(tokenStorage);
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    final auth = container.read(authControllerProvider.notifier);
    await auth.login(username: 'deputy', password: 'password', autoLogin: true);
    await auth.startMemberDeputySession(_delegatedSession());
    final switched = await auth.startMemberDeputySession(
      _delegatedSession(
        ownerUserId: 11,
        ownerNickname: '다른 대상회원',
        characterKey: 'ALTERNATE:11',
        characterName: '다른 대상 부캐',
      ),
    );

    expect(switched.ownerUserId, 11);
    expect(switched.activeCharacter?.characterKey, 'ALTERNATE:11');
    expect(tokenStorage.primary, 'primary-token');
    expect(tokenStorage.delegated, 'delegated-token');
    expect(await tokenStorage.readActiveToken(), 'delegated-token');

    await auth.exitMemberDeputyMode();
    expect(container.read(authControllerProvider).value?.userId, 20);
    expect(await tokenStorage.readActiveToken(), 'primary-token');
  });

  test('회원 부주 요청 중 401이면 기본 세션으로 복귀하고 안내를 남긴다', () async {
    final tokenStorage = _MemorySessionTokenSlots();
    final container = _container(tokenStorage);
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    await container
        .read(authControllerProvider.notifier)
        .login(username: 'deputy', password: 'password', autoLogin: true);
    await container
        .read(authControllerProvider.notifier)
        .startMemberDeputySession(_delegatedSession());

    expect(await tokenStorage.handleUnauthorized(), isTrue);
    expect(
      container.read(authControllerProvider).value?.isMemberDeputy,
      isFalse,
    );
    expect(await tokenStorage.readActiveToken(), 'primary-token');
    expect(
      container.read(memberDeputySessionNoticeProvider),
      '부주 권한이 해제되었거나 세션이 만료되었습니다.',
    );
  });

  test('기본 MEMBER token이 401이면 회원과 부주 세션을 모두 종료한다', () async {
    final tokenStorage = _MemorySessionTokenSlots();
    final container = _container(tokenStorage);
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    final auth = container.read(authControllerProvider.notifier);
    await auth.login(username: 'deputy', password: 'password', autoLogin: true);
    await auth.startMemberDeputySession(_delegatedSession());

    expect(
      await tokenStorage.handleUnauthorized(
        requestToken: 'primary-token',
        primaryTokenOnly: true,
      ),
      isTrue,
    );
    expect(container.read(authControllerProvider).value, isNull);
    expect(tokenStorage.primary, isNull);
    expect(tokenStorage.delegated, isNull);
  });
}

MemberDelegationSession _delegatedSession({
  int ownerUserId = 10,
  String ownerNickname = '대상회원',
  String characterKey = 'MAIN:10',
  String characterName = '대상캐릭터',
}) {
  return MemberDelegationSession(
    token: 'delegated-token',
    guildId: 1,
    ownerUserId: ownerUserId,
    ownerUsername: 'owner',
    ownerNickname: ownerNickname,
    deputyUserId: 20,
    deputyUsername: 'deputy',
    deputyNickname: '부주회원',
    activeCharacter: DeputyCharacter(
      characterKey: characterKey,
      characterType: characterKey.startsWith('ALTERNATE')
          ? 'ALTERNATE'
          : 'MAIN',
      ownerUserId: ownerUserId,
      ownerNickname: ownerNickname,
      characterName: characterName,
      mainClass: '직업',
      combatPower: 100000,
    ),
    principalType: SessionPrincipalType.memberDeputy,
  );
}

ProviderContainer _container(_MemorySessionTokenSlots tokenStorage) {
  return ProviderContainer(
    overrides: [
      tokenStorageProvider.overrideWithValue(tokenStorage),
      authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
      sessionMetadataStorageProvider.overrideWithValue(
        _FakeSessionMetadataStorage(),
      ),
      memberDeputySessionMetadataStorageProvider.overrideWithValue(
        _FakeMemberDeputyMetadataStorage(),
      ),
      pushTokenLifecycleProvider.overrideWithValue(_FakePushTokenLifecycle()),
    ],
  );
}

class _MemorySessionTokenSlots implements TokenStorage, SessionTokenSlots {
  String? primary;
  String? delegated;
  ActiveSessionSlot active = ActiveSessionSlot.primary;
  Future<void> Function()? expiryHandler;
  Future<void> Function()? primaryExpiryHandler;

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
  }) async {
    if (primaryTokenOnly) {
      if (requestToken != null && requestToken != primary) return true;
      await clearToken();
      if (primaryExpiryHandler != null) await primaryExpiryHandler!();
      return true;
    }
    if (requestToken != null && requestToken != await readActiveToken()) {
      return true;
    }
    if (active != ActiveSessionSlot.memberDeputy) return false;
    await clearMemberDeputyToken();
    if (expiryHandler != null) await expiryHandler!();
    return true;
  }

  @override
  void setMemberDeputyExpiryHandler(Future<void> Function()? handler) {
    expiryHandler = handler;
  }

  @override
  void setPrimarySessionExpiryHandler(Future<void> Function()? handler) {
    primaryExpiryHandler = handler;
  }
}

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<void> deleteMe({required String password}) async {}

  @override
  Future<UserProfile> fetchMe() async =>
      const UserProfile(id: 20, role: UserRole.member, nickname: '부주회원');

  @override
  Future<ProfileSettings> fetchProfileSettings() async =>
      const ProfileSettings(allowCombatPowerEdit: true);

  @override
  Future<Session> login({
    required String username,
    required String password,
  }) async => const Session(
    accessToken: 'primary-token',
    userId: 20,
    username: 'deputy',
    nickname: '부주회원',
    role: UserRole.member,
  );

  @override
  Future<String?> register(RegistrationRequest request) async => null;

  @override
  Future<void> updateMe(ProfileUpdateRequest request) async {}
}

class _FakeSessionMetadataStorage implements SessionMetadataStorage {
  Session? value;

  @override
  Future<Session?> read() async => value;

  @override
  Future<void> write(Session session, {required bool persist}) async {
    value = persist ? session : null;
  }

  @override
  Future<void> clear() async => value = null;
}

class _FakeMemberDeputyMetadataStorage
    implements MemberDeputySessionMetadataStorage {
  Session? value;

  @override
  Future<Session?> readMemberDeputy() async => value;

  @override
  Future<void> writeMemberDeputy(
    Session session, {
    required bool persist,
  }) async {
    value = persist ? session : null;
  }

  @override
  Future<void> clearMemberDeputy() async => value = null;
}

class _FakePushTokenLifecycle implements PushTokenLifecycle {
  @override
  Future<void> registerAfterAuthentication() async {}

  @override
  Future<void> removeBeforeLogout() async {}
}
