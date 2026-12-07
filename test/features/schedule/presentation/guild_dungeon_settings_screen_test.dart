import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:odin_guild_app/app/theme/app_theme.dart';
import 'package:odin_guild_app/core/network/api_exception.dart';
import 'package:odin_guild_app/features/auth/application/auth_controller.dart';
import 'package:odin_guild_app/features/auth/domain/session.dart';
import 'package:odin_guild_app/features/auth/domain/user_role.dart';
import 'package:odin_guild_app/features/more/presentation/more_screen.dart';
import 'package:odin_guild_app/features/schedule/application/schedule_controller.dart';
import 'package:odin_guild_app/features/schedule/data/guild_dungeon_repository.dart';
import 'package:odin_guild_app/features/schedule/domain/guild_dungeon_setting.dart';
import 'package:odin_guild_app/features/schedule/domain/schedule_overview.dart';
import 'package:odin_guild_app/features/schedule/presentation/guild_dungeon_settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('운영진은 현재 설정을 보고 요일을 바꿔 저장하면 일정을 다시 불러온다', (tester) async {
    final repository = _FakeGuildDungeonRepository(
      initial: const GuildDungeonSetting(
        id: 105,
        dayOfWeek: 1,
        timeText: '21:30:00',
        effectiveAt: 1,
      ),
    );
    final scheduleController = _FakeScheduleController();
    await tester.pumpWidget(
      _buildScreen(
        role: UserRole.admin,
        repository: repository,
        scheduleController: scheduleController,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('매주 월요일 21:30'), findsOneWidget);
    expect(find.text('21:30'), findsOneWidget);
    final saveButton = find.widgetWithText(FilledButton, '변경 저장');
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);

    await tester.tap(find.widgetWithText(ChoiceChip, '수'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);

    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(repository.saved, (3, '21:30:00'));
    expect(scheduleController.reloadCount, 1);
    expect(find.text('매주 수요일 21:30'), findsOneWidget);
    expect(find.text('길던 일정을 저장했습니다. 매주 수요일 21:30'), findsOneWidget);
  });

  testWidgets('미설정 길드는 안내를 보여 주고 요일과 시각을 고르기 전에는 저장할 수 없다', (tester) async {
    final repository = _FakeGuildDungeonRepository();
    await tester.pumpWidget(
      _buildScreen(role: UserRole.master, repository: repository),
    );
    await tester.pumpAndSettle();

    expect(find.text('아직 설정하지 않았어요'), findsOneWidget);
    expect(find.text('설정하기 전에는 일정과 투표에 길던이 표시되지 않습니다.'), findsOneWidget);
    final saveButton = find.widgetWithText(FilledButton, '길던 일정 설정');
    await tester.tap(find.widgetWithText(ChoiceChip, '토'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey<String>('guild-dungeon-time')));
    await tester.pumpAndSettle();
    expect(find.text('길던 시각 선택'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('21:00'), findsOneWidget);
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(repository.saved, (6, '21:00:00'));
  });

  testWidgets('저장에 실패하면 서버 메시지를 보여 주고 선택한 값을 유지한다', (tester) async {
    final repository = _FakeGuildDungeonRepository(
      initial: const GuildDungeonSetting(
        id: 105,
        dayOfWeek: 1,
        timeText: '21:30:00',
        effectiveAt: 1,
      ),
      saveError: _apiError(400, 'VALIDATION_ERROR', '요일을 확인해 주세요.'),
    );
    await tester.pumpWidget(
      _buildScreen(role: UserRole.admin, repository: repository),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, '금'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '변경 저장'));
    await tester.pumpAndSettle();

    expect(find.text('요일을 확인해 주세요.'), findsOneWidget);
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '금')).selected,
      isTrue,
    );
    expect(find.text('매주 월요일 21:30'), findsOneWidget);
  });

  testWidgets('일반 길드원에게는 설정 화면 대신 운영진 전용 안내를 보여 준다', (tester) async {
    final repository = _FakeGuildDungeonRepository();
    await tester.pumpWidget(
      _buildScreen(role: UserRole.member, repository: repository),
    );
    await tester.pumpAndSettle();

    expect(find.text('운영진 전용 메뉴예요'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(repository.fetchCount, 0);
  });

  testWidgets('부주 계정에는 길던 설정을 열지 않고 안내를 보여 준다', (tester) async {
    final repository = _FakeGuildDungeonRepository();
    await tester.pumpWidget(
      _buildScreen(
        role: UserRole.deputy,
        principalType: SessionPrincipalType.deputy,
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('부주 계정에서는 길던 일정을 설정할 수 없습니다.'), findsOneWidget);
    expect(repository.fetchCount, 0);
  });

  for (final (role, visible) in <(UserRole, bool)>[
    (UserRole.master, true),
    (UserRole.admin, true),
    (UserRole.member, false),
  ]) {
    testWidgets('더보기의 길던 일정 메뉴는 ${role.label}에게 ${visible ? '보인다' : '숨긴다'}', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/more',
        routes: <RouteBase>[
          GoRoute(path: '/more', builder: (_, _) => const MoreScreen()),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _FakeAuthController(role),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.iconPurple,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final menu = find.text('길던 일정', skipOffstage: false);
      expect(menu, visible ? findsOneWidget : findsNothing);
    });
  }
}

Widget _buildScreen({
  required UserRole role,
  required _FakeGuildDungeonRepository repository,
  SessionPrincipalType principalType = SessionPrincipalType.user,
  _FakeScheduleController? scheduleController,
}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(
        () => _FakeAuthController(role, principalType: principalType),
      ),
      guildDungeonRepositoryProvider.overrideWithValue(repository),
      scheduleControllerProvider.overrideWith(
        () => scheduleController ?? _FakeScheduleController(),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.iconPurple,
      home: const GuildDungeonSettingsScreen(),
    ),
  );
}

ApiException _apiError(int status, String code, String message) {
  final options = RequestOptions(
    path: '/api/v1/guild/fixed-schedules/guild-dungeon',
  );
  return ApiException.fromDio(
    DioException(
      requestOptions: options,
      type: DioExceptionType.badResponse,
      response: Response<Object?>(
        requestOptions: options,
        statusCode: status,
        data: <String, dynamic>{'code': code, 'message': message},
      ),
    ),
  );
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(
    this.role, {
    this.principalType = SessionPrincipalType.user,
  });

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

class _FakeGuildDungeonRepository implements GuildDungeonRepository {
  _FakeGuildDungeonRepository({this.initial, this.saveError});

  final GuildDungeonSetting? initial;
  final Object? saveError;
  int fetchCount = 0;
  (int, String)? saved;

  @override
  Future<GuildDungeonSetting?> fetch() async {
    fetchCount++;
    return initial;
  }

  @override
  Future<GuildDungeonSetting> save({
    required int dayOfWeek,
    required String timeText,
  }) async {
    if (saveError != null) throw saveError!;
    saved = (dayOfWeek, timeText);
    return GuildDungeonSetting(
      id: 105,
      dayOfWeek: dayOfWeek,
      timeText: timeText,
      effectiveAt: 2,
    );
  }
}

class _FakeScheduleController extends ScheduleController {
  int reloadCount = 0;

  @override
  Future<ScheduleOverview> build() async => throw UnimplementedError();

  @override
  Future<void> reloadBossCatalog() async => reloadCount++;
}
