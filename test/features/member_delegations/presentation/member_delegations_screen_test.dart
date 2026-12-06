import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/app/theme/app_theme.dart';
import 'package:odin_guild_app/features/auth/application/auth_controller.dart';
import 'package:odin_guild_app/features/auth/domain/session.dart';
import 'package:odin_guild_app/features/auth/domain/user_role.dart';
import 'package:odin_guild_app/features/member_delegations/application/member_delegation_controller.dart';
import 'package:odin_guild_app/features/member_delegations/domain/member_delegation.dart';
import 'package:odin_guild_app/features/member_delegations/presentation/member_delegations_screen.dart';
import 'package:odin_guild_app/features/more/presentation/more_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('owned와 received 부주 관계를 화면에 표시한다', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_MemberAuthController.new),
          memberDelegationsControllerProvider.overrideWith(
            _FakeMemberDelegationsController.new,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.iconPurple,
          home: const MemberDelegationsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('내가 지정한 부주'), findsOneWidget);
    expect(find.text('지정한 부주'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('나에게 지정된 부주'),
      -320,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('나에게 지정된 부주'), findsOneWidget);
    expect(find.text('부주로 접속'), findsOneWidget);
    expect(find.text('대상회원'), findsOneWidget);
    expect(find.text('@owner'), findsNothing);
  });

  testWidgets('MASTER와 ADMIN에는 회원 부주 관리 메뉴를 노출하지 않는다', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AdminAuthController.new),
        ],
        child: MaterialApp(
          theme: AppTheme.iconPurple,
          home: const MoreScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('회원 부주 관리'), findsNothing);
  });
}

class _MemberAuthController extends AuthController {
  @override
  Future<Session?> build() async => const Session(
    accessToken: 'primary-token',
    userId: 20,
    username: 'deputy',
    nickname: '부주회원',
    role: UserRole.member,
  );
}

class _AdminAuthController extends AuthController {
  @override
  Future<Session?> build() async => const Session(
    accessToken: 'admin-token',
    userId: 1,
    username: 'admin',
    nickname: '운영진',
    role: UserRole.admin,
  );
}

class _FakeMemberDelegationsController extends MemberDelegationsController {
  @override
  Future<MemberDelegationLists> build() async => MemberDelegationLists(
    owned: <MemberDelegation>[
      MemberDelegation(
        id: 1,
        guildId: 1,
        ownerUserId: 20,
        ownerUsername: 'deputy',
        ownerNickname: '부주회원',
        deputyUserId: 30,
        deputyUsername: 'deputy2',
        deputyNickname: '지정한 부주',
        isActive: true,
        createdAt: DateTime(2026, 10, 7),
        updatedAt: DateTime(2026, 10, 7),
        revokedAt: null,
      ),
    ],
    received: <MemberDelegation>[
      MemberDelegation(
        id: 2,
        guildId: 1,
        ownerUserId: 10,
        ownerUsername: 'owner',
        ownerNickname: '대상회원',
        deputyUserId: 20,
        deputyUsername: 'deputy',
        deputyNickname: '부주회원',
        isActive: true,
        createdAt: DateTime(2026, 10, 7),
        updatedAt: DateTime(2026, 10, 7),
        revokedAt: null,
      ),
    ],
  );
}
