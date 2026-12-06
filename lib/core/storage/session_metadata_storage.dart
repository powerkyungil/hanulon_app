import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../features/auth/domain/session.dart';
import '../../features/auth/domain/user_role.dart';
import '../../features/deputy/domain/deputy_character.dart';

abstract interface class SessionMetadataStorage {
  Future<Session?> read();

  Future<void> write(Session session, {required bool persist});

  Future<void> clear();
}

abstract interface class MemberDeputySessionMetadataStorage {
  Future<Session?> readMemberDeputy();

  Future<void> writeMemberDeputy(Session session, {required bool persist});

  Future<void> clearMemberDeputy();
}

class SecureSessionMetadataStorage
    implements SessionMetadataStorage, MemberDeputySessionMetadataStorage {
  SecureSessionMetadataStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'auth_session_metadata';
  static const _memberDeputyKey = 'member_deputy_session_metadata';

  final FlutterSecureStorage _storage;

  @override
  Future<Session?> read() async {
    return _readKey(_key);
  }

  @override
  Future<Session?> readMemberDeputy() async {
    return _readKey(_memberDeputyKey);
  }

  Future<Session?> _readKey(String key) async {
    final raw = await _storage.read(key: key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final principalType = SessionPrincipalType.fromApi(
        json['principalType']?.toString(),
      );
      final character = json['activeCharacter'];
      return Session(
        accessToken: '',
        userId: _int(json['userId']),
        username: json['username']?.toString() ?? '',
        nickname: json['nickname']?.toString() ?? '',
        role: UserRole.fromApi(json['role']?.toString()),
        principalType: principalType,
        deputyId: _nullableInt(json['deputyId']),
        guildId: _nullableInt(json['guildId']),
        activeCharacter: character is Map<String, dynamic>
            ? DeputyCharacter.fromJson(character)
            : null,
        permissions: _strings(json['permissions']),
        ownerUserId: _nullableInt(json['ownerUserId']),
        ownerUsername: _nullableString(json['ownerUsername']),
        ownerNickname: _nullableString(json['ownerNickname']),
        deputyUserId: _nullableInt(json['deputyUserId']),
        deputyUsername: _nullableString(json['deputyUsername']),
        deputyNickname: _nullableString(json['deputyNickname']),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(Session session, {required bool persist}) async {
    return _writeKey(_key, session, persist: persist);
  }

  @override
  Future<void> writeMemberDeputy(
    Session session, {
    required bool persist,
  }) async {
    return _writeKey(_memberDeputyKey, session, persist: persist);
  }

  Future<void> _writeKey(
    String key,
    Session session, {
    required bool persist,
  }) async {
    if (!persist) {
      await _storage.delete(key: key);
      return;
    }
    await _storage.write(
      key: key,
      value: jsonEncode(<String, dynamic>{
        'principalType': session.principalType.apiValue,
        'userId': session.userId,
        'username': session.username,
        'nickname': session.nickname,
        'role': session.role.apiValue,
        'deputyId': session.deputyId,
        'guildId': session.guildId,
        'activeCharacter': session.activeCharacter?.toJson(),
        'permissions': session.permissions,
        'ownerUserId': session.ownerUserId,
        'ownerUsername': session.ownerUsername,
        'ownerNickname': session.ownerNickname,
        'deputyUserId': session.deputyUserId,
        'deputyUsername': session.deputyUsername,
        'deputyNickname': session.deputyNickname,
      }),
    );
  }

  @override
  Future<void> clear() => _storage.delete(key: _key);

  @override
  Future<void> clearMemberDeputy() => _storage.delete(key: _memberDeputyKey);

  static List<String> _strings(Object? value) {
    if (value is! List<dynamic>) return const <String>[];
    return value.map((item) => item.toString()).toList();
  }

  static int _int(Object? value) => _nullableInt(value) ?? 0;

  static String? _nullableString(Object? value) {
    final string = value?.toString().trim() ?? '';
    return string.isEmpty ? null : string;
  }

  static int? _nullableInt(Object? value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '');
  }
}

final sessionMetadataStorageProvider = Provider<SessionMetadataStorage>((ref) {
  return SecureSessionMetadataStorage();
});

final memberDeputySessionMetadataStorageProvider =
    Provider<MemberDeputySessionMetadataStorage>((ref) {
      return SecureSessionMetadataStorage();
    });
