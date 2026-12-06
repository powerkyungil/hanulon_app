import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:odin_guild_app/app/theme/app_theme.dart';
import 'package:odin_guild_app/features/auth/application/auth_controller.dart';
import 'package:odin_guild_app/features/auth/domain/session.dart';
import 'package:odin_guild_app/features/auth/domain/user_role.dart';
import 'package:odin_guild_app/features/boss_vote/data/boss_vote_repository.dart';
import 'package:odin_guild_app/features/boss_vote/domain/manual_vote_input.dart';
import 'package:odin_guild_app/features/boss_vote/domain/vote_boss.dart';
import 'package:odin_guild_app/features/home/presentation/home_screen.dart';
import 'package:odin_guild_app/features/notice/data/notice_repository.dart';
import 'package:odin_guild_app/features/notice/domain/notice_article.dart';
import 'package:odin_guild_app/features/notice/domain/notice_overview.dart';
import 'package:odin_guild_app/features/schedule/data/schedule_repository.dart';
import 'package:odin_guild_app/features/schedule/domain/boss_definition.dart';
import 'package:odin_guild_app/features/schedule/domain/boss_schedule.dart';
import 'package:odin_guild_app/features/schedule/domain/ocr_result.dart';
import 'package:odin_guild_app/features/schedule/domain/schedule_overview.dart';
import 'package:odin_guild_app/features/settings/data/settings_repository.dart';
import 'package:odin_guild_app/features/settings/domain/guild_invite.dart';
import 'package:odin_guild_app/features/settings/domain/guild_settings.dart';
import 'package:odin_guild_app/features/support/data/support_repository.dart';
import 'package:odin_guild_app/features/support/domain/support_request.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ko_KR'));

  testWidgets('홈 화면은 핵심 길드 정보를 표시한다', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FakeAuthController.new),
          scheduleRepositoryProvider.overrideWithValue(
            _FakeScheduleRepository(),
          ),
          bossVoteRepositoryProvider.overrideWithValue(
            _FakeBossVoteRepository(),
          ),
          noticeRepositoryProvider.overrideWithValue(_FakeNoticeRepository()),
          settingsRepositoryProvider.overrideWithValue(
            _FakeSettingsRepository(),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('다음 보스'), findsOneWidget);
    expect(find.text('예정된 일정이 없어요'), findsOneWidget);
    expect(find.text('오늘의 길드'), findsOneWidget);
    expect(find.text('아스가르드'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pump();

    expect(find.text('공지사항'), findsOneWidget);
  });

  testWidgets('참여 대상이 아닌 다음 보스는 버튼 하나만 두고 참여 인원을 숨긴다', (tester) async {
    await tester.pumpWidget(_buildHome(role: UserRole.member, isTarget: false));
    await tester.pumpAndSettle();

    expect(find.text('일정에서 확인'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, '일정'), findsNothing);
    expect(find.textContaining('참여 중'), findsNothing);
  });

  testWidgets('참여 대상인 다음 보스는 참여하기와 일정 버튼, 참여 인원을 표시한다', (tester) async {
    await tester.pumpWidget(_buildHome(role: UserRole.member, isTarget: true));
    await tester.pumpAndSettle();

    expect(find.text('참여하기'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, '일정'), findsOneWidget);
    expect(find.text('0명 참여 중'), findsOneWidget);
  });
}

Widget _buildHome({required UserRole role, required bool isTarget}) {
  final spawnTime = DateTime.now()
      .add(const Duration(hours: 2))
      .millisecondsSinceEpoch;
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(
        () => _FakeAuthController(role: role),
      ),
      scheduleRepositoryProvider.overrideWithValue(
        _FakeScheduleRepository(
          overview: ScheduleOverview(
            schedules: <BossSchedule>[
              BossSchedule(
                id: 1,
                bossDefinitionId: 7,
                type: '고정',
                region: '공통',
                boss: '정예몬스터',
                spawnTime: spawnTime,
                isMung: false,
              ),
            ],
            participationTargetBossDefinitionIds: isTarget
                ? const <int>{7}
                : const <int>{},
            participantsByVoteKey: const <String, List<String>>{},
            closedVoteKeys: const <String>{},
            synchronizedAt: DateTime(2026),
          ),
        ),
      ),
      bossVoteRepositoryProvider.overrideWithValue(_FakeBossVoteRepository()),
      noticeRepositoryProvider.overrideWithValue(_FakeNoticeRepository()),
      settingsRepositoryProvider.overrideWithValue(_FakeSettingsRepository()),
      supportRepositoryProvider.overrideWithValue(_FakeSupportRepository()),
    ],
    child: MaterialApp(theme: AppTheme.light, home: const HomeScreen()),
  );
}

class _FakeAuthController extends AuthController {
  _FakeAuthController({this.role = UserRole.unknown});

  final UserRole role;

  @override
  Future<Session?> build() async {
    return Session(
      accessToken: 'test-token',
      userId: 1,
      username: 'tester',
      nickname: '',
      role: role,
    );
  }
}

class _FakeScheduleRepository implements ScheduleRepository {
  _FakeScheduleRepository({this.overview});

  final ScheduleOverview? overview;

  @override
  Future<OcrAnalysis> analyzeScreenshot({
    required Uint8List bytes,
    required int templateId,
    required String contentType,
  }) async => const OcrAnalysis(fields: <OcrField>[]);

  @override
  Future<void> createBoss(BossDefinition definition) async {}

  @override
  Future<ScheduleOverview> fetchOverview() async {
    if (overview case final overview?) return overview;
    return ScheduleOverview(
      schedules: const <BossSchedule>[],
      participationTargetBossDefinitionIds: const <int>{},
      participantsByVoteKey: const <String, List<String>>{},
      closedVoteKeys: const <String>{},
      synchronizedAt: DateTime(2026),
    );
  }

  @override
  Future<List<BossDefinition>> fetchBossDefinitions() async =>
      const <BossDefinition>[];

  @override
  Future<void> createSchedules(List<BossSchedule> schedules) async {}

  @override
  Future<void> cut(BossSchedule schedule) async {}

  @override
  Future<void> deleteAll() async {}

  @override
  Future<void> deleteBoss(int id) async {}

  @override
  Future<void> deleteSchedule(int id) async {}

  @override
  Future<void> mung(BossSchedule schedule) async {}

  @override
  Future<List<OcrTemplate>> fetchOcrTemplates() async => const <OcrTemplate>[];

  @override
  Future<void> resetBosses() async {}

  @override
  Future<void> reorderBosses(List<BossDefinition> definitions) async {}

  @override
  Future<void> saveParticipationTargets(Set<int> bossDefinitionIds) async {}

  @override
  Future<bool> toggleParticipation(BossSchedule schedule) async => true;
}

class _FakeBossVoteRepository implements BossVoteRepository {
  @override
  Future<List<VoteBoss>> fetchVoteBosses() async => const <VoteBoss>[];

  @override
  Future<void> createManualVote(ManualVoteInput input) async {}

  @override
  Future<bool> toggleParticipation(VoteBoss voteBoss) async => true;
}

class _FakeNoticeRepository implements NoticeRepository {
  @override
  Future<NoticeOverview> fetchOverview() async {
    return const NoticeOverview(rules: [], priceGuides: [], bossControls: []);
  }

  @override
  Future<void> createArticle(
    NoticeArticleType type,
    NoticeArticleInput input,
  ) async {}

  @override
  Future<void> deleteArticle(NoticeArticleType type, int id) async {}

  @override
  Future<void> reorderRules(List<int> ids) async {}

  @override
  Future<void> updateArticle(
    NoticeArticleType type,
    int id,
    NoticeArticleInput input,
  ) async {}

  @override
  Future<void> updateBossControl({
    required String chapter,
    required String boss,
    required String status,
  }) async {}
}

class _FakeSettingsRepository implements SettingsRepository {
  @override
  Future<GuildSettings> fetchSettings() async {
    return const GuildSettings(
      guildName: '아스가르드',
      allowMemberCombatPowerEdit: true,
    );
  }

  @override
  Future<List<GuildInvite>> fetchInvites() async {
    return const <GuildInvite>[
      GuildInvite(code: 'TEST-CODE', role: UserRole.member),
    ];
  }

  @override
  Future<void> saveSettings(GuildSettings settings) async {}

  @override
  Future<GuildInvite> createInvite(
    UserRole role, {
    String customCode = '',
  }) async {
    return GuildInvite(
      code: customCode.isEmpty ? 'TEST-CODE' : customCode,
      role: role,
    );
  }
}

class _FakeSupportRepository implements SupportRepository {
  @override
  Future<List<SupportRequest>> fetchRequests() async =>
      const <SupportRequest>[];

  @override
  Future<void> createRequest(SupportRequestInput input) async {}

  @override
  Future<void> updateStatus(int requestId, SupportRequestStatus status) async {}

  @override
  Future<void> deleteRequest(int requestId) async {}

  @override
  Future<void> apply(int requestId, {String memo = ''}) async {}

  @override
  Future<void> cancelApplication(int requestId, int applicationId) async {}

  @override
  Future<void> selectApplication(int requestId, int applicationId) async {}
}
