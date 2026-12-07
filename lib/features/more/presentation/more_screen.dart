import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radii.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_palette.dart';
import '../../../app/theme/theme_controller.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/privacy_policy_button.dart';
import '../../../core/widgets/status_tag.dart';
import '../../../core/permissions/role_guard.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/user_role.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  static const _operations = <_MenuItem>[
    _MenuItem(Icons.campaign_outlined, '공지', route: '/notices'),
    _MenuItem(
      Icons.volunteer_activism_outlined,
      '손지원',
      route: '/support',
      deputyAllowed: true,
      deputyPermission: 'SUPPORT_MATCHING',
    ),
    _MenuItem(Icons.inventory_2_outlined, '아이템 현황', route: '/collections'),
    _MenuItem(
      Icons.account_tree_outlined,
      '콘텐츠 참여',
      route: '/content-groups',
      deputyAllowed: true,
      deputyPermission: 'CONTENT_PARTICIPATION_READ',
    ),
    _MenuItem(Icons.diamond_outlined, '공성전', route: '/siege'),
  ];

  static const _guild = <_MenuItem>[
    _MenuItem(Icons.groups_outlined, '길드원', route: '/members'),
    _MenuItem(Icons.person_outline_rounded, '내 정보', route: '/profile'),
    _MenuItem(
      Icons.settings_outlined,
      '마스터 설정',
      route: '/settings',
      badge: '길드장',
      masterOnly: true,
    ),
    _MenuItem(
      Icons.event_repeat_rounded,
      '길던 일정',
      route: '/guild-dungeon',
      badge: '운영진',
      staffOnly: true,
    ),
    _MenuItem(
      Icons.badge_outlined,
      '부주 계정',
      route: '/deputy-accounts',
      badge: '운영진',
      staffOnly: true,
    ),
    _MenuItem(
      Icons.switch_account_outlined,
      '회원 부주 관리',
      route: '/member-delegations',
      memberOnly: true,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authControllerProvider).value;
    final nickname = session?.nickname.trim();
    final displayName = nickname == null || nickname.isEmpty ? '길드원' : nickname;
    final roleLabel = session?.role.label ?? '길드원';
    final isDelegated = session?.isDelegated == true;
    final isMemberDeputy = session?.isMemberDeputy == true;
    final scheme = Theme.of(context).colorScheme;
    final palette = context.appPalette;
    final guildItems = _guild
        .where(
          (item) =>
              (!item.masterOnly ||
                  RoleGuard.canManageGuildSettings(
                    session?.role ?? UserRole.unknown,
                  )) &&
              (!item.staffOnly ||
                  RoleGuard.canManageDeputyAccounts(
                    session?.role ?? UserRole.unknown,
                  )) &&
              (!item.memberOnly ||
                  RoleGuard.canManageMemberDelegations(
                    session?.role ?? UserRole.unknown,
                  )) &&
              !isDelegated,
        )
        .toList();
    final operationItems = _operations
        .where(
          (item) =>
              (!isDelegated || item.deputyAllowed) &&
              (session == null ||
                  item.deputyPermission == null ||
                  session.hasPermission(item.deputyPermission!)),
        )
        .toList();

    final openProfile = isMemberDeputy
        ? null
        : () => context.push(
            session?.isDeputy == true ? '/deputy/characters' : '/profile',
          );

    return Scaffold(
      appBar: AppBar(title: const Text('전체')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          AppSpacing.space2,
          AppSpacing.screenHorizontal,
          AppSpacing.floatingNavigationClearance,
        ),
        children: <Widget>[
          AppCard(
            key: const ValueKey<String>('more-profile-summary'),
            onTap: openProfile,
            child: Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 24,
                  backgroundColor: palette.primarySoft,
                  foregroundColor: palette.primaryText,
                  child: Text(
                    displayName.characters.first,
                    style: AppTextStyles.cardTitle.copyWith(
                      color: palette.primaryText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(displayName, style: AppTextStyles.cardTitle),
                      const SizedBox(height: AppSpacing.space1),
                      Text(
                        isMemberDeputy
                            ? '부주 모드 · ${session?.ownerNickname ?? '대상 회원'} · ${session?.activeCharacter?.displayName ?? '캐릭터 미선택'}'
                            : session?.isDeputy == true
                            ? '부주 계정 · ${session?.activeCharacter?.displayName ?? '캐릭터 미선택'}'
                            : roleLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.label.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (openProfile != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    semanticLabel: session?.isDeputy == true
                        ? '사용 캐릭터 변경'
                        : '내 정보 열기',
                    color: scheme.onSurfaceVariant,
                  ),
              ],
            ),
          ),
          if (operationItems.isNotEmpty) ...<Widget>[
            const _GroupTitle('길드 운영'),
            _MenuGroup(items: operationItems),
          ],
          const _GroupTitle('계정과 길드'),
          _MenuGroup(items: guildItems, footer: const _ThemeSelector()),
          const SizedBox(height: AppSpacing.space4),
          const Center(child: PrivacyPolicyButton()),
          Center(
            child: TextButton(
              onPressed: () => _logout(context, ref),
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSurfaceVariant,
              ),
              child: const Text('로그아웃'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '로그아웃할까요?',
      message: '다시 이용하려면 아이디와 비밀번호를 입력해야 합니다.',
      confirmLabel: '로그아웃',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;

    await ref.read(authControllerProvider.notifier).logout();
    if (context.mounted) context.go('/login');
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space1,
        AppSpacing.space6,
        0,
        AppSpacing.space2,
      ),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: AppTextStyles.label.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _MenuGroup extends StatelessWidget {
  const _MenuGroup({required this.items, this.footer});

  final List<_MenuItem> items;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.appPalette;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.space1),
      child: Column(
        children: <Widget>[
          for (final item in items)
            InkWell(
              onTap: () => context.push(item.route),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.space4,
                    vertical: AppSpacing.space2,
                  ),
                  child: Row(
                    children: <Widget>[
                      _MenuIcon(icon: item.icon),
                      const SizedBox(width: AppSpacing.space3),
                      Expanded(
                        child: Text(
                          item.title,
                          style: AppTextStyles.body.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (item.badge case final badge?) ...<Widget>[
                        StatusTag(
                          label: badge,
                          foregroundColor: scheme.onSurfaceVariant,
                          backgroundColor: palette.surfaceSubtle,
                        ),
                        const SizedBox(width: AppSpacing.space1),
                      ],
                      Icon(
                        Icons.chevron_right_rounded,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ?footer,
        ],
      ),
    );
  }
}

class _MenuIcon extends StatelessWidget {
  const _MenuIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppRadii.control - 2),
      ),
      child: SizedBox.square(
        dimension: 32,
        child: Icon(icon, size: 18, color: palette.primaryText),
      ),
    );
  }
}

class _ThemeSelector extends ConsumerWidget {
  const _ThemeSelector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected =
        ref.watch(themeControllerProvider).value ?? AppThemeVariant.iconPurple;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space4,
        AppSpacing.space1,
        AppSpacing.space2,
        AppSpacing.space1,
      ),
      child: Row(
        children: <Widget>[
          const _MenuIcon(icon: Icons.contrast_rounded),
          const SizedBox(width: AppSpacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '화면 테마',
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  selected.label,
                  style: AppTextStyles.caption.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          for (final variant in AppThemeVariant.values)
            _ThemeSwatch(
              variant: variant,
              selected: selected == variant,
              onTap: () => ref
                  .read(themeControllerProvider.notifier)
                  .setVariant(variant),
            ),
        ],
      ),
    );
  }
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.variant,
    required this.selected,
    required this.onTap,
  });

  final AppThemeVariant variant;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = switch (variant) {
      AppThemeVariant.iconPurple => AppColors.iconPurplePrimary,
      AppThemeVariant.sandGold => AppColors.sandPrimary,
      AppThemeVariant.darkBlue => AppColors.darkPrimarySoft,
    };
    final ringColor = selected
        ? Theme.of(context).colorScheme.onSurface
        : Colors.transparent;

    return Semantics(
      label: variant.label,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: Tooltip(
        message: variant.label,
        child: InkResponse(
          onTap: onTap,
          radius: 24,
          child: SizedBox.square(
            dimension: 44,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 32,
                height: 32,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ringColor, width: 2),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuItem {
  const _MenuItem(
    this.icon,
    this.title, {
    required this.route,
    this.badge,
    this.masterOnly = false,
    this.staffOnly = false,
    this.deputyAllowed = false,
    this.deputyPermission,
    this.memberOnly = false,
  });

  final IconData icon;
  final String title;
  final String route;
  final String? badge;
  final bool masterOnly;
  final bool staffOnly;
  final bool deputyAllowed;
  final String? deputyPermission;
  final bool memberOnly;
}
