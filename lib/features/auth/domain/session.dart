import 'user_role.dart';
import '../../deputy/domain/deputy_character.dart';

enum SessionPrincipalType {
  user('USER'),
  deputy('DEPUTY'),
  memberDeputy('MEMBER_DEPUTY');

  const SessionPrincipalType(this.apiValue);

  final String apiValue;

  factory SessionPrincipalType.fromApi(String? value) {
    final normalized = value?.trim().toUpperCase();
    return values.firstWhere(
      (type) => type.apiValue == normalized,
      orElse: () => SessionPrincipalType.user,
    );
  }
}

class Session {
  const Session({
    required this.accessToken,
    required this.userId,
    required this.username,
    required this.nickname,
    required this.role,
    this.principalType = SessionPrincipalType.user,
    this.deputyId,
    this.guildId,
    this.activeCharacter,
    this.permissions = const <String>[],
    this.ownerUserId,
    this.ownerUsername,
    this.ownerNickname,
    this.deputyUserId,
    this.deputyUsername,
    this.deputyNickname,
  });

  final String accessToken;
  final int userId;
  final String username;
  final String nickname;
  final UserRole role;
  final SessionPrincipalType principalType;
  final int? deputyId;
  final int? guildId;
  final DeputyCharacter? activeCharacter;
  final List<String> permissions;
  final int? ownerUserId;
  final String? ownerUsername;
  final String? ownerNickname;
  final int? deputyUserId;
  final String? deputyUsername;
  final String? deputyNickname;

  bool get isDeputy => principalType == SessionPrincipalType.deputy;

  bool get isMemberDeputy => principalType == SessionPrincipalType.memberDeputy;

  bool get isDelegated => isDeputy || isMemberDeputy;

  int? get effectiveUserId =>
      isDelegated ? activeCharacter?.ownerUserId : userId;

  String? get activeCharacterKey => activeCharacter?.characterKey;

  /// Whose data this session acts on. Changes when switching between the
  /// member's own session and a member-deputy target, so data providers
  /// that watch it refetch for the new identity.
  String get dataScopeKey => isDelegated
      ? '${principalType.apiValue}:$userId:'
            '${effectiveUserId ?? ownerUserId}:$activeCharacterKey'
      : '${principalType.apiValue}:$userId';

  int get actualUserId => deputyUserId ?? userId;

  String get actualUsername => deputyUsername ?? username;

  String get actualNickname => deputyNickname ?? nickname;

  bool hasPermission(String permission) {
    if (!isDelegated || permissions.isEmpty) return true;
    final normalized = permission.trim().toUpperCase();
    return permissions.any((item) => item.trim().toUpperCase() == normalized);
  }

  Session copyWith({
    int? userId,
    String? username,
    String? nickname,
    UserRole? role,
    SessionPrincipalType? principalType,
    int? deputyId,
    int? guildId,
    DeputyCharacter? activeCharacter,
    bool clearActiveCharacter = false,
    List<String>? permissions,
    int? ownerUserId,
    String? ownerUsername,
    String? ownerNickname,
    int? deputyUserId,
    String? deputyUsername,
    String? deputyNickname,
  }) {
    return Session(
      accessToken: accessToken,
      userId: userId ?? this.userId,
      username: username ?? this.username,
      nickname: nickname ?? this.nickname,
      role: role ?? this.role,
      principalType: principalType ?? this.principalType,
      deputyId: deputyId ?? this.deputyId,
      guildId: guildId ?? this.guildId,
      activeCharacter: clearActiveCharacter
          ? null
          : activeCharacter ?? this.activeCharacter,
      permissions: permissions ?? this.permissions,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      ownerUsername: ownerUsername ?? this.ownerUsername,
      ownerNickname: ownerNickname ?? this.ownerNickname,
      deputyUserId: deputyUserId ?? this.deputyUserId,
      deputyUsername: deputyUsername ?? this.deputyUsername,
      deputyNickname: deputyNickname ?? this.deputyNickname,
    );
  }
}
