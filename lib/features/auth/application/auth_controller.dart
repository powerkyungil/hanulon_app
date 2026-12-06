import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/storage/session_metadata_storage.dart';
import '../../../core/storage/token_storage.dart';
import '../../characters/application/character_target_controller.dart';
import '../../deputy/data/deputy_auth_repository.dart';
import '../../deputy/domain/deputy_character.dart';
import '../../member_delegations/domain/member_delegation.dart';
import '../data/auth_repository.dart';
import '../domain/session.dart';
import '../domain/profile_update_request.dart';
import '../domain/user_profile.dart';
import '../domain/user_role.dart';
import '../../push_notifications/application/push_notification_service.dart';

class AuthController extends AsyncNotifier<Session?> {
  bool _persistSessionMetadata = false;
  Session? _primarySession;

  @override
  Future<Session?> build() async {
    final tokenStorage = ref.read(tokenStorageProvider);
    if (tokenStorage case final SessionTokenSlots slots) {
      slots.setMemberDeputyExpiryHandler(_handleMemberDeputySessionExpired);
      slots.setPrimarySessionExpiryHandler(_handlePrimarySessionExpired);
      ref.onDispose(() {
        slots.setMemberDeputyExpiryHandler(null);
        slots.setPrimarySessionExpiryHandler(null);
      });
    }
    return null;
  }

  Future<Session?> restoreSession() async {
    state = const AsyncLoading<Session?>();
    try {
      final tokenStorage = ref.read(tokenStorageProvider);
      final token = await _readPrimaryToken(tokenStorage);
      if (token == null || token.isEmpty) {
        await _clearMemberDeputyArtifacts();
        await _clearSessionMetadata();
        state = const AsyncData<Session?>(null);
        return null;
      }

      final sessionMetadata = await _readSessionMetadata();
      final session = _sessionFromToken(token, metadata: sessionMetadata);
      if (session == null) {
        await tokenStorage.clearToken();
        await _clearMemberDeputyArtifacts();
        await _clearSessionMetadata();
        state = const AsyncData<Session?>(null);
        return null;
      }

      _persistSessionMetadata = true;
      _primarySession = session;
      var restoredSession = session;
      if (tokenStorage case final SessionTokenSlots slots) {
        final activeSlot = await slots.readActiveSessionSlot();
        if (activeSlot == ActiveSessionSlot.memberDeputy) {
          final delegatedToken = await slots.readMemberDeputyToken();
          final delegatedMetadata = await _readMemberDeputyMetadata();
          final delegatedSession = delegatedToken == null
              ? null
              : _sessionFromToken(
                  delegatedToken,
                  metadata: delegatedMetadata,
                  expectedPrincipalType: SessionPrincipalType.memberDeputy,
                );
          if (delegatedSession?.isMemberDeputy == true) {
            restoredSession = delegatedSession!;
          } else {
            await _clearMemberDeputyArtifacts();
          }
        }
      }

      if (restoredSession.isDeputy) {
        try {
          final deputyRepository = ref.read(deputyAuthRepositoryProvider);
          final nickname = await deputyRepository.fetchNickname();
          final activeCharacter = await deputyRepository.fetchActiveCharacter();
          restoredSession = session.copyWith(
            nickname: nickname,
            activeCharacter: activeCharacter,
            clearActiveCharacter: activeCharacter == null,
          );
          await _writeSessionMetadata(restoredSession);
        } catch (error) {
          if (error is ApiException &&
              error.type == ApiErrorType.unauthorized) {
            await tokenStorage.clearToken();
            await _clearSessionMetadata();
            state = const AsyncData<Session?>(null);
            return null;
          }
          rethrow;
        }
      }

      state = AsyncData<Session?>(restoredSession);
      _registerPushTokenWithoutBlocking();
      return restoredSession;
    } catch (error, stackTrace) {
      state = AsyncError<Session?>(error, stackTrace);
      rethrow;
    }
  }

  Session? _sessionFromToken(
    String token, {
    Session? metadata,
    SessionPrincipalType? expectedPrincipalType,
  }) {
    final json = _jwtPayload(token);
    if (json == null) return null;

    final expiration = int.tryParse(json['exp']?.toString() ?? '');
    final nowInSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (expiration != null && expiration <= nowInSeconds) return null;

    final principalType =
        expectedPrincipalType ??
        _principalType(json) ??
        metadata?.principalType ??
        SessionPrincipalType.user;
    if (principalType == SessionPrincipalType.deputy) {
      return _deputySessionFromClaims(token, json, metadata);
    }
    if (principalType == SessionPrincipalType.memberDeputy) {
      return _memberDeputySessionFromClaims(token, json, metadata);
    }

    final userId =
        int.tryParse(json['sub']?.toString() ?? '') ?? metadata?.userId;
    final username = json['username']?.toString() ?? metadata?.username;
    final nickname = json['nickname']?.toString() ?? metadata?.nickname;
    if (userId == null ||
        username == null ||
        username.isEmpty ||
        nickname == null ||
        nickname.isEmpty) {
      return null;
    }
    return Session(
      accessToken: token,
      userId: userId,
      username: username,
      nickname: nickname,
      role: UserRole.fromApi(json['role']?.toString()),
      principalType: SessionPrincipalType.user,
    );
  }

  Session? _memberDeputySessionFromClaims(
    String token,
    Map<String, dynamic> json,
    Session? metadata,
  ) {
    final ownerUserId =
        _optionalInt(json['ownerUserId'] ?? json['owner_user_id']) ??
        metadata?.ownerUserId;
    final deputyUserId =
        _optionalInt(json['deputyUserId'] ?? json['deputy_user_id']) ??
        metadata?.deputyUserId ??
        _optionalInt(json['sub']);
    final ownerUsername =
        (json['ownerUsername'] ?? json['owner_username'])?.toString() ??
        metadata?.ownerUsername;
    final ownerNickname =
        (json['ownerNickname'] ?? json['owner_nickname'])?.toString() ??
        metadata?.ownerNickname;
    final deputyUsername =
        (json['deputyUsername'] ?? json['deputy_username'])?.toString() ??
        metadata?.deputyUsername;
    final deputyNickname =
        (json['deputyNickname'] ?? json['deputy_nickname'])?.toString() ??
        metadata?.deputyNickname;
    final activeCharacter = _characterFromJson(
      json['activeCharacter'] ?? json['active_character'],
    );
    if (ownerUserId == null ||
        deputyUserId == null ||
        ownerNickname == null ||
        deputyUsername == null ||
        deputyNickname == null ||
        deputyUsername.isEmpty ||
        deputyNickname.isEmpty) {
      return null;
    }
    return Session(
      accessToken: token,
      userId: deputyUserId,
      username: deputyUsername,
      nickname: deputyNickname,
      role: UserRole.member,
      principalType: SessionPrincipalType.memberDeputy,
      guildId:
          _optionalInt(json['guildId'] ?? json['guild_id']) ??
          metadata?.guildId,
      activeCharacter: activeCharacter ?? metadata?.activeCharacter,
      permissions:
          _permissions(json['permissions']) ??
          metadata?.permissions ??
          const <String>[],
      ownerUserId: ownerUserId,
      ownerUsername: ownerUsername,
      ownerNickname: ownerNickname,
      deputyUserId: deputyUserId,
      deputyUsername: deputyUsername,
      deputyNickname: deputyNickname,
    );
  }

  Session? _deputySessionFromClaims(
    String token,
    Map<String, dynamic> json,
    Session? metadata,
  ) {
    final deputyId =
        int.tryParse(
          (json['deputyId'] ?? json['deputy_id'] ?? json['sub'])?.toString() ??
              '',
        ) ??
        metadata?.deputyId;
    final username = json['username']?.toString() ?? metadata?.username;
    if (deputyId == null || username == null || username.isEmpty) return null;
    return Session(
      accessToken: token,
      userId:
          int.tryParse(json['userId']?.toString() ?? '') ??
          metadata?.userId ??
          0,
      username: username,
      nickname: json['nickname']?.toString() ?? metadata?.nickname ?? '',
      role: UserRole.deputy,
      principalType: SessionPrincipalType.deputy,
      deputyId: deputyId,
      guildId:
          int.tryParse(
            (json['guildId'] ?? json['guild_id'])?.toString() ?? '',
          ) ??
          metadata?.guildId,
      activeCharacter: metadata?.activeCharacter,
      permissions:
          _permissions(json['permissions']) ??
          metadata?.permissions ??
          const <String>[],
    );
  }

  SessionPrincipalType? _principalType(Map<String, dynamic> json) {
    final raw =
        (json['principalType'] ??
                json['principal_type'] ??
                json['accountType'] ??
                json['account_type'] ??
                json['type'] ??
                json['role'])
            ?.toString()
            .toUpperCase();
    if (raw == 'DEPUTY') return SessionPrincipalType.deputy;
    if (raw == 'MEMBER_DEPUTY') return SessionPrincipalType.memberDeputy;
    if (raw == 'USER' || raw == 'MASTER' || raw == 'ADMIN' || raw == 'MEMBER') {
      return SessionPrincipalType.user;
    }
    return null;
  }

  DeputyCharacter? _characterFromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    return DeputyCharacter.fromJson(value);
  }

  int? _optionalInt(Object? value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '');
  }

  List<String>? _permissions(Object? value) {
    if (value is List<dynamic>) {
      return value.map((item) => item.toString()).toList();
    }
    if (value is Map<String, dynamic>) {
      return value.entries
          .where((entry) => entry.value == true)
          .map((entry) => entry.key)
          .toList();
    }
    return null;
  }

  Map<String, dynamic>? _jwtPayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final json = jsonDecode(payload);
      if (json is Map<String, dynamic>) {
        return json;
      }
    } catch (_) {
      // Token parsing is only used to restore the local session. The server
      // remains responsible for validating the token on authenticated calls.
    }
    return null;
  }

  Future<Session> login({
    required String username,
    required String password,
    required bool autoLogin,
  }) async {
    state = const AsyncLoading<Session?>();
    ref.read(memberDeputySessionNoticeProvider.notifier).state = null;
    final tokenStorage = ref.read(tokenStorageProvider);

    try {
      final session = await ref
          .read(authRepositoryProvider)
          .login(username: username, password: password);
      await _clearMemberDeputyArtifacts();
      await tokenStorage.writeToken(session.accessToken, persist: autoLogin);
      _persistSessionMetadata = autoLogin;
      await _clearSessionMetadata();
      await _writeSessionMetadata(session);
      _primarySession = session;
      ref.invalidate(selectedCharacterKeyProvider);
      ref.invalidate(selectedCharacterNameProvider);
      ref.invalidate(selectedCharacterDetailProvider);

      state = AsyncData<Session?>(session);
      _registerPushTokenWithoutBlocking();
      return session;
    } catch (error, stackTrace) {
      await tokenStorage.clearToken();
      await _clearSessionMetadata();
      state = AsyncError<Session?>(error, stackTrace);
      rethrow;
    }
  }

  Future<Session> loginAsDeputy({
    required String username,
    required String password,
    required bool autoLogin,
  }) async {
    state = const AsyncLoading<Session?>();
    ref.read(memberDeputySessionNoticeProvider.notifier).state = null;
    final tokenStorage = ref.read(tokenStorageProvider);

    try {
      final session = await ref
          .read(deputyAuthRepositoryProvider)
          .login(username: username, password: password);
      await _clearMemberDeputyArtifacts();
      await tokenStorage.writeToken(session.accessToken, persist: autoLogin);
      _persistSessionMetadata = autoLogin;
      await _writeSessionMetadata(session);
      _primarySession = session;
      ref.invalidate(selectedCharacterKeyProvider);
      ref.invalidate(selectedCharacterNameProvider);
      ref.invalidate(selectedCharacterDetailProvider);
      state = AsyncData<Session?>(session);
      _registerPushTokenWithoutBlocking();
      return session;
    } catch (error, stackTrace) {
      await tokenStorage.clearToken();
      await _clearSessionMetadata();
      state = AsyncError<Session?>(error, stackTrace);
      rethrow;
    }
  }

  Future<DeputyCharacter?> selectDeputyCharacter(String characterKey) async {
    final currentSession = state.value;
    if (currentSession == null || !currentSession.isDeputy) {
      throw const FormatException('부주 로그인 세션이 없습니다.');
    }
    await ref
        .read(deputyAuthRepositoryProvider)
        .updateActiveCharacter(characterKey);
    final activeCharacter = await ref
        .read(deputyAuthRepositoryProvider)
        .fetchActiveCharacter();
    final updated = currentSession.copyWith(
      activeCharacter: activeCharacter,
      clearActiveCharacter: activeCharacter == null,
    );
    state = AsyncData<Session?>(updated);
    await _writeSessionMetadata(updated);
    return activeCharacter;
  }

  Future<void> updateDeputyNickname(String nickname) async {
    final currentSession = state.value;
    if (currentSession == null || !currentSession.isDeputy) {
      throw const FormatException('부주 로그인 세션이 없습니다.');
    }
    final updatedNickname = await ref
        .read(deputyAuthRepositoryProvider)
        .updateNickname(nickname);
    final updatedSession = currentSession.copyWith(nickname: updatedNickname);
    state = AsyncData<Session?>(updatedSession);
    await _writeSessionMetadata(updatedSession);
  }

  Future<Session> startMemberDeputySession(
    MemberDelegationSession delegatedSession, {
    DeputyCharacter? selectedCharacter,
  }) async {
    final currentSession = state.value;
    final primarySession = currentSession?.isMemberDeputy == true
        ? _primarySession ?? await _restorePrimarySession()
        : currentSession;
    if (primarySession == null ||
        primarySession.isDelegated ||
        primarySession.role != UserRole.member) {
      throw const FormatException('회원 부주 세션을 시작할 수 없습니다.');
    }
    if (delegatedSession.principalType != SessionPrincipalType.memberDeputy) {
      throw const FormatException('회원 부주 세션 응답 형식이 올바르지 않습니다.');
    }
    if (delegatedSession.deputyUserId > 0 &&
        delegatedSession.deputyUserId != primarySession.userId) {
      throw const FormatException('로그인한 회원과 부주 세션 회원이 일치하지 않습니다.');
    }
    final activeCharacter =
        delegatedSession.activeCharacter ?? selectedCharacter;
    final ownerUserId = delegatedSession.ownerUserId > 0
        ? delegatedSession.ownerUserId
        : activeCharacter?.ownerUserId;
    if (ownerUserId == null || activeCharacter == null) {
      throw const FormatException('부주 세션 대상 캐릭터 정보가 없습니다.');
    }
    if (activeCharacter.ownerUserId != ownerUserId) {
      throw const FormatException('부주 세션과 선택한 대상 캐릭터가 일치하지 않습니다.');
    }
    if (selectedCharacter != null &&
        (selectedCharacter.ownerUserId != ownerUserId ||
            selectedCharacter.characterKey != activeCharacter.characterKey)) {
      throw const FormatException('발급된 부주 세션이 선택한 캐릭터와 일치하지 않습니다.');
    }
    final deputyUserId = delegatedSession.deputyUserId > 0
        ? delegatedSession.deputyUserId
        : primarySession.userId;
    final tokenStorage = ref.read(tokenStorageProvider);
    if (tokenStorage case final SessionTokenSlots slots) {
      ref.read(memberDeputySessionNoticeProvider.notifier).state = null;
      final session = Session(
        accessToken: delegatedSession.token,
        userId: deputyUserId,
        username: delegatedSession.deputyUsername.trim().isEmpty
            ? primarySession.username
            : delegatedSession.deputyUsername,
        nickname: delegatedSession.deputyNickname.trim().isEmpty
            ? primarySession.nickname
            : delegatedSession.deputyNickname,
        role: UserRole.member,
        principalType: SessionPrincipalType.memberDeputy,
        guildId: delegatedSession.guildId > 0
            ? delegatedSession.guildId
            : primarySession.guildId,
        activeCharacter: activeCharacter,
        ownerUserId: ownerUserId,
        ownerUsername: delegatedSession.ownerUsername.trim().isEmpty
            ? null
            : delegatedSession.ownerUsername,
        ownerNickname: delegatedSession.ownerNickname.trim().isEmpty
            ? activeCharacter.ownerNickname
            : delegatedSession.ownerNickname,
        deputyUserId: deputyUserId,
        deputyUsername: delegatedSession.deputyUsername.trim().isEmpty
            ? primarySession.username
            : delegatedSession.deputyUsername,
        deputyNickname: delegatedSession.deputyNickname.trim().isEmpty
            ? primarySession.nickname
            : delegatedSession.deputyNickname,
      );
      _primarySession = primarySession;
      await slots.writeMemberDeputyToken(
        delegatedSession.token,
        persist: _persistSessionMetadata,
      );
      await slots.activateMemberDeputy(persist: _persistSessionMetadata);
      await _writeMemberDeputyMetadata(session);
      state = AsyncData<Session?>(session);
      return session;
    }
    throw const FormatException('회원 부주 세션 저장소를 사용할 수 없습니다.');
  }

  Future<void> exitMemberDeputyMode() async {
    final currentSession = state.value;
    if (currentSession?.isMemberDeputy != true) return;
    await _clearMemberDeputyArtifacts();
    final primary = _primarySession ?? await _restorePrimarySession();
    state = AsyncData<Session?>(primary);
  }

  Future<void> logout() async {
    ref.read(memberDeputySessionNoticeProvider.notifier).state = null;
    try {
      await ref.read(pushTokenLifecycleProvider).removeBeforeLogout();
    } catch (_) {
      // Token cleanup failure must not keep the user signed in locally.
    }
    await ref.read(tokenStorageProvider).clearToken();
    await _clearMemberDeputyArtifacts();
    await _clearSessionMetadata();
    ref.invalidate(selectedCharacterKeyProvider);
    ref.invalidate(selectedCharacterNameProvider);
    ref.invalidate(selectedCharacterDetailProvider);
    state = const AsyncData<Session?>(null);
    _primarySession = null;
  }

  void _registerPushTokenWithoutBlocking() {
    try {
      unawaited(
        ref.read(pushTokenLifecycleProvider).registerAfterAuthentication(),
      );
    } catch (_) {
      // Firebase can be unavailable on unsupported test/runtime platforms.
    }
  }

  Future<void> deleteAccount({required String password}) async {
    await ref.read(authRepositoryProvider).deleteMe(password: password);
    await ref.read(tokenStorageProvider).clearToken();
    await _clearMemberDeputyArtifacts();
    await _clearSessionMetadata();
    ref.invalidate(selectedCharacterKeyProvider);
    ref.invalidate(selectedCharacterNameProvider);
    ref.invalidate(selectedCharacterDetailProvider);
    state = const AsyncData<Session?>(null);
    _primarySession = null;
  }

  Future<UserProfile> updateProfile(ProfileUpdateRequest request) async {
    final currentSession = state.value;
    await ref.read(authRepositoryProvider).updateMe(request);
    final profile = await ref.read(authRepositoryProvider).fetchMe();
    if (currentSession != null) {
      final updatedSession = currentSession.copyWith(
        userId: profile.id,
        nickname: profile.nickname,
        role: profile.role,
      );
      if (!currentSession.isMemberDeputy) _primarySession = updatedSession;
      state = AsyncData<Session?>(updatedSession);
    }
    return profile;
  }

  void updateCurrentRole(UserRole role) {
    final currentSession = state.value;
    if (currentSession == null) return;
    final updatedSession = currentSession.copyWith(role: role);
    if (!currentSession.isMemberDeputy) _primarySession = updatedSession;
    state = AsyncData<Session?>(updatedSession);
  }

  Future<Session?> _readSessionMetadata() async {
    try {
      return await ref.read(sessionMetadataStorageProvider).read();
    } catch (_) {
      return null;
    }
  }

  Future<Session?> _readMemberDeputyMetadata() async {
    try {
      return await ref
          .read(memberDeputySessionMetadataStorageProvider)
          .readMemberDeputy();
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeSessionMetadata(Session session) async {
    try {
      await ref
          .read(sessionMetadataStorageProvider)
          .write(session, persist: _persistSessionMetadata);
    } catch (_) {
      // Metadata is a restore hint. The access token remains the source of
      // truth when secure storage is temporarily unavailable.
    }
  }

  Future<void> _clearSessionMetadata() async {
    try {
      await ref.read(sessionMetadataStorageProvider).clear();
    } catch (_) {
      // Logout must still clear the access token if metadata cleanup fails.
    }
  }

  Future<void> _writeMemberDeputyMetadata(Session session) async {
    try {
      await ref
          .read(memberDeputySessionMetadataStorageProvider)
          .writeMemberDeputy(session, persist: _persistSessionMetadata);
    } catch (_) {
      // The delegated token remains the source of truth when metadata cannot
      // be written temporarily.
    }
  }

  Future<void> _clearMemberDeputyMetadata() async {
    try {
      await ref
          .read(memberDeputySessionMetadataStorageProvider)
          .clearMemberDeputy();
    } catch (_) {
      // Session cleanup must still continue when metadata is unavailable.
    }
  }

  Future<void> _clearMemberDeputyArtifacts() async {
    final tokenStorage = ref.read(tokenStorageProvider);
    if (tokenStorage case final SessionTokenSlots slots) {
      await slots.clearMemberDeputyToken();
    }
    await _clearMemberDeputyMetadata();
  }

  Future<String?> _readPrimaryToken(TokenStorage storage) {
    if (storage case final SessionTokenSlots slots) {
      return slots.readPrimaryToken();
    }
    return storage.readToken();
  }

  Future<Session?> _restorePrimarySession() async {
    final tokenStorage = ref.read(tokenStorageProvider);
    final token = await _readPrimaryToken(tokenStorage);
    if (token == null || token.isEmpty) return null;
    final session = _sessionFromToken(
      token,
      metadata: await _readSessionMetadata(),
    );
    if (session != null) _primarySession = session;
    return session;
  }

  Future<void> _handleMemberDeputySessionExpired() async {
    await _clearMemberDeputyMetadata();
    final primary = _primarySession ?? await _restorePrimarySession();
    state = AsyncData<Session?>(primary);
    ref.read(memberDeputySessionNoticeProvider.notifier).state =
        '부주 권한이 해제되었거나 세션이 만료되었습니다.';
  }

  Future<void> _handlePrimarySessionExpired() async {
    await _clearSessionMetadata();
    await _clearMemberDeputyMetadata();
    _primarySession = null;
    ref.invalidate(selectedCharacterKeyProvider);
    ref.invalidate(selectedCharacterNameProvider);
    ref.invalidate(selectedCharacterDetailProvider);
    ref.read(memberDeputySessionNoticeProvider.notifier).state = null;
    state = const AsyncData<Session?>(null);
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, Session?>(
  AuthController.new,
);

final memberDeputySessionNoticeProvider = StateProvider<String?>((ref) => null);

/// The active session's data scope (see [Session.dataScopeKey]). Watch it in
/// data providers that must refetch when a member enters, switches or exits
/// member-deputy mode.
final sessionDataScopeProvider = Provider<String?>(
  (ref) => ref.watch(
    authControllerProvider.select((value) => value.value?.dataScopeKey),
  ),
);
