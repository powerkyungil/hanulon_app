import '../../features/auth/domain/user_role.dart';

abstract final class RoleGuard {
  static bool isStaff(UserRole role) {
    return role == UserRole.master || role == UserRole.admin;
  }

  static bool isDeputy(UserRole role) => role == UserRole.deputy;

  static bool isMaster(UserRole role) => role == UserRole.master;

  static bool canManageOperations(UserRole role) => isStaff(role);

  static bool canOperateSchedules(UserRole role) {
    return role == UserRole.master ||
        role == UserRole.admin ||
        role == UserRole.member;
  }

  static bool canViewSchedules(UserRole role) {
    return canOperateSchedules(role) || isDeputy(role);
  }

  static bool canParticipateSchedules(UserRole role) {
    return canViewSchedules(role);
  }

  static bool canManageMemberRoles(UserRole role) => role == UserRole.master;

  static bool canTransferGuildMaster(UserRole role) => role == UserRole.master;

  static bool canResetMemberPassword(UserRole role) => isStaff(role);

  static bool canManageGuildSettings(UserRole role) => role == UserRole.master;

  /// 길던 요일·시각 설정은 길드장과 부길드장(운영진)만 할 수 있다.
  static bool canManageGuildDungeon(UserRole role) => isStaff(role);

  /// 침공 서버 추가·이름 변경·삭제는 길드장과 부길드장만 할 수 있다. 조회는 모두 가능하다.
  static bool canManageInvasionServers(UserRole role) => isStaff(role);

  static bool canManageNotices(UserRole role) => isStaff(role);

  static bool canManageCollections(UserRole role) => isStaff(role);

  static bool canManageContentGroups(UserRole role) => isStaff(role);

  static bool canManageSiege(UserRole role) => isStaff(role);

  static bool canManageSupport(UserRole role) => isStaff(role);

  static bool canUseSupport(UserRole role) {
    return role == UserRole.master ||
        role == UserRole.admin ||
        role == UserRole.member ||
        role == UserRole.deputy;
  }

  static bool canManageDeputyAccounts(UserRole role) => isStaff(role);

  static bool canManageMemberDelegations(UserRole role) =>
      role == UserRole.member;

  static bool canEditCollectionStatus({
    required UserRole role,
    required int currentUserId,
    required int targetUserId,
  }) {
    return role == UserRole.master || currentUserId == targetUserId;
  }

  static bool canRemoveMember(UserRole role) => role == UserRole.master;
}
