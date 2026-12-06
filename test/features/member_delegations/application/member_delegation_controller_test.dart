import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/core/network/api_exception.dart';
import 'package:odin_guild_app/features/member_delegations/application/member_delegation_controller.dart';
import 'package:odin_guild_app/features/member_delegations/data/member_delegation_repository.dart';
import 'package:odin_guild_app/features/member_delegations/domain/member_delegation.dart';

void main() {
  test('해제 API가 NOT_FOUND여도 최신 목록에서 이미 사라졌으면 화면 목록을 갱신한다', () async {
    final repository = _FakeMemberDelegationRepository(
      relationRemainsAfterNotFound: false,
    );
    final container = _container(repository);
    addTearDown(container.dispose);
    await container.read(memberDelegationsControllerProvider.future);

    final outcome = await container
        .read(memberDelegationsControllerProvider.notifier)
        .revokeDeputy(30);

    expect(outcome, MemberDelegationRevokeOutcome.alreadyRevoked);
    expect(repository.fetchCount, 2);
    expect(
      container.read(memberDelegationsControllerProvider).value!.owned,
      isEmpty,
    );
  });

  test('NOT_FOUND 후에도 서버 목록에 관계가 있으면 해제 실패를 유지한다', () async {
    final repository = _FakeMemberDelegationRepository(
      relationRemainsAfterNotFound: true,
    );
    final container = _container(repository);
    addTearDown(container.dispose);
    await container.read(memberDelegationsControllerProvider.future);

    await expectLater(
      container
          .read(memberDelegationsControllerProvider.notifier)
          .revokeDeputy(30),
      throwsA(isA<ApiException>()),
    );

    expect(repository.fetchCount, 2);
    expect(
      container.read(memberDelegationsControllerProvider).value!.owned,
      hasLength(1),
    );
  });
}

ProviderContainer _container(_FakeMemberDelegationRepository repository) {
  return ProviderContainer(
    overrides: [
      memberDelegationRepositoryProvider.overrideWithValue(repository),
    ],
  );
}

class _FakeMemberDelegationRepository implements MemberDelegationRepository {
  _FakeMemberDelegationRepository({required this.relationRemainsAfterNotFound});

  final bool relationRemainsAfterNotFound;
  int fetchCount = 0;

  @override
  Future<MemberDelegationLists> fetchDelegations() async {
    fetchCount++;
    final remains = fetchCount == 1 || relationRemainsAfterNotFound;
    return MemberDelegationLists(
      owned: remains ? <MemberDelegation>[_delegation] : const [],
      received: const [],
    );
  }

  @override
  Future<List<MemberDelegationTarget>> fetchTargets({
    CancelToken? cancelToken,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<MemberDelegation> createDelegation({required int deputyUserId}) {
    throw UnimplementedError();
  }

  @override
  Future<void> revokeDelegation({required int deputyUserId}) async {
    throw const ApiException(
      type: ApiErrorType.validation,
      statusCode: 404,
      code: 'MEMBER_DELEGATION_NOT_FOUND',
      message: '부주 관계를 찾을 수 없습니다.',
    );
  }

  @override
  Future<MemberDelegationSession> createSession({
    required int ownerUserId,
    String? characterKey,
    CancelToken? cancelToken,
  }) {
    throw UnimplementedError();
  }
}

final _delegation = MemberDelegation(
  id: 1,
  guildId: 1,
  ownerUserId: 20,
  ownerUsername: 'member',
  ownerNickname: '회원',
  deputyUserId: 30,
  deputyUsername: 'deputy',
  deputyNickname: '부주',
  isActive: true,
  createdAt: null,
  updatedAt: null,
  revokedAt: null,
);
