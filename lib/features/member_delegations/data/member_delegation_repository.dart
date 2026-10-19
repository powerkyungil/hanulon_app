import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/api_paths.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/auth_interceptor.dart';
import '../domain/member_delegation.dart';

abstract interface class MemberDelegationRepository {
  Future<MemberDelegationLists> fetchDelegations();

  Future<List<MemberDelegationTarget>> fetchTargets({CancelToken? cancelToken});

  Future<MemberDelegation> createDelegation({required int deputyUserId});

  Future<void> revokeDelegation({required int deputyUserId});

  Future<MemberDelegationSession> createSession({
    required int ownerUserId,
    String? characterKey,
    CancelToken? cancelToken,
  });
}

class ApiMemberDelegationRepository implements MemberDelegationRepository {
  const ApiMemberDelegationRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<MemberDelegationLists> fetchDelegations() {
    return _apiClient.get<MemberDelegationLists>(
      ApiPaths.memberDelegations,
      authTokenMode: ApiAuthTokenMode.primary,
      decode: (data) => MemberDelegationLists.fromJson(_mapPayload(data)),
    );
  }

  @override
  Future<List<MemberDelegationTarget>> fetchTargets({
    CancelToken? cancelToken,
  }) {
    return _apiClient.get<List<MemberDelegationTarget>>(
      ApiPaths.memberDelegationTargets,
      authTokenMode: ApiAuthTokenMode.primary,
      cancelToken: cancelToken,
      decode: MemberDelegationTarget.listFromResponse,
    );
  }

  @override
  Future<MemberDelegation> createDelegation({required int deputyUserId}) {
    return _apiClient.post<MemberDelegation>(
      ApiPaths.memberDelegations,
      data: <String, int>{'deputyUserId': deputyUserId},
      authTokenMode: ApiAuthTokenMode.primary,
      decode: (data) => MemberDelegation.fromJson(_mapPayload(data)),
    );
  }

  @override
  Future<void> revokeDelegation({required int deputyUserId}) {
    return _apiClient.delete<void>(
      ApiPaths.memberDelegation(deputyUserId),
      authTokenMode: ApiAuthTokenMode.primary,
      decode: (_) {},
    );
  }

  @override
  Future<MemberDelegationSession> createSession({
    required int ownerUserId,
    String? characterKey,
    CancelToken? cancelToken,
  }) {
    final data = <String, dynamic>{'ownerUserId': ownerUserId};
    final normalizedCharacterKey = characterKey?.trim() ?? '';
    if (normalizedCharacterKey.isNotEmpty) {
      data['characterKey'] = normalizedCharacterKey;
    }
    return _apiClient.post<MemberDelegationSession>(
      ApiPaths.memberDelegationSession,
      data: data,
      authTokenMode: ApiAuthTokenMode.primary,
      cancelToken: cancelToken,
      decode: (response) =>
          MemberDelegationSession.fromJson(_mapPayload(response)),
    );
  }

  static Map<String, dynamic> _mapPayload(Object? data) {
    if (data is Map<String, dynamic>) {
      final payload = data['data'];
      if (payload is Map<String, dynamic>) return payload;
      return data;
    }
    throw const FormatException('회원 부주 응답 형식이 올바르지 않습니다.');
  }
}

final memberDelegationRepositoryProvider = Provider<MemberDelegationRepository>(
  (ref) => ApiMemberDelegationRepository(ref.watch(apiClientProvider)),
);
