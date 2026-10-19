import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../data/member_delegation_repository.dart';
import '../domain/member_delegation.dart';

enum MemberDelegationRevokeOutcome { revoked, alreadyRevoked }

class MemberDelegationsController extends AsyncNotifier<MemberDelegationLists> {
  int _refreshRevision = 0;

  @override
  Future<MemberDelegationLists> build() {
    return ref.read(memberDelegationRepositoryProvider).fetchDelegations();
  }

  Future<void> refresh() async {
    final revision = ++_refreshRevision;
    state = const AsyncLoading<MemberDelegationLists>();
    try {
      final lists = await ref
          .read(memberDelegationRepositoryProvider)
          .fetchDelegations();
      if (revision != _refreshRevision) return;
      state = AsyncData<MemberDelegationLists>(lists);
    } catch (error, stackTrace) {
      if (revision != _refreshRevision) return;
      state = AsyncError<MemberDelegationLists>(error, stackTrace);
      rethrow;
    }
  }

  Future<MemberDelegation> addDeputy(int deputyUserId) async {
    final delegation = await ref
        .read(memberDelegationRepositoryProvider)
        .createDelegation(deputyUserId: deputyUserId);
    await refresh();
    return delegation;
  }

  Future<MemberDelegationRevokeOutcome> revokeDeputy(int deputyUserId) async {
    try {
      await ref
          .read(memberDelegationRepositoryProvider)
          .revokeDelegation(deputyUserId: deputyUserId);
    } catch (error, stackTrace) {
      if (error is! ApiException ||
          error.code != 'MEMBER_DELEGATION_NOT_FOUND') {
        rethrow;
      }

      // DELETE can race with a prior revoke or a stale screen. Reconcile the
      // list before deciding whether this is still an error for the user.
      try {
        await refresh();
      } catch (_) {
        Error.throwWithStackTrace(error, stackTrace);
      }

      final latestLists = state.asData?.value;
      final stillOwned = latestLists?.owned.any(
        (delegation) => delegation.deputyUserId == deputyUserId,
      );
      if (stillOwned == false) {
        return MemberDelegationRevokeOutcome.alreadyRevoked;
      }
      Error.throwWithStackTrace(error, stackTrace);
    }

    await refresh();
    return MemberDelegationRevokeOutcome.revoked;
  }

  Future<MemberDelegationSession> createSession({
    required int ownerUserId,
    String? characterKey,
    CancelToken? cancelToken,
  }) {
    return ref
        .read(memberDelegationRepositoryProvider)
        .createSession(
          ownerUserId: ownerUserId,
          characterKey: characterKey,
          cancelToken: cancelToken,
        );
  }

  Future<List<MemberDelegationTarget>> fetchTargets({
    CancelToken? cancelToken,
  }) {
    return ref
        .read(memberDelegationRepositoryProvider)
        .fetchTargets(cancelToken: cancelToken);
  }
}

final memberDelegationsControllerProvider =
    AsyncNotifierProvider<MemberDelegationsController, MemberDelegationLists>(
      MemberDelegationsController.new,
    );
