import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/theme/app_radii.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_palette.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/notifications/boss_schedule_voice.dart';
import '../../../core/permissions/deputy_permission.dart';
import '../../../core/permissions/role_guard.dart';
import '../../../core/time/seoul_datetime.dart';
import '../../../core/time/server_clock.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_hero_card.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/status_tag.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/user_role.dart';
import '../../characters/application/character_target_controller.dart';
import '../../characters/presentation/character_target_selector.dart';
import '../application/schedule_alert_service.dart';
import '../domain/invasion_server.dart';
import '../application/schedule_controller.dart';
import '../domain/boss_schedule.dart';
import '../domain/schedule_overview.dart';
import 'schedule_formatting.dart';
import '../../../core/widgets/app_bottom_sheet.dart';

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({
    this.targetBossDefinitionId,
    this.targetSpawnTime,
    this.targetInvasionServer,
    super.key,
  });

  final int? targetBossDefinitionId;
  final int? targetSpawnTime;

  /// 알림에서 들어온 침공 일정의 서버 번호. 1번이거나 침공이 아니면 null.
  final int? targetInvasionServer;

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen>
    with WidgetsBindingObserver {
  static const _types = <String>['공통', '본섭', '침공', '고정'];
  static const _compactKey = 'boss_schedule_compact_view';

  final Set<String> _selectedTypes = _types.toSet();
  final Set<String> _playedVoiceKeys = <String>{};
  final Set<String> _sentPushKeys = <String>{};
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _focusScheduleKey = GlobalKey();
  Timer? _countdownTimer;
  Timer? _pollingTimer;
  bool _compactView = false;
  bool _voiceEnabled = true;
  bool _focusScrollScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(ref.read(scheduleAlertServiceProvider).initialize());
    if (widget.targetBossDefinitionId != null &&
        widget.targetSpawnTime != null) {
      Future<void>.microtask(
        ref.read(scheduleControllerProvider.notifier).refresh,
      );
    }
    _loadPreferences();
    _startTimers();
  }

  Future<void> _loadPreferences() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _compactView = preferences.getBool(_compactKey) ?? false;
      _voiceEnabled =
          preferences.getBool(bossScheduleVoiceEnabledStorageKey) ?? true;
    });
  }

  void _startTimers() {
    _countdownTimer?.cancel();
    _pollingTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      _checkAlerts();
    });
    _pollingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      ref.read(scheduleControllerProvider.notifier).refresh();
    });
  }

  void _checkAlerts() {
    final overview = ref.read(scheduleControllerProvider).value;
    if (overview == null) return;
    final now = ref.read(serverClockProvider).now().millisecondsSinceEpoch;
    for (final schedule in overview.schedules) {
      final remainingSeconds = ((schedule.spawnTime - now) / 1000).floor();
      for (final target in const <int>[300, 60, 0]) {
        if (remainingSeconds > target || remainingSeconds <= target - 3) {
          continue;
        }
        final bossDefinitionId = schedule.bossDefinitionId;
        if (bossDefinitionId == null) continue;
        final invasionServer = schedule.isInvasion
            ? schedule.invasionServer
            : null;
        // 같은 침공 보스가 서버별로 같은 시각에 나올 수 있어 서버 번호를 키에 넣는다.
        final key = bossOccurrenceKey(
          bossDefinitionId: bossDefinitionId,
          invasionServer: invasionServer,
          spawnTime: schedule.spawnTime,
          leadSeconds: target,
        );
        // 알림 문구는 서비스가 `[서버]` 접두사를 붙이고, 음성은 서버 이름을 함께 읽는다.
        final notificationMessage = bossScheduleVoiceMessage(
          bossType: schedule.type,
          boss: schedule.boss,
          leadSeconds: target,
        );
        final voiceMessage = bossScheduleVoiceMessage(
          bossType: schedule.type,
          boss: schedule.boss,
          leadSeconds: target,
          invasionServerName: schedule.invasionServerLabel,
        );

        if (_sentPushKeys.add(key)) {
          unawaited(
            ref
                .read(scheduleAlertServiceProvider)
                .showPushAlert(
                  bossDefinitionId: bossDefinitionId,
                  scheduleId: schedule.id,
                  bossType: schedule.type,
                  region: schedule.region,
                  boss: schedule.boss,
                  spawnTime: schedule.spawnTime,
                  leadSeconds: target,
                  message: notificationMessage,
                  invasionServer: invasionServer,
                  invasionServerName: schedule.invasionServerLabel,
                ),
          );
        }

        if (_voiceEnabled && _playedVoiceKeys.add(key)) {
          unawaited(ref.read(scheduleAlertServiceProvider).speak(voiceMessage));
        }
      }
    }
  }

  void _stopTimers() {
    _countdownTimer?.cancel();
    _pollingTimer?.cancel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startTimers();
      ref.read(scheduleControllerProvider.notifier).refresh();
    } else if (state != AppLifecycleState.resumed) {
      _stopTimers();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTimers();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final overviewState = ref.watch(scheduleControllerProvider);
    final session = ref.watch(authControllerProvider).value;
    final selectedCharacterKey = ref.watch(selectedCharacterKeyProvider);
    final selectedCharacterName = ref.watch(selectedCharacterNameProvider);
    final targetCharacterKey = displayCharacterKey(
      session,
      selectedCharacterKey,
    );
    final targetNickname = session?.isDelegated == true
        ? session?.activeCharacter?.displayName ?? session?.nickname ?? ''
        : selectedCharacterName ?? session?.nickname ?? '';
    final role = session?.role ?? UserRole.unknown;
    final canOperateSchedules =
        session?.isMemberDeputy != true && RoleGuard.canOperateSchedules(role);
    final canManageSchedules = RoleGuard.canManageOperations(role);
    final canManageInvasionServers =
        session?.isDelegated != true &&
        RoleGuard.canManageInvasionServers(role);

    ref.listen(scheduleControllerProvider, (previous, next) {
      final error = next.error;
      if (error is ApiException &&
          error.type == ApiErrorType.unauthorized &&
          context.mounted) {
        if (ref.read(memberDeputySessionNoticeProvider) != null ||
            ref.read(authControllerProvider).value?.isMemberDeputy == true) {
          context.go('/home');
        } else {
          context.go('/login');
        }
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('보스 일정'),
        actions: <Widget>[
          IconButton(
            tooltip: _voiceEnabled ? '음성 알림 켜짐' : '음성 알림 꺼짐',
            onPressed: _toggleVoice,
            icon: Icon(
              _voiceEnabled
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
            ),
          ),
          if (canOperateSchedules)
            Tooltip(
              message: '보스 시간 입력',
              child: FilledButton.tonal(
                onPressed: () => context.push('/schedule/create'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(56, 40),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.space3,
                  ),
                  backgroundColor: context.appPalette.primarySoft,
                  foregroundColor: context.appPalette.primaryText,
                  textStyle: AppTextStyles.label.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('등록'),
              ),
            ),
          if (canManageSchedules)
            PopupMenuButton<String>(
              tooltip: '일정 관리',
              onSelected: (value) {
                if (value == 'invasion_servers') {
                  context.push('/invasion-servers');
                }
                if (value == 'clear') _deleteAll();
                if (value == 'voice_test') {
                  ref
                      .read(scheduleAlertServiceProvider)
                      .speak('보스 스케줄 음성 테스트입니다.');
                }
              },
              itemBuilder: (_) => <PopupMenuEntry<String>>[
                if (canManageInvasionServers)
                  const PopupMenuItem(
                    value: 'invasion_servers',
                    child: Text('침공 서버 관리'),
                  ),
                const PopupMenuItem(value: 'voice_test', child: Text('음성 테스트')),
                const PopupMenuItem(value: 'clear', child: Text('전체 초기화')),
              ],
            ),
          const SizedBox(width: AppSpacing.space1),
        ],
      ),
      body: overviewState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(
          title: isDeputyFeatureForbidden(error) ? '권한 안내' : '문제가 발생했어요',
          message: deputyPermissionMessage(error),
          onRetry: isDeputyCharacterRequired(error)
              ? () => context.go('/deputy/characters')
              : isDeputyFeatureForbidden(error)
              ? null
              : ref.read(scheduleControllerProvider.notifier).refresh,
          actionLabel: isDeputyCharacterRequired(error) ? '캐릭터 선택' : null,
          onAction: isDeputyCharacterRequired(error)
              ? () => context.go('/deputy/characters')
              : null,
        ),
        data: (overview) => _buildScheduleList(
          overview,
          nickname: targetNickname,
          targetUserId: session?.effectiveUserId,
          targetCharacterKey: targetCharacterKey,
          canOperateSchedules: canOperateSchedules,
        ),
      ),
    );
  }

  Future<void> _toggleVoice() async {
    final enabled = !_voiceEnabled;
    setState(() => _voiceEnabled = enabled);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(bossScheduleVoiceEnabledStorageKey, enabled);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('음성 알림을 ${enabled ? '켰습니다.' : '껐습니다.'}')),
    );
  }

  Future<void> _toggleCompactView() async {
    setState(() => _compactView = !_compactView);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_compactKey, _compactView);
  }

  Widget _buildScheduleList(
    ScheduleOverview overview, {
    required String nickname,
    required int? targetUserId,
    required String? targetCharacterKey,
    required bool canOperateSchedules,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.appPalette;
    final now = ref.read(serverClockProvider).now().millisecondsSinceEpoch;
    final allSchedules = _visibleSchedules(
      overview.schedules,
      now,
      applyTypeFilter: false,
    );
    final schedules = _visibleSchedules(overview.schedules, now);
    final nextSchedule = schedules
        .where((item) => item.spawnTime > now)
        .firstOrNull;
    final focusSchedule = _focusSchedule(schedules, nextSchedule);
    final counts = <String, int>{
      for (final type in _types)
        type: allSchedules.where((item) => item.type == type).length,
    };
    _scheduleFocusScroll(focusSchedule);

    return RefreshIndicator(
      onRefresh: ref.read(scheduleControllerProvider.notifier).refresh,
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                AppSpacing.space2,
                AppSpacing.screenHorizontal,
                AppSpacing.space4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _SyncStatusBar(
                    serverTime: ref.read(serverClockProvider).now(),
                    compactView: _compactView,
                    onToggleCompact: _toggleCompactView,
                  ),
                  const SizedBox(height: AppSpacing.space3),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _types.map((type) {
                        final selected = _selectedTypes.contains(type);
                        return Padding(
                          padding: const EdgeInsets.only(
                            right: AppSpacing.space2,
                          ),
                          child: FilterChip(
                            label: Text('$type ${counts[type]}'),
                            selected: selected,
                            onSelected: (value) {
                              setState(() {
                                value
                                    ? _selectedTypes.add(type)
                                    : _selectedTypes.remove(type);
                              });
                            },
                            showCheckmark: true,
                            checkmarkColor: palette.primaryText,
                            selectedColor: palette.primarySoft,
                            labelStyle: AppTextStyles.label.copyWith(
                              color: selected
                                  ? palette.primaryText
                                  : scheme.onSurfaceVariant,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                            side: BorderSide(
                              color: selected
                                  ? palette.primaryText
                                  : palette.cardBorder,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space3),
                  const CharacterTargetSelector(),
                ],
              ),
            ),
          ),
          if (schedules.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyView(
                title: '표시할 일정이 없어요',
                message: canOperateSchedules
                    ? '보스 시간을 입력하거나 표시 유형을 다시 선택해 주세요.'
                    : '표시 유형을 다시 선택하거나 새로고침해 주세요.',
                actionLabel: canOperateSchedules ? '보스 시간 입력' : null,
                onAction: canOperateSchedules
                    ? () => context.push('/schedule/create')
                    : null,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                0,
                AppSpacing.screenHorizontal,
                AppSpacing.space3,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _buildRows(
                    schedules,
                    overview,
                    now: now,
                    nextSchedule: nextSchedule,
                    focusSchedule: focusSchedule,
                    nickname: nickname,
                    targetUserId: targetUserId,
                    targetCharacterKey: targetCharacterKey,
                    canOperateSchedules: canOperateSchedules,
                  ),
                ),
              ),
            ),
          const SliverToBoxAdapter(
            child: SizedBox(height: AppSpacing.floatingNavigationClearance),
          ),
        ],
      ),
    );
  }

  List<BossSchedule> _visibleSchedules(
    List<BossSchedule> source,
    int now, {
    bool applyTypeFilter = true,
  }) {
    final selected = source
        .where((item) => !applyTypeFilter || _selectedTypes.contains(item.type))
        .toList();
    final pastRegular = selected
        .where((item) => item.spawnTime <= now && !item.isFixed)
        .toList();
    final pastFixed =
        selected.where((item) => item.spawnTime <= now && item.isFixed).toList()
          ..sort((a, b) => b.spawnTime.compareTo(a.spawnTime));
    final future = selected.where((item) => item.spawnTime > now).toList();
    return <BossSchedule>[...pastRegular, ...pastFixed.take(1), ...future]
      ..sort((a, b) => a.spawnTime.compareTo(b.spawnTime));
  }

  BossSchedule? _focusSchedule(
    List<BossSchedule> schedules,
    BossSchedule? nextSchedule,
  ) {
    final targetBossDefinitionId = widget.targetBossDefinitionId;
    final targetSpawnTime = widget.targetSpawnTime;
    if (targetBossDefinitionId != null && targetSpawnTime != null) {
      final targetServerKey = invasionServerKey(
        targetBossDefinitionId,
        widget.targetInvasionServer,
      );
      for (final schedule in schedules) {
        if (schedule.bossDefinitionId == targetBossDefinitionId &&
            schedule.spawnTime == targetSpawnTime &&
            schedule.definitionServerKey == targetServerKey) {
          return schedule;
        }
      }
    }
    return nextSchedule;
  }

  void _scheduleFocusScroll(BossSchedule? focusSchedule) {
    if (focusSchedule == null || _focusScrollScheduled) return;
    _focusScrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final focusContext = _focusScheduleKey.currentContext;
      if (focusContext == null) {
        _focusScrollScheduled = false;
        return;
      }
      unawaited(
        Scrollable.ensureVisible(
          focusContext,
          alignment: 0.08,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  List<Widget> _buildRows(
    List<BossSchedule> schedules,
    ScheduleOverview overview, {
    required int now,
    required BossSchedule? nextSchedule,
    required BossSchedule? focusSchedule,
    required String nickname,
    required int? targetUserId,
    required String? targetCharacterKey,
    required bool canOperateSchedules,
  }) {
    final rows = <Widget>[];
    String? lastDate;
    final todayLabel = DateFormat(
      'M월 d일 EEEE',
      'ko_KR',
    ).format(SeoulDateTime.fromEpochMilliseconds(now));
    for (var index = 0; index < schedules.length; index++) {
      final schedule = schedules[index];
      final date = DateFormat(
        'M월 d일 EEEE',
        'ko_KR',
      ).format(SeoulDateTime.fromEpochMilliseconds(schedule.spawnTime));
      if (date != lastDate) {
        rows.add(
          Padding(
            padding: EdgeInsets.only(
              top: lastDate == null ? 0 : AppSpacing.space3,
              bottom: AppSpacing.space2,
            ),
            child: Semantics(
              header: true,
              child: Text(
                date == todayLabel ? '오늘 · $date' : date,
                style: AppTextStyles.label.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        );
        lastDate = date;
      }
      rows.add(
        _ScheduleCard(
          key: identical(schedule, focusSchedule) ? _focusScheduleKey : null,
          schedule: schedule,
          overview: overview,
          nickname: nickname,
          targetUserId: targetUserId,
          targetCharacterKey: targetCharacterKey,
          now: now,
          compact: _compactView,
          emphasized: identical(schedule, nextSchedule),
          onOpen: () => _showActions(
            schedule,
            overview,
            nickname: nickname,
            targetUserId: targetUserId,
            targetCharacterKey: targetCharacterKey,
            canOperateSchedules: canOperateSchedules,
          ),
          onParticipate: () => _participate(schedule),
          onParticipants: () =>
              _showParticipants(schedule, overview.participantsFor(schedule)),
        ),
      );
      if (index < schedules.length - 1) {
        final gap = schedules[index + 1].spawnTime - schedule.spawnTime;
        if (gap >= const Duration(minutes: 30).inMilliseconds) {
          rows.add(_BreakRow(duration: Duration(milliseconds: gap)));
        } else {
          rows.add(const SizedBox(height: AppSpacing.space3));
        }
      }
    }
    return rows;
  }

  Future<void> _participate(BossSchedule schedule) async {
    await _runAction(
      () => ref
          .read(scheduleControllerProvider.notifier)
          .toggleParticipation(schedule),
      '참여로 표시했습니다.',
      messageForResult: (result) =>
          result == false ? '참여를 취소했습니다.' : '참여로 표시했습니다.',
    );
  }

  Future<void> _cut(BossSchedule schedule) async {
    if (schedule.isInvasion) {
      // 침공 종료는 서버별 일정 행(id)을 지우므로 다른 서버 일정에는 영향이 없다.
      if (schedule.id != null) {
        final server = schedule.invasionServerLabel;
        await _runAction(
          () => ref
              .read(scheduleControllerProvider.notifier)
              .deleteSchedule(schedule.id!),
          server == null
              ? '${schedule.boss} 침공 일정을 종료했습니다.'
              : '[$server] ${schedule.boss} 침공 일정을 종료했습니다.',
        );
      }
      return;
    }
    await _runAction(
      () => ref.read(scheduleControllerProvider.notifier).cut(schedule),
      '${schedule.boss} 컷 확인 · 다음 젠을 예약했습니다.',
    );
  }

  Future<void> _mung(BossSchedule schedule) async {
    await _runAction(
      () => ref.read(scheduleControllerProvider.notifier).mung(schedule),
      '${schedule.boss} 멍 처리 · 다음 젠을 예약했습니다.',
    );
  }

  Future<void> _showActions(
    BossSchedule schedule,
    ScheduleOverview overview, {
    required String nickname,
    required int? targetUserId,
    required String? targetCharacterKey,
    required bool canOperateSchedules,
  }) async {
    final participants = overview.participantsFor(schedule);
    final joined = overview.isJoined(
      schedule,
      nickname: nickname,
      userId: targetUserId,
      characterKey: targetCharacterKey,
    );
    final isTarget = overview.isParticipationTarget(schedule);
    final closed = overview.closedVoteKeys.contains(schedule.voteKey);
    final isPast =
        schedule.spawnTime <=
        ref.read(serverClockProvider).now().millisecondsSinceEpoch;

    await showAppBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            0,
            AppSpacing.screenHorizontal,
            AppSpacing.space5,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(schedule.boss, style: AppTextStyles.sectionTitle),
              const SizedBox(height: AppSpacing.space1),
              Text(
                <String>[
                  ?schedule.invasionServerLabel,
                  schedule.region,
                  SeoulDateTime.formatDateTime(schedule.spawnTime),
                ].join(' · '),
                style: AppTextStyles.label,
              ),
              if (joined) ...<Widget>[
                const SizedBox(height: AppSpacing.space4),
                _ParticipantPreview(participants: participants),
              ] else if (isTarget) ...<Widget>[
                const SizedBox(height: AppSpacing.space4),
                Text(
                  closed
                      ? '참여가 마감된 일정입니다.'
                      : '현재 ${participants.length}명이 참여했습니다.',
                  style: AppTextStyles.body,
                ),
              ],
              const SizedBox(height: AppSpacing.space5),
              if (isTarget && !joined && !closed)
                FilledButton(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _participate(schedule);
                  },
                  child: const Text('참여하기'),
                ),
              if (canOperateSchedules && !schedule.isFixed) ...<Widget>[
                if (isTarget && !joined && !closed)
                  const SizedBox(height: AppSpacing.space2),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _cut(schedule);
                        },
                        child: Text(schedule.isInvasion ? '침공 종료' : '컷'),
                      ),
                    ),
                    if (isPast && !schedule.isInvasion) ...<Widget>[
                      const SizedBox(width: AppSpacing.space2),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            _mung(schedule);
                          },
                          child: const Text('멍'),
                        ),
                      ),
                    ],
                    if (schedule.id != null) ...<Widget>[
                      const SizedBox(width: AppSpacing.space2),
                      IconButton(
                        tooltip: '일정 삭제',
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _deleteSchedule(schedule);
                        },
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showParticipants(
    BossSchedule schedule,
    List<String> participants,
  ) {
    return showAppBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            0,
            AppSpacing.screenHorizontal,
            AppSpacing.space6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('${schedule.boss} 참여 목록', style: AppTextStyles.sectionTitle),
              const SizedBox(height: AppSpacing.space1),
              Text('총 ${participants.length}명', style: AppTextStyles.label),
              const SizedBox(height: AppSpacing.space4),
              _ParticipantPreview(participants: participants),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runAction(
    Future<Object?> Function() action,
    String successMessage, {
    String Function(Object? result)? messageForResult,
  }) async {
    try {
      final result = await action();
      if (!mounted) return;
      final message = messageForResult?.call(result) ?? successMessage;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      if (isDeputyCharacterRequired(error)) {
        context.go('/deputy/characters');
        return;
      }
      final message = deputyPermissionMessage(error);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _deleteSchedule(BossSchedule schedule) async {
    if (schedule.id == null) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '일정을 삭제할까요?',
      message: '${schedule.boss} 현재 일정만 삭제합니다. 저장된 참여 이력은 유지됩니다.',
      confirmLabel: '삭제',
      destructive: true,
    );
    if (!confirmed) return;
    await _runAction(
      () => ref
          .read(scheduleControllerProvider.notifier)
          .deleteSchedule(schedule.id!),
      '일정을 삭제했습니다.',
    );
  }

  Future<void> _deleteAll() async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '모든 일정을 초기화할까요?',
      message: '현재 공유 일정만 모두 삭제합니다. 날짜별 참여 이력과 고정 일정 설정은 유지됩니다.',
      confirmLabel: '전체 초기화',
      destructive: true,
    );
    if (!confirmed) return;
    await _runAction(
      ref.read(scheduleControllerProvider.notifier).deleteAll,
      '현재 일정을 모두 초기화했습니다.',
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.schedule,
    required this.overview,
    required this.nickname,
    required this.targetUserId,
    required this.targetCharacterKey,
    required this.now,
    required this.compact,
    required this.emphasized,
    required this.onOpen,
    required this.onParticipate,
    required this.onParticipants,
    super.key,
  });

  final BossSchedule schedule;
  final ScheduleOverview overview;
  final String nickname;
  final int? targetUserId;
  final String? targetCharacterKey;
  final int now;
  final bool compact;
  final bool emphasized;
  final VoidCallback onOpen;
  final VoidCallback onParticipate;
  final VoidCallback onParticipants;

  @override
  Widget build(BuildContext context) {
    final participants = overview.participantsFor(schedule);
    final joined = overview.isJoined(
      schedule,
      nickname: nickname,
      userId: targetUserId,
      characterKey: targetCharacterKey,
    );
    final isTarget = overview.isParticipationTarget(schedule);
    final closed = overview.closedVoteKeys.contains(schedule.voteKey);
    final isPast = schedule.spawnTime <= now;
    final remaining = Duration(milliseconds: schedule.spawnTime - now);

    if (emphasized) {
      return AppHeroCard(
        padding: EdgeInsets.all(
          compact ? AppSpacing.space4 : AppSpacing.space5,
        ),
        onTap: onOpen,
        child: _buildNext(
          context,
          participants: participants,
          joined: joined,
          isTarget: isTarget,
          closed: closed,
          remaining: remaining,
        ),
      );
    }
    return AppCard(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.space4,
        vertical: compact ? AppSpacing.space3 : AppSpacing.space3 + 2,
      ),
      onTap: onOpen,
      child: _buildRow(
        context,
        participants: participants,
        joined: joined,
        isTarget: isTarget,
        closed: closed,
        isPast: isPast,
        remaining: remaining,
      ),
    );
  }

  Widget _buildNext(
    BuildContext context, {
    required List<String> participants,
    required bool joined,
    required bool isTarget,
    required bool closed,
    required Duration remaining,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.appPalette;
    final imminent = remaining <= const Duration(minutes: 10);
    final countdownColor = imminent ? palette.warning : palette.primaryText;
    final (period, time) = _clockParts(schedule.spawnTime, now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              'NEXT',
              key: ValueKey<String>('schedule-next-label-${schedule.voteKey}'),
              style: AppTextStyles.label.copyWith(
                color: palette.primaryText,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(width: AppSpacing.space2),
            _typeTag(palette),
            if (schedule.invasionServerLabel != null) ...<Widget>[
              const SizedBox(width: AppSpacing.space1),
              Flexible(child: _invasionServerTag(palette)),
            ],
            if (schedule.isMung) ...<Widget>[
              const SizedBox(width: AppSpacing.space1),
              _mungTag(palette),
            ],
            const Spacer(),
            Text(
              '$period $time',
              style: AppTextStyles.label.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? AppSpacing.space2 : AppSpacing.space3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    schedule.boss,
                    key: ValueKey<String>('schedule-boss-${schedule.voteKey}'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.display,
                  ),
                  if (!compact)
                    Text(
                      isTarget
                          ? '${schedule.region} · ${participants.length}명 참여'
                          : schedule.region,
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
                    style: AppTextStyles.display.copyWith(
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
        if (!compact) ...<Widget>[
          const SizedBox(height: AppSpacing.space4),
          Row(
            children: <Widget>[
              Expanded(
                child: _nextPrimaryAction(
                  context,
                  joined: joined,
                  isTarget: isTarget,
                  closed: closed,
                ),
              ),
              const SizedBox(width: AppSpacing.space2),
              IconButton.filledTonal(
                tooltip: '더보기',
                onPressed: onOpen,
                style: IconButton.styleFrom(
                  minimumSize: const Size(52, 52),
                  backgroundColor: palette.surfaceSubtle,
                  foregroundColor: scheme.onSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                ),
                icon: const Icon(Icons.more_horiz_rounded),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _nextPrimaryAction(
    BuildContext context, {
    required bool joined,
    required bool isTarget,
    required bool closed,
  }) {
    final palette = context.appPalette;
    if (isTarget && joined) {
      return FilledButton.icon(
        onPressed: onParticipants,
        style: FilledButton.styleFrom(
          backgroundColor: palette.successSoft,
          foregroundColor: palette.success,
        ),
        icon: const Icon(Icons.check_rounded, size: 20),
        label: const Text('참여 완료'),
      );
    }
    if (isTarget && !closed) {
      return AppButton(label: '참여하기', onPressed: onParticipate, expand: true);
    }
    return AppButton(
      label: isTarget ? '참여 마감' : '상세 보기',
      variant: AppButtonVariant.secondary,
      onPressed: isTarget ? null : onOpen,
      expand: true,
    );
  }

  Widget _buildRow(
    BuildContext context, {
    required List<String> participants,
    required bool joined,
    required bool isTarget,
    required bool closed,
    required bool isPast,
    required Duration remaining,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.appPalette;
    final (period, time) = _clockParts(schedule.spawnTime, now);
    final mutedColor = scheme.onSurfaceVariant;

    return Row(
      children: <Widget>[
        SizedBox(
          width: 64,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                period,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(color: mutedColor),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  time,
                  maxLines: 1,
                  style: AppTextStyles.cardTitle.copyWith(
                    color: isPast ? mutedColor : scheme.onSurface,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.space2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                schedule.boss,
                key: ValueKey<String>('schedule-boss-${schedule.voteKey}'),
                maxLines: compact ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.cardTitle.copyWith(
                  color: isPast ? mutedColor : scheme.onSurface,
                ),
              ),
              const SizedBox(height: AppSpacing.space1),
              Wrap(
                spacing: AppSpacing.space1,
                runSpacing: AppSpacing.space1,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  _typeTag(palette),
                  if (schedule.invasionServerLabel != null)
                    _invasionServerTag(palette),
                  if (isPast)
                    StatusTag(
                      label: '지남',
                      foregroundColor: scheme.onSurfaceVariant,
                      backgroundColor: palette.surfaceSubtle,
                    ),
                  if (schedule.isMung) _mungTag(palette),
                  if (!compact)
                    Text(
                      schedule.region,
                      style: AppTextStyles.label.copyWith(color: mutedColor),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.space2),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            if (isPast)
              Text(
                '+${_shortDuration(Duration(milliseconds: now - schedule.spawnTime))}',
                style: AppTextStyles.label.copyWith(color: mutedColor),
              )
            else
              Text(
                _shortDuration(remaining),
                style: AppTextStyles.bodyStrong.copyWith(
                  color: remaining <= const Duration(minutes: 10)
                      ? palette.warning
                      : scheme.onSurface,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            if (!compact && isTarget)
              _participationStatus(
                palette,
                scheme,
                joined: joined,
                closed: closed,
                count: participants.length,
              ),
          ],
        ),
      ],
    );
  }

  Widget _participationStatus(
    AppThemePalette palette,
    ColorScheme scheme, {
    required bool joined,
    required bool closed,
    required int count,
  }) {
    if (joined) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.check_rounded, size: 14, color: palette.success),
          const SizedBox(width: 2),
          Text(
            '참여',
            style: AppTextStyles.caption.copyWith(
              color: palette.success,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }
    return Text(
      closed ? '참여 마감' : '참여 $count명',
      style: AppTextStyles.caption.copyWith(color: scheme.onSurfaceVariant),
    );
  }

  Widget _typeTag(AppThemePalette palette) {
    final colors = bossTypeColors(palette, schedule.type);
    return StatusTag(
      key: ValueKey<String>('schedule-type-${schedule.voteKey}'),
      label: schedule.type,
      foregroundColor: colors.$1,
      backgroundColor: colors.$2,
    );
  }

  /// 침공 일정의 서버 이름. 유형 태그 옆에 같은 침공 색으로 표시한다.
  Widget _invasionServerTag(AppThemePalette palette) {
    final colors = bossTypeColors(palette, invasionBossType);
    return StatusTag(
      key: ValueKey<String>('schedule-invasion-server-${schedule.voteKey}'),
      label: schedule.invasionServerLabel!,
      foregroundColor: colors.$1,
      backgroundColor: colors.$2,
    );
  }

  Widget _mungTag(AppThemePalette palette) {
    return StatusTag(
      label: '멍',
      foregroundColor: palette.bossFixed,
      backgroundColor: palette.bossFixedSoft,
    );
  }

  /// Splits a spawn time into a day/period prefix (`오후`, `내일 오전`) and
  /// a 12-hour clock (`9:40`).
  static (String, String) _clockParts(int spawnTime, int now) {
    final spawn = SeoulDateTime.fromEpochMilliseconds(spawnTime);
    final nowDate = SeoulDateTime.fromEpochMilliseconds(now);
    final days = DateTime.utc(
      spawn.year,
      spawn.month,
      spawn.day,
    ).difference(DateTime.utc(nowDate.year, nowDate.month, nowDate.day)).inDays;
    final period = spawn.hour < 12 ? '오전' : '오후';
    final hour = spawn.hour % 12 == 0 ? 12 : spawn.hour % 12;
    final minute = spawn.minute.toString().padLeft(2, '0');
    final dayPrefix = switch (days) {
      1 => '내일 ',
      2 => '모레 ',
      > 2 => '$days일 후 ',
      _ => '',
    };
    return ('$dayPrefix$period', '$hour:$minute');
  }

  static String _shortDuration(Duration duration) {
    if (duration.inHours > 0) {
      return '${duration.inHours}시간 ${duration.inMinutes.remainder(60)}분';
    }
    if (duration.inMinutes < 1) return '곧';
    return '${duration.inMinutes}분';
  }
}

class _SyncStatusBar extends StatelessWidget {
  const _SyncStatusBar({
    required this.serverTime,
    required this.compactView,
    required this.onToggleCompact,
  });

  final DateTime serverTime;
  final bool compactView;
  final VoidCallback onToggleCompact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.appPalette;
    final muted = AppTextStyles.label.copyWith(color: scheme.onSurfaceVariant);
    return Container(
      padding: const EdgeInsets.only(left: AppSpacing.space3),
      decoration: BoxDecoration(
        color: palette.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Row(
        children: <Widget>[
          ExcludeSemantics(
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: palette.success,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.space2),
          Expanded(
            child: Semantics(
              label: '서버 시간 기준, 30초마다 자동 동기화',
              excludeSemantics: true,
              child: Text.rich(
                TextSpan(
                  text: '서버 ',
                  children: <InlineSpan>[
                    TextSpan(
                      text: DateFormat('HH:mm:ss').format(serverTime),
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    const TextSpan(text: ' · 30초마다 동기화'),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
          ),
          TextButton(
            onPressed: onToggleCompact,
            child: Text(compactView ? '상세히' : '간략히'),
          ),
        ],
      ),
    );
  }
}

class _BreakRow extends StatelessWidget {
  const _BreakRow({required this.duration});

  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final text = duration.inHours > 0
        ? '${duration.inHours}시간 ${duration.inMinutes.remainder(60)}분'
        : '${duration.inMinutes}분';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.space2),
      child: Row(
        children: <Widget>[
          const Expanded(child: Divider()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space3),
            child: Row(
              children: <Widget>[
                Text(
                  '휴식 시간 $text',
                  style: AppTextStyles.caption.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Expanded(child: Divider()),
        ],
      ),
    );
  }
}

class _ParticipantPreview extends StatelessWidget {
  const _ParticipantPreview({required this.participants});

  final List<String> participants;

  @override
  Widget build(BuildContext context) {
    if (participants.isEmpty) {
      return Text('아직 참여자가 없습니다.', style: AppTextStyles.body);
    }
    return Wrap(
      spacing: AppSpacing.space2,
      runSpacing: AppSpacing.space2,
      children: participants
          .map(
            (name) =>
                Chip(label: Text(name), visualDensity: VisualDensity.compact),
          )
          .toList(),
    );
  }
}
