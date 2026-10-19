import '../../auth/domain/session.dart';
import '../../deputy/domain/deputy_character.dart';

class MemberDelegation {
  const MemberDelegation({
    required this.id,
    required this.guildId,
    required this.ownerUserId,
    required this.ownerUsername,
    required this.ownerNickname,
    required this.deputyUserId,
    required this.deputyUsername,
    required this.deputyNickname,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
    required this.revokedAt,
  });

  final int id;
  final int guildId;
  final int ownerUserId;
  final String ownerUsername;
  final String ownerNickname;
  final int deputyUserId;
  final String deputyUsername;
  final String deputyNickname;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? revokedAt;

  factory MemberDelegation.fromJson(Map<String, dynamic> json) {
    final revokedAt = _date(json['revokedAt'] ?? json['revoked_at']);
    final activeValue = json['isActive'] ?? json['is_active'];
    return MemberDelegation(
      id: _int(json['id']),
      guildId: _int(json['guildId'] ?? json['guild_id']),
      ownerUserId: _int(json['ownerUserId'] ?? json['owner_user_id']),
      ownerUsername: _string(json['ownerUsername'] ?? json['owner_username']),
      ownerNickname: _string(json['ownerNickname'] ?? json['owner_nickname']),
      deputyUserId: _int(json['deputyUserId'] ?? json['deputy_user_id']),
      deputyUsername: _string(
        json['deputyUsername'] ?? json['deputy_username'],
      ),
      deputyNickname: _string(
        json['deputyNickname'] ?? json['deputy_nickname'],
      ),
      isActive: activeValue == null
          ? revokedAt == null
          : _bool(activeValue) && revokedAt == null,
      createdAt: _date(json['createdAt'] ?? json['created_at']),
      updatedAt: _date(json['updatedAt'] ?? json['updated_at']),
      revokedAt: revokedAt,
    );
  }
}

class MemberDelegationLists {
  const MemberDelegationLists({required this.owned, required this.received});

  final List<MemberDelegation> owned;
  final List<MemberDelegation> received;

  const MemberDelegationLists.empty()
    : owned = const <MemberDelegation>[],
      received = const <MemberDelegation>[];

  factory MemberDelegationLists.fromJson(Map<String, dynamic> json) {
    return MemberDelegationLists(
      owned: _activeList(json['owned']),
      received: _activeList(json['received']),
    );
  }

  static List<MemberDelegation> _activeList(Object? value) {
    return _list(value).where((delegation) => delegation.isActive).toList();
  }

  static List<MemberDelegation> _list(Object? value) {
    if (value is! List<dynamic>) return const <MemberDelegation>[];
    return value
        .whereType<Map<String, dynamic>>()
        .map(MemberDelegation.fromJson)
        .toList();
  }
}

class MemberDelegationTarget {
  const MemberDelegationTarget({
    required this.ownerUserId,
    required this.ownerNickname,
    required this.characters,
  });

  final int ownerUserId;
  final String ownerNickname;
  final List<DeputyCharacter> characters;

  factory MemberDelegationTarget.fromJson(Map<String, dynamic> json) {
    final ownerUserId = _int(json['ownerUserId'] ?? json['owner_user_id']);
    final ownerNickname = _string(
      json['ownerNickname'] ?? json['owner_nickname'],
    );
    final rawCharacters = json['characters'];
    final characters = rawCharacters is List<dynamic>
        ? rawCharacters.whereType<Map<String, dynamic>>().map((character) {
            return DeputyCharacter.fromJson(<String, dynamic>{
              ...character,
              'ownerUserId':
                  character['ownerUserId'] ??
                  character['owner_user_id'] ??
                  ownerUserId,
              'ownerNickname':
                  character['ownerNickname'] ??
                  character['owner_nickname'] ??
                  ownerNickname,
            });
          }).toList()
        : const <DeputyCharacter>[];
    return MemberDelegationTarget(
      ownerUserId: ownerUserId,
      ownerNickname: ownerNickname,
      characters: characters,
    );
  }

  static List<MemberDelegationTarget> listFromResponse(Object? response) {
    final payload =
        response is Map<String, dynamic> && response.containsKey('data')
        ? response['data']
        : response;
    if (payload is! List<dynamic>) {
      throw const FormatException('부주 대상 목록 응답 형식이 올바르지 않습니다.');
    }
    return payload
        .whereType<Map<String, dynamic>>()
        .map(MemberDelegationTarget.fromJson)
        .toList();
  }
}

class MemberDelegationSession {
  const MemberDelegationSession({
    required this.token,
    required this.guildId,
    required this.ownerUserId,
    required this.ownerUsername,
    required this.ownerNickname,
    required this.deputyUserId,
    required this.deputyUsername,
    required this.deputyNickname,
    required this.activeCharacter,
    required this.principalType,
  });

  final String token;
  final int guildId;
  final int ownerUserId;
  final String ownerUsername;
  final String ownerNickname;
  final int deputyUserId;
  final String deputyUsername;
  final String deputyNickname;
  final DeputyCharacter? activeCharacter;
  final SessionPrincipalType principalType;

  factory MemberDelegationSession.fromJson(Map<String, dynamic> json) {
    final character = json['activeCharacter'] ?? json['active_character'];
    return MemberDelegationSession(
      token: _requiredString(json['token'], 'token'),
      guildId: _int(json['guildId'] ?? json['guild_id']),
      ownerUserId: _int(json['ownerUserId'] ?? json['owner_user_id']),
      ownerUsername: _string(json['ownerUsername'] ?? json['owner_username']),
      ownerNickname: _string(json['ownerNickname'] ?? json['owner_nickname']),
      deputyUserId: _int(json['deputyUserId'] ?? json['deputy_user_id']),
      deputyUsername: _string(
        json['deputyUsername'] ?? json['deputy_username'],
      ),
      deputyNickname: _string(
        json['deputyNickname'] ?? json['deputy_nickname'],
      ),
      activeCharacter: character is Map<String, dynamic>
          ? DeputyCharacter.fromJson(character)
          : null,
      principalType: SessionPrincipalType.fromApi(
        (json['principalType'] ?? json['principal_type'])?.toString() ??
            'MEMBER_DEPUTY',
      ),
    );
  }

  static String _requiredString(Object? value, String key) {
    final string = value?.toString().trim() ?? '';
    if (string.isNotEmpty) return string;
    throw FormatException('$key 필드가 없습니다.');
  }
}

String _string(Object? value) => value?.toString().trim() ?? '';

int _int(Object? value) {
  if (value is int) return value;
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

bool _bool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  return value?.toString().trim().toLowerCase() == 'true';
}

DateTime? _date(Object? value) {
  final raw = value?.toString().trim() ?? '';
  return raw.isEmpty ? null : DateTime.tryParse(raw);
}
