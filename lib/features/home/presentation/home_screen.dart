import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_radii.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_palette.dart';
import '../../../core/permissions/deputy_permission.dart';
import '../../../core/permissions/role_guard.dart';
import '../../../core/time/seoul_datetime.dart';
import '../../../core/time/server_clock.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_hero_card.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/status_tag.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/session.dart';
import '../../auth/domain/user_role.dart';
import '../../boss_vote/application/boss_vote_controller.dart';
import '../../characters/application/character_target_controller.dart';
import '../../notice/application/notice_controller.dart';
import '../../notice/domain/notice_article.dart';
import '../../schedule/application/schedule_controller.dart';
import '../../schedule/domain/boss_schedule.dart';
import '../../schedule/domain/schedule_overview.dart';
import '../../schedule/presentation/schedule_formatting.dart';
import '../../settings/application/settings_controller.dart';
import '../../support/application/support_controller.dart';
import '../../support/domain/support_request.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authControllerProvider).value;
    final isDelegated = session?.isDelegated == true;
    final nickname = ref.watch(
      authControllerProvider.select(
        (state) => state.value?.nickname.trim() ?? '',
      ),
    );
    final guildName = isDelegated
        ? ''
        : ref.watch(
            settingsControllerProvider.select(
              (state) => state.value?.guildName.trim() ?? '',
            ),
          );
    final scheduleState = ref.watch(scheduleControllerProvider);
    final voteState = ref.watch(bossVoteControllerProvider);
    final role = session?.role ?? UserRole.unknown;
    final showSupport = _canSeeSupport(session);
    final supportState = showSupport
        ? ref.watch(supportOverviewProvider)
        : null;

    ref.listen(scheduleControllerProvider, (previous, next) {
      final error = next.error;
      if (error != null &&
          isDeputyCharacterRequired(error) &&
          context.mounted) {
        context.go('/deputy/characters');
      }
    });
    ref.listen(bossVoteControllerProvider, (previous, next) {
      final error = next.error;
      if (error != null &&
          isDeputyCharacterRequired(error) &&
          context.mounted) {
        context.go('/deputy/characters');
      }
    });

    final noticeState = isDelegated ? null : ref.watch(noticeOverviewProvider);
    final now = ref.watch(serverClockProvider).now();
    final greetingName = nickname.isEmpty ? '길드원' : nickname;
    final todayKey = _dateKey(now.millisecondsSinceEpoch);
    final schedules = scheduleState.value?.schedules ?? const <BossSchedule>[];
    final todayScheduleCount = schedules
        .where((item) => _dateKey(item.spawnTime) == todayKey)
        .length;
    final todayVoteCount = voteState.value
        ?.where((item) => _dateKey(item.spawnTime) == todayKey)
        .length;
    final openSupportCount = supportState?.value?.requests
        .where((item) => item.status == SupportRequestStatus.open)
        .length;
    final latestNotice = _latestNotice(noticeState?.value?.rules);
    final showStaffShortcuts =
        session?.isMemberDeputy != true &&
        RoleGuard.canOperateSchedules(role) &&
        RoleGuard.canManageOperations(role);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            if (!isDelegated) {
              ref.invalidate(noticeOverviewProvider);
              ref.invalidate(settingsControllerProvider);
            }
            if (showSupport) ref.invalidate(supportOverviewProvider);
            await Future.wait<void>(<Future<void>>[
              ref.read(scheduleControllerProvider.notifier).refresh(),
              ref.read(bossVoteControllerProvider.notifier).refresh(),
            ]);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.space5,
              AppSpacing.screenHorizontal,
              AppSpacing.floatingNavigationClearance,
            ),
            children: <Widget>[
              _HomeHeader(
                guildName: guildName,
                greetingName: greetingName,
                dateLabel: _dateLabel(now),
                role: role == UserRole.unknown ? null : role,
                onProfile: isDelegated ? null : () => context.push('/profile'),
              ),
              const SizedBox(height: AppSpacing.space5),
              const _NextBossSection(),
              const SizedBox(height: AppSpacing.space6),
              const _SectionHeader(title: '오늘의 길드'),
              const SizedBox(height: AppSpacing.space3),
              _GuildSummaryCard(
                metrics: <_Metric>[
                  _Metric(
                    label: '일정',
                    value: scheduleState.hasValue ? todayScheduleCount : null,
                    unit: '개',
                    onTap: () => context.go('/schedule'),
                  ),
                  _Metric(
                    label: '투표',
                    value: todayVoteCount,
                    unit: '개',
                    onTap: () => context.go('/boss-vote'),
                  ),
                  if (showSupport)
                    _Metric(
                      label: '손지원 모집',
                      value: openSupportCount,
                      unit: '건',
                      onTap: () => context.push('/support'),
                    ),
                ],
              ),
              if (showStaffShortcuts) ...<Widget>[
                const SizedBox(height: AppSpacing.space6),
                const _SectionHeader(title: '운영진 바로가기'),
                const SizedBox(height: AppSpacing.space3),
                _StaffShortcuts(canManageNotices: !isDelegated),
              ],
              if (!isDelegated) ...<Widget>[
                const SizedBox(height: AppSpacing.space6),
                _SectionHeader(
                  title: '공지사항',
                  actionLabel: '전체보기',
                  onAction: () => context.push('/notices'),
                ),
                const SizedBox(height: AppSpacing.space1),
                _NoticeCard(
                  notice: latestNotice,
                  isLoading:
                      noticeState?.isLoading == true && !noticeState!.hasValue,
                  onTap: () => context.push('/notices'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static bool _canSeeSupport(Session? session) {
    if (session == null) return false;
    return RoleGuard.canUseSupport(session.role) &&
        session.hasPermission('SUPPORT_MATCHING');
  }

  static NoticeArticle? _latestNotice(List<NoticeArticle>? rules) {
    if (rules == null || rules.isEmpty) return null;
    final sorted = List<NoticeArticle>.of(rules)
      ..sort((a, b) {
        final left = a.updatedAt;
        final right = b.updatedAt;
        if (left == null && right == null) return 0;
        if (left == null) return 1;
        if (right == null) return -1;
        return right.compareTo(left);
      });
    return sorted.first;
  }

  static String _dateLabel(DateTime date) {
    const weekdays = <String>['월', '화', '수', '목', '금', '토', '일'];
    return '${DateFormat('M월 d일').format(date)} ${weekdays[date.weekday - 1]}요일';
  }

  static String _dateKey(int milliseconds) {
    return DateFormat(
      'yyyy-MM-dd',
    ).format(SeoulDateTime.fromEpochMilliseconds(milliseconds));
  }

  static String _noticePreview(String content) {
    return content
        .replaceAll(r'\n', ' ')
        .replaceAll('>', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.guildName,
    required this.greetingName,
    required this.dateLabel,
    required this.role,
    required this.onProfile,
  });

  final String guildName;
  final String greetingName;
  final String dateLabel;
  final UserRole? role;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.appPalette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (guildName.isNotEmpty) ...<Widget>[
                Text(
                  guildName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label.copyWith(
                    color: palette.primaryText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.space1),
              ],
              Text(
                '안녕하세요, $greetingName님',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.pageTitle,
              ),
              const SizedBox(height: AppSpacing.space2),
              Wrap(
                spacing: AppSpacing.space2,
                runSpacing: AppSpacing.space1,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    dateLabel,
                    style: AppTextStyles.label.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (role case final role?)
                    StatusTag(
                      label: role.label,
                      foregroundColor: palette.primaryText,
                      backgroundColor: palette.primarySoft,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.space3),
        _Avatar(name: greetingName, onTap: onProfile),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.onTap});

  final String name;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final initial = name.isEmpty ? '?' : name.characters.first;
    return Semantics(
      button: onTap != null,
      label: onTap == null ? null : '내 정보',
      child: Material(
        color: palette.primarySoft,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: ExcludeSemantics(
                child: Text(
                  initial,
                  style: AppTextStyles.cardTitle.copyWith(
                    color: palette.primaryText,
                    fontWeight: FontWeight.w700,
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.actionLabel, this.onAction});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: AppTextStyles.sectionTitle),
          ),
        ),
        if (actionLabel case final actionLabel?)
          TextButton(onPressed: onAction, child: Text(actionLabel)),
      ],
    );
  }
}

/// Next boss hero. Owns a one-second ticker so only this card rebuilds while
/// the countdown runs.
class _NextBossSection extends ConsumerStatefulWidget {
  const _NextBossSection();

  @override
  ConsumerState<_NextBossSection> createState() => _NextBossSectionState();
}

class _NextBossSectionState extends ConsumerState<_NextBossSection> {
  Timer? _ticker;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(scheduleControllerProvider);
    final overview = state.value;
    if (overview == null) {
      if (state.hasError) {
        return _NextBossMessage(
          title: '일정을 불러오지 못했어요',
          message: deputyPermissionMessage(state.error!),
          actionLabel: '다시 시도',
          onAction: () =>
              ref.read(scheduleControllerProvider.notifier).refresh(),
        );
      }
      return const _NextBossSkeleton();
    }

    final now = ref.read(serverClockProvider).now();
    final nextBoss = overview.schedules
        .where((item) => item.spawnTime >= now.millisecondsSinceEpoch)
        .firstOrNull;
    if (nextBoss == null) {
      return _NextBossMessage(
        title: '예정된 일정이 없어요',
        message: '새 일정이 등록되면 여기에 표시돼요.',
        actionLabel: '일정 확인',
        onAction: () => context.go('/schedule'),
      );
    }

    final session = ref.watch(authControllerProvider).value;
    final selectedCharacterKey = ref.watch(selectedCharacterKeyProvider);
    final selectedCharacterName = ref.watch(selectedCharacterNameProvider);
    final nickname = session?.isDelegated == true
        ? session?.activeCharacter?.displayName ?? session?.nickname ?? ''
        : selectedCharacterName ?? session?.nickname ?? '';
    final joined = overview.isJoined(
      nextBoss,
      nickname: nickname,
      userId: session?.effectiveUserId,
      characterKey: displayCharacterKey(session, selectedCharacterKey),
    );
    final canJoin =
        RoleGuard.canParticipateSchedules(session?.role ?? UserRole.unknown) &&
        overview.canParticipate(nextBoss);

    return _NextBossCard(
      schedule: nextBoss,
      overview: overview,
      now: now,
      joined: joined,
      canJoin: canJoin,
      busy: _busy,
      onParticipate: () => _participate(nextBoss),
    );
  }

  Future<void> _participate(BossSchedule schedule) async {
    setState(() => _busy = true);
    try {
      final joined = await ref
          .read(scheduleControllerProvider.notifier)
          .toggleParticipation(schedule);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(joined ? '참여로 표시했습니다.' : '참여를 취소했습니다.')),
      );
    } catch (error) {
      if (!mounted) return;
      if (isDeputyCharacterRequired(error)) {
        context.go('/deputy/characters');
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(deputyPermissionMessage(error))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _NextBossCard extends StatelessWidget {
  const _NextBossCard({
    required this.schedule,
    required this.overview,
    required this.now,
    required this.joined,
    required this.canJoin,
    required this.busy,
    required this.onParticipate,
  });

  final BossSchedule schedule;
  final ScheduleOverview overview;
  final DateTime now;
  final bool joined;
  final bool canJoin;
  final bool busy;
  final VoidCallback onParticipate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.appPalette;
    final colors = bossTypeColors(palette, schedule.type);
    final remaining = Duration(
      milliseconds: schedule.spawnTime - now.millisecondsSinceEpoch,
    );
    final imminent = remaining <= const Duration(minutes: 10);
    final countdownColor = imminent ? palette.warning : palette.primaryText;
    final isTarget = overview.isParticipationTarget(schedule);
    final participantCount = overview.participantsFor(schedule).length;
    // Over an hour out, the countdown steps down so the boss name leads.
    final countdownStyle = remaining >= const Duration(hours: 1)
        ? AppTextStyles.sectionTitle
        : AppTextStyles.display;

    return AppHeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '다음 보스',
                style: AppTextStyles.label.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.space2),
              StatusTag(
                label: schedule.type,
                foregroundColor: colors.$1,
                backgroundColor: colors.$2,
              ),
              if (schedule.invasionServerLabel case final server?) ...<Widget>[
                const SizedBox(width: AppSpacing.space1),
                Flexible(
                  child: StatusTag(
                    key: const ValueKey<String>('home-next-invasion-server'),
                    label: server,
                    foregroundColor: colors.$1,
                    backgroundColor: colors.$2,
                  ),
                ),
              ],
              const Spacer(),
              if (isTarget)
                Text(
                  '$participantCount명 참여 중',
                  style: AppTextStyles.label.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.space3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      schedule.boss,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.display,
                    ),
                    const SizedBox(height: AppSpacing.space1),
                    Text(
                      '${SeoulDateTime.formatTime(schedule.spawnTime)} · ${schedule.region}',
                      style: AppTextStyles.label.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.space3),
              Semantics(
                label: '출현까지 ${remainingSemanticsLabel(remaining)}',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      imminent ? '10분 이내' : '출현까지',
                      style: AppTextStyles.caption.copyWith(
                        color: imminent
                            ? palette.warning
                            : scheme.onSurfaceVariant,
                        fontWeight: imminent ? FontWeight.w600 : null,
                      ),
                    ),
                    Text(
                      countdownLabel(remaining),
                      style: countdownStyle.copyWith(
                        color: countdownColor,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space4),
          Row(
            children: <Widget>[
              Expanded(child: _primaryAction(context)),
              // A second button only when the main one does something other
              // than opening the schedule.
              if (canJoin && !joined) ...<Widget>[
                const SizedBox(width: AppSpacing.space2),
                AppButton(
                  label: '일정',
                  variant: AppButtonVariant.secondary,
                  onPressed: () => context.go('/schedule'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _primaryAction(BuildContext context) {
    if (joined) {
      return _JoinedButton(onPressed: () => context.go('/schedule'));
    }
    if (canJoin) {
      return AppButton(
        label: '참여하기',
        onPressed: onParticipate,
        isBusy: busy,
        expand: true,
      );
    }
    return AppButton(
      label: '일정에서 확인',
      onPressed: () => context.go('/schedule'),
      expand: true,
    );
  }
}

class _JoinedButton extends StatelessWidget {
  const _JoinedButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: palette.successSoft,
        foregroundColor: palette.success,
      ),
      icon: const Icon(Icons.check_rounded, size: 20),
      label: const Text('참여 완료'),
    );
  }
}

class _NextBossMessage extends StatelessWidget {
  const _NextBossMessage({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppHeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '다음 보스',
            style: AppTextStyles.label.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.space2),
          Text(title, style: AppTextStyles.sectionTitle),
          const SizedBox(height: AppSpacing.space1),
          Text(
            message,
            style: AppTextStyles.body.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.space4),
          AppButton(
            label: actionLabel,
            variant: AppButtonVariant.secondary,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}

class _NextBossSkeleton extends StatelessWidget {
  const _NextBossSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '다음 보스 불러오는 중',
      child: const AppHeroCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SkeletonBox(width: 120, height: 20),
            SizedBox(height: AppSpacing.space3),
            SkeletonBox(width: 160, height: 32),
            SizedBox(height: AppSpacing.space2),
            SkeletonBox(width: 140, height: 18),
            SizedBox(height: AppSpacing.space4),
            SkeletonBox(height: 52, radius: AppRadii.control),
          ],
        ),
      ),
    );
  }
}

class _Metric {
  const _Metric({
    required this.label,
    required this.value,
    required this.unit,
    required this.onTap,
  });

  final String label;
  final int? value;
  final String unit;
  final VoidCallback onTap;
}

class _GuildSummaryCard extends StatelessWidget {
  const _GuildSummaryCard({required this.metrics});

  final List<_Metric> metrics;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final children = <Widget>[];
    for (var index = 0; index < metrics.length; index++) {
      if (index > 0) {
        children.add(
          Container(width: 1, height: 40, color: palette.cardBorder),
        );
      }
      children.add(Expanded(child: _SummaryMetric(metric: metrics[index])));
    }
    return AppCard(
      padding: EdgeInsets.zero,
      child: Row(children: children),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.metric});

  final _Metric metric;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = metric.value;
    return InkWell(
      onTap: metric.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space4,
          vertical: AppSpacing.space3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              metric.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.space1),
            if (value == null)
              const SkeletonBox(width: 36, height: 28)
            else
              Text.rich(
                TextSpan(
                  text: '$value',
                  style: AppTextStyles.sectionTitle.copyWith(
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                  children: <InlineSpan>[
                    TextSpan(
                      text: metric.unit,
                      style: AppTextStyles.label.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StaffShortcuts extends StatelessWidget {
  const _StaffShortcuts({required this.canManageNotices});

  final bool canManageNotices;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _ShortcutButton(
            icon: Icons.add_rounded,
            label: '보스 시간',
            onPressed: () => context.push('/schedule/create'),
          ),
        ),
        const SizedBox(width: AppSpacing.space2),
        Expanded(
          child: _ShortcutButton(
            icon: Icons.how_to_vote_outlined,
            label: '투표 관리',
            onPressed: () => context.go('/boss-vote'),
          ),
        ),
        if (canManageNotices) ...<Widget>[
          const SizedBox(width: AppSpacing.space2),
          Expanded(
            child: _ShortcutButton(
              icon: Icons.edit_outlined,
              label: '공지 관리',
              onPressed: () => context.push('/notices'),
            ),
          ),
        ],
      ],
    );
  }
}

class _ShortcutButton extends StatelessWidget {
  const _ShortcutButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: context.appPalette.surface,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space2),
        textStyle: AppTextStyles.label.copyWith(fontWeight: FontWeight.w600),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.notice,
    required this.isLoading,
    required this.onTap,
  });

  final NoticeArticle? notice;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final article = notice;
    final updatedAt = article?.updatedAt;
    if (isLoading) {
      return const AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SkeletonBox(width: 180, height: 22),
            SizedBox(height: AppSpacing.space2),
            SkeletonBox(height: 18),
          ],
        ),
      );
    }
    return AppCard(
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        article?.title ?? '등록된 공지가 없어요',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.cardTitle,
                      ),
                    ),
                    if (updatedAt case final updatedAt?) ...<Widget>[
                      const SizedBox(width: AppSpacing.space2),
                      Text(
                        DateFormat('M.d').format(updatedAt),
                        style: AppTextStyles.caption.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.space1),
                Text(
                  article == null
                      ? '새 공지가 등록되면 여기에 표시됩니다.'
                      : HomeScreen._noticePreview(article.content),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.space2),
          Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }
}
