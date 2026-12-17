import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/app/theme/app_theme.dart';
import 'package:odin_guild_app/core/network/api_exception.dart';
import 'package:odin_guild_app/features/auth/application/auth_controller.dart';
import 'package:odin_guild_app/features/auth/domain/session.dart';
import 'package:odin_guild_app/features/auth/domain/user_role.dart';
import 'package:odin_guild_app/features/boss_vote/application/boss_vote_controller.dart';
import 'package:odin_guild_app/features/boss_vote/domain/vote_boss.dart';
import 'package:odin_guild_app/features/schedule/application/schedule_controller.dart';
import 'package:odin_guild_app/features/schedule/data/invasion_server_repository.dart';
import 'package:odin_guild_app/features/schedule/domain/invasion_server.dart';
import 'package:odin_guild_app/features/schedule/domain/schedule_overview.dart';
import 'package:odin_guild_app/features/schedule/presentation/invasion_servers_screen.dart';

const _addButton = ValueKey<String>('invasion-server-add');

ValueKey<String> _menu(int slot) =>
    ValueKey<String>('invasion-server-menu-$slot');

void main() {
  for (final (role, principalType, canManage)
      in <(UserRole, SessionPrincipalType, bool)>[
        (UserRole.master, SessionPrincipalType.user, true),
        (UserRole.admin, SessionPrincipalType.user, true),
        (UserRole.member, SessionPrincipalType.user, false),
        (UserRole.deputy, SessionPrincipalType.deputy, false),
      ]) {
    testWidgets(
      '${role.label}(${principalType.name})에게 관리 버튼을 ${canManage ? '보인다' : '숨긴다'}',
      (tester) async {
        final repository = _FakeInvasionServerRepository();
        await tester.pumpWidget(
          _buildScreen(
            role: role,
            principalType: principalType,
            repository: repository,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('강글'), findsOneWidget);
        expect(find.text('빵글'), findsOneWidget);
        expect(
          find.byKey(_addButton),
          canManage ? findsOneWidget : findsNothing,
        );
        expect(find.byKey(_menu(1)), canManage ? findsOneWidget : findsNothing);
        expect(find.byKey(_menu(2)), canManage ? findsOneWidget : findsNothing);
        expect(find.text(canManage ? '관리 가능' : '조회 전용'), findsOneWidget);
      },
    );
  }

  testWidgets('1번 서버 메뉴에는 삭제가 없고 다른 서버에는 있다', (tester) async {
    await tester.pumpWidget(
      _buildScreen(
        role: UserRole.master,
        repository: _FakeInvasionServerRepository(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(_menu(1)));
    await tester.pumpAndSettle();
    expect(find.text('이름 변경'), findsOneWidget);
    expect(find.text('삭제'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(_menu(2)));
    await tester.pumpAndSettle();
    expect(find.text('삭제'), findsOneWidget);
  });

  testWidgets('삭제 확인에 현재 일정 삭제와 투표 이력 유지를 안내하고 목록·일정·투표를 다시 불러온다', (
    tester,
  ) async {
    final repository = _FakeInvasionServerRepository();
    final scheduleController = _FakeScheduleController();
    final voteController = _FakeBossVoteController();
    await tester.pumpWidget(
      _buildScreen(
        role: UserRole.admin,
        repository: repository,
        scheduleController: scheduleController,
        voteController: voteController,
      ),
    );
    await tester.pumpAndSettle();
    expect(scheduleController.buildCount, 0);

    await tester.tap(find.byKey(_menu(2)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();

    expect(find.text('"빵글" 서버를 삭제할까요?'), findsOneWidget);
    expect(find.textContaining('현재 침공 일정이 함께 삭제'), findsOneWidget);
    expect(find.textContaining('투표 이력과 참여 기록은 그대로 남습니다'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '삭제'));
    await tester.pumpAndSettle();

    expect(repository.deleted, <int>[2]);
    expect(find.text('빵글'), findsNothing);
    expect(find.text('"빵글" 서버를 삭제했습니다.'), findsOneWidget);
    expect(repository.fetchCount, 2);
  });

  testWidgets('서버가 5개면 추가 버튼을 비활성화한다', (tester) async {
    await tester.pumpWidget(
      _buildScreen(
        role: UserRole.master,
        repository: _FakeInvasionServerRepository(
          servers: <InvasionServer>[
            for (var slot = 1; slot <= 5; slot++)
              InvasionServer(slot: slot, name: '서버$slot'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(_addButton), 200);

    final button = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(_addButton),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
    expect(find.text('침공 서버는 최대 5개까지 만들 수 있어요.'), findsOneWidget);
  });

  testWidgets('추가에 실패하면 오류 코드 안내를 보여 주고 입력값을 유지한다', (tester) async {
    final repository = _FakeInvasionServerRepository(
      createError: const ApiException(
        type: ApiErrorType.validation,
        message: 'duplicated',
        statusCode: 409,
        code: 'INVASION_SERVER_NAME_DUPLICATED',
      ),
    );
    await tester.pumpWidget(
      _buildScreen(role: UserRole.master, repository: repository),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(_addButton));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('invasion-server-name-field')),
      '성울',
    );
    await tester.tap(find.widgetWithText(FilledButton, '추가'));
    await tester.pumpAndSettle();

    expect(find.text('이미 같은 이름의 침공 서버가 있습니다.'), findsOneWidget);
    expect(find.widgetWithText(TextField, '성울'), findsOneWidget);
  });
}

Widget _buildScreen({
  required UserRole role,
  required _FakeInvasionServerRepository repository,
  SessionPrincipalType principalType = SessionPrincipalType.user,
  _FakeScheduleController? scheduleController,
  _FakeBossVoteController? voteController,
}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(
        () => _FakeAuthController(role, principalType: principalType),
      ),
      invasionServerRepositoryProvider.overrideWithValue(repository),
      scheduleControllerProvider.overrideWith(
        () => scheduleController ?? _FakeScheduleController(),
      ),
      bossVoteControllerProvider.overrideWith(
        () => voteController ?? _FakeBossVoteController(),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.iconPurple,
      home: const InvasionServersScreen(),
    ),
  );
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(this.role, {required this.principalType});

  final UserRole role;
  final SessionPrincipalType principalType;

  @override
  Future<Session?> build() async {
    return Session(
      accessToken: 'test-token',
      userId: 1,
      username: 'tester',
      nickname: '테스터',
      role: role,
      principalType: principalType,
    );
  }
}

class _FakeInvasionServerRepository implements InvasionServerRepository {
  _FakeInvasionServerRepository({
    List<InvasionServer>? servers,
    this.createError,
  }) : _servers =
           servers ??
           <InvasionServer>[
             const InvasionServer(slot: 1, name: '강글'),
             const InvasionServer(slot: 2, name: '빵글'),
           ];

  final List<InvasionServer> _servers;
  final Object? createError;
  final List<int> deleted = <int>[];
  int fetchCount = 0;

  @override
  Future<List<InvasionServer>> fetchAll() async {
    fetchCount++;
    return List<InvasionServer>.of(_servers);
  }

  @override
  Future<InvasionServer> create(String name) async {
    if (createError != null) throw createError!;
    final server = InvasionServer(slot: _servers.length + 1, name: name);
    _servers.add(server);
    return server;
  }

  @override
  Future<InvasionServer> rename(int slot, String name) async {
    final index = _servers.indexWhere((server) => server.slot == slot);
    return _servers[index] = InvasionServer(slot: slot, name: name);
  }

  @override
  Future<void> delete(int slot) async {
    deleted.add(slot);
    _servers.removeWhere((server) => server.slot == slot);
  }
}

class _FakeScheduleController extends ScheduleController {
  int buildCount = 0;

  @override
  Future<ScheduleOverview> build() async {
    buildCount++;
    return ScheduleOverview(
      schedules: const [],
      participationTargetBossDefinitionIds: const <int>{},
      participantsByVoteKey: const <String, List<String>>{},
      closedVoteKeys: const <String>{},
      synchronizedAt: DateTime.utc(2026),
    );
  }
}

class _FakeBossVoteController extends BossVoteController {
  @override
  Future<List<VoteBoss>> build() async => const <VoteBoss>[];
}
