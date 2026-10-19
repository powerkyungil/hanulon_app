import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_palette.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/permissions/role_guard.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/session.dart';
import '../../auth/domain/user_role.dart';
import '../../boss_vote/application/boss_vote_controller.dart';
import '../../deputy/domain/deputy_character.dart';
import '../../content_groups/application/content_group_controller.dart';
import '../../members/application/members_controller.dart';
import '../../members/domain/guild_member.dart';
import '../../schedule/application/schedule_controller.dart';
import '../../support/application/support_controller.dart';
import '../application/member_delegation_controller.dart';
import '../domain/member_delegation.dart';
import '../../../core/widgets/app_bottom_sheet.dart';

class MemberDelegationsScreen extends ConsumerStatefulWidget {
  const MemberDelegationsScreen({super.key});

  @override
  ConsumerState<MemberDelegationsScreen> createState() =>
      _MemberDelegationsScreenState();
}

class _MemberDelegationsScreenState
    extends ConsumerState<MemberDelegationsScreen> {
  bool _isAdding = false;
  bool _isSwitchingSession = false;
  final Set<int> _busyOwnerIds = <int>{};
  final Set<int> _busyDeputyIds = <int>{};
  CancelToken? _sessionCancelToken;
  int _sessionRequestRevision = 0;

  @override
  void dispose() {
    _sessionRequestRevision++;
    _sessionCancelToken?.cancel('회원 부주 화면을 닫았습니다.');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider).value;
    if (session == null ||
        session.isDelegated ||
        !RoleGuard.canManageMemberDelegations(session.role)) {
      return Scaffold(
        appBar: AppBar(title: const Text('회원 부주 관리')),
        body: ErrorView(
          title: '접근할 수 없어요',
          message: '회원 부주 관리는 일반 회원 계정에서만 사용할 수 있습니다.',
          actionLabel: '홈으로 이동',
          onAction: () => context.go('/home'),
        ),
      );
    }

    final state = ref.watch(memberDelegationsControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('회원 부주 관리')),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(
          message: _messageFor(error),
          onRetry: () => ref.invalidate(memberDelegationsControllerProvider),
        ),
        data: (lists) => _buildBody(lists, session),
      ),
    );
  }

  Widget _buildBody(MemberDelegationLists lists, Session session) {
    return RefreshIndicator(
      onRefresh: () =>
          ref.read(memberDelegationsControllerProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          AppSpacing.space2,
          AppSpacing.screenHorizontal,
          AppSpacing.floatingNavigationClearance,
        ),
        children: <Widget>[
          AppCard(
            emphasized: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('회원 부주를 안전하게 관리하세요', style: AppTextStyles.sectionTitle),
                const SizedBox(height: AppSpacing.space2),
                Text(
                  '부주로 접속해도 내 기본 회원 세션과 토큰은 그대로 보관됩니다. 활동 대상과 실제 활동 회원은 화면과 기록에서 구분됩니다.',
                  style: AppTextStyles.body.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.space4),
                AppButton(
                  label: '부주 추가',
                  icon: Icons.person_add_alt_1_rounded,
                  onPressed: _isAdding
                      ? null
                      : () => _addDeputy(lists, session),
                  isBusy: _isAdding,
                  expand: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.space6),
          _SectionTitle(title: '내가 지정한 부주', count: lists.owned.length),
          const SizedBox(height: AppSpacing.space3),
          if (lists.owned.isEmpty)
            const _InlineEmpty(
              message: '아직 지정한 부주가 없습니다.',
              icon: Icons.person_add_disabled_outlined,
            )
          else
            ...lists.owned.map(_ownedCard),
          const SizedBox(height: AppSpacing.space6),
          _SectionTitle(title: '나에게 지정된 부주', count: lists.received.length),
          const SizedBox(height: AppSpacing.space3),
          if (lists.received.isEmpty)
            const _InlineEmpty(
              message: '받은 부주가 없습니다.',
              icon: Icons.switch_account_outlined,
            )
          else
            ...lists.received.map(_receivedCard),
        ],
      ),
    );
  }

  Widget _ownedCard(MemberDelegation delegation) {
    final busy = _busyDeputyIds.contains(delegation.deputyUserId);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.space3),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                _PersonIcon(icon: Icons.person_outline_rounded),
                const SizedBox(width: AppSpacing.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        delegation.deputyNickname,
                        style: AppTextStyles.cardTitle,
                      ),
                    ],
                  ),
                ),
                AppButton(
                  label: '해제',
                  variant: AppButtonVariant.destructive,
                  onPressed: busy ? null : () => _revokeDeputy(delegation),
                  isBusy: busy,
                ),
              ],
            ),
            if (delegation.createdAt != null) ...<Widget>[
              const SizedBox(height: AppSpacing.space3),
              Text(
                '등록일 ${_formatDate(delegation.createdAt!)}',
                style: AppTextStyles.caption.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _receivedCard(MemberDelegation delegation) {
    final busy =
        _isSwitchingSession || _busyOwnerIds.contains(delegation.ownerUserId);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.space3),
      child: AppCard(
        child: Row(
          children: <Widget>[
            _PersonIcon(icon: Icons.switch_account_outlined),
            const SizedBox(width: AppSpacing.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    delegation.ownerNickname,
                    style: AppTextStyles.cardTitle,
                  ),
                ],
              ),
            ),
            AppButton(
              label: '부주로 접속',
              variant: AppButtonVariant.secondary,
              onPressed: busy ? null : () => _startSession(delegation),
              isBusy: busy,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addDeputy(MemberDelegationLists lists, Session session) async {
    if (_isAdding) return;
    setState(() => _isAdding = true);
    try {
      final selected = await _showMemberPicker(
        session,
        excludedIds: lists.owned.map((item) => item.deputyUserId).toSet(),
      );
      if (selected == null || !mounted) return;
      await ref
          .read(memberDelegationsControllerProvider.notifier)
          .addDeputy(selected.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${selected.nickname}님을 부주로 등록했습니다.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_messageFor(error))));
    } finally {
      if (mounted) setState(() => _isAdding = false);
    }
  }

  Future<GuildMember?> _showMemberPicker(
    Session session, {
    required Set<int> excludedIds,
  }) async {
    final members = await ref.read(membersControllerProvider.future);
    final candidates = members
        .where(
          (member) =>
              member.isActive &&
              member.role == UserRole.member &&
              member.id != session.userId &&
              !excludedIds.contains(member.id),
        )
        .toList();
    if (!mounted) return null;
    return showAppBottomSheet<GuildMember>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        if (candidates.isEmpty) {
          return const SizedBox(
            height: 260,
            child: EmptyView(
              title: '등록할 회원이 없어요',
              message: '같은 길드의 활성 MEMBER만 부주로 등록할 수 있습니다.',
              icon: Icons.group_off_outlined,
            ),
          );
        }
        return FractionallySizedBox(
          heightFactor: .82,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  0,
                  AppSpacing.screenHorizontal,
                  AppSpacing.space2,
                ),
                child: Text('부주로 등록할 회원', style: AppTextStyles.sectionTitle),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screenHorizontal,
                  0,
                  AppSpacing.screenHorizontal,
                  AppSpacing.space4,
                ),
                child: Text(
                  '본인과 운영진, 비활성 회원은 선택 대상에서 제외됩니다.',
                  style: AppTextStyles.label,
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    0,
                    AppSpacing.screenHorizontal,
                    AppSpacing.space6,
                  ),
                  itemCount: candidates.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.space2),
                  itemBuilder: (_, index) {
                    final member = candidates[index];
                    return AppCard(
                      onTap: () => Navigator.of(sheetContext).pop(member),
                      child: Row(
                        children: <Widget>[
                          _PersonIcon(icon: Icons.person_outline_rounded),
                          const SizedBox(width: AppSpacing.space3),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  member.nickname,
                                  style: AppTextStyles.cardTitle,
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _revokeDeputy(MemberDelegation delegation) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '부주를 해제할까요?',
      message:
          '${delegation.deputyNickname}님의 부주 권한을 해제합니다. 이미 발급된 부주 세션도 다음 요청부터 사용할 수 없게 됩니다.',
      confirmLabel: '해제',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyDeputyIds.add(delegation.deputyUserId));
    try {
      final outcome = await ref
          .read(memberDelegationsControllerProvider.notifier)
          .revokeDeputy(delegation.deputyUserId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            outcome == MemberDelegationRevokeOutcome.revoked
                ? '부주 권한을 해제했습니다.'
                : '이미 해제된 부주 관계라 목록을 최신 상태로 갱신했습니다.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_messageFor(error))));
      }
    } finally {
      if (mounted) {
        setState(() => _busyDeputyIds.remove(delegation.deputyUserId));
      }
    }
  }

  Future<void> _startSession(MemberDelegation delegation) async {
    if (_isSwitchingSession || _busyOwnerIds.contains(delegation.ownerUserId)) {
      return;
    }
    final revision = ++_sessionRequestRevision;
    final cancelToken = CancelToken();
    _sessionCancelToken = cancelToken;
    setState(() => _isSwitchingSession = true);
    setState(() => _busyOwnerIds.add(delegation.ownerUserId));
    try {
      final character = await _showCharacterPicker(delegation, cancelToken);
      if (character == null ||
          !mounted ||
          revision != _sessionRequestRevision) {
        return;
      }
      final response = await ref
          .read(memberDelegationsControllerProvider.notifier)
          .createSession(
            ownerUserId: delegation.ownerUserId,
            characterKey: character.characterKey,
            cancelToken: cancelToken,
          );
      if (!mounted || revision != _sessionRequestRevision) return;
      await ref
          .read(authControllerProvider.notifier)
          .startMemberDeputySession(response, selectedCharacter: character);
      ref.invalidate(scheduleControllerProvider);
      ref.invalidate(bossVoteControllerProvider);
      ref.invalidate(supportOverviewProvider);
      ref.invalidate(contentGroupOverviewProvider);
      if (mounted) context.go('/home');
    } catch (error) {
      if (mounted &&
          revision == _sessionRequestRevision &&
          !cancelToken.isCancelled) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_messageFor(error))));
      }
    } finally {
      if (mounted && revision == _sessionRequestRevision) {
        setState(() {
          _busyOwnerIds.remove(delegation.ownerUserId);
          _isSwitchingSession = false;
        });
      }
      if (identical(_sessionCancelToken, cancelToken)) {
        _sessionCancelToken = null;
      }
    }
  }

  Future<DeputyCharacter?> _showCharacterPicker(
    MemberDelegation delegation,
    CancelToken cancelToken,
  ) async {
    final targets = await ref
        .read(memberDelegationsControllerProvider.notifier)
        .fetchTargets(cancelToken: cancelToken);
    final target = targets.where(
      (item) => item.ownerUserId == delegation.ownerUserId,
    );
    if (target.isEmpty || target.first.characters.isEmpty) {
      throw const FormatException('선택할 수 있는 대상 캐릭터가 없습니다. 목록을 새로고침해 주세요.');
    }
    if (!mounted) return null;
    return showAppBottomSheet<DeputyCharacter>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => _CharacterPickerSheet(
        ownerNickname: delegation.ownerNickname,
        targets: target.first.characters,
        onSelected: (character) =>
            Navigator.of(sheetContext).pop<DeputyCharacter>(character),
      ),
    );
  }

  String _messageFor(Object error) {
    if (error is ApiException) {
      return switch (error.code) {
        'MEMBER_DELEGATION_MEMBER_ONLY' => '일반 MEMBER만 회원 부주를 사용할 수 있습니다.',
        'MEMBER_DELEGATION_SELF_FORBIDDEN' => '본인을 부주로 등록할 수 없습니다.',
        'MEMBER_DELEGATION_EXISTS' => '이미 등록된 부주입니다.',
        'MEMBER_DELEGATION_NOT_FOUND' => '부주 관계를 찾을 수 없습니다.',
        'MEMBER_DELEGATION_FORBIDDEN' => '이 부주 관계를 관리할 권한이 없습니다.',
        'MEMBER_DELEGATION_CHARACTER_NOT_FOUND' => '선택한 캐릭터를 사용할 수 없습니다.',
        'MEMBER_DELEGATION_SESSION_FORBIDDEN' => '부주 세션을 시작할 권한이 없습니다.',
        _ when error.type == ApiErrorType.unauthorized => '로그인이 만료되었습니다.',
        _ => error.message,
      };
    }
    if (error is FormatException) return error.message;
    return '회원 부주 요청을 처리하지 못했습니다. 잠시 후 다시 시도해 주세요.';
  }

  String _formatDate(DateTime value) {
    return DateFormat('yyyy.MM.dd').format(value.toLocal());
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(title, style: AppTextStyles.sectionTitle),
        const SizedBox(width: AppSpacing.space2),
        Text('$count명', style: AppTextStyles.label),
      ],
    );
  }
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({required this.message, required this.icon});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: <Widget>[
          Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.space3),
          Text(message, style: AppTextStyles.body),
        ],
      ),
    );
  }
}

class _PersonIcon extends StatelessWidget {
  const _PersonIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.primarySoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space3),
        child: Icon(icon, color: context.appPalette.primaryText),
      ),
    );
  }
}

class _CharacterPickerSheet extends StatelessWidget {
  const _CharacterPickerSheet({
    required this.ownerNickname,
    required this.targets,
    required this.onSelected,
  });

  final String ownerNickname;
  final List<DeputyCharacter> targets;
  final ValueChanged<DeputyCharacter> onSelected;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      heightFactor: .76,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              0,
              AppSpacing.screenHorizontal,
              AppSpacing.space2,
            ),
            child: Text(
              '$ownerNickname님의 캐릭터',
              style: AppTextStyles.sectionTitle,
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              0,
              AppSpacing.screenHorizontal,
              AppSpacing.space4,
            ),
            child: Text(
              '부주 세션에서 활동할 대상 캐릭터를 선택해 주세요. 기본값은 본캐입니다.',
              style: AppTextStyles.label,
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                0,
                AppSpacing.screenHorizontal,
                AppSpacing.space6,
              ),
              itemCount: targets.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: AppSpacing.space2),
              itemBuilder: (context, index) {
                final target = targets[index];
                return AppCard(
                  onTap: () => onSelected(target),
                  child: Row(
                    children: <Widget>[
                      _PersonIcon(
                        icon: target.isAlternate
                            ? Icons.person_add_alt_1_outlined
                            : Icons.person_outline_rounded,
                      ),
                      const SizedBox(width: AppSpacing.space3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              target.displayName,
                              style: AppTextStyles.cardTitle,
                            ),
                            const SizedBox(height: AppSpacing.space1),
                            Text(
                              '${target.ownerNickname} · ${target.typeLabel}${target.mainClass.isEmpty ? '' : ' · ${target.mainClass}'}',
                              style: AppTextStyles.caption,
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
