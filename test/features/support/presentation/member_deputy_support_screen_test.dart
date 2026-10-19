import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/app/theme/app_theme.dart';
import 'package:odin_guild_app/features/auth/application/auth_controller.dart';
import 'package:odin_guild_app/features/auth/domain/session.dart';
import 'package:odin_guild_app/features/auth/domain/user_role.dart';
import 'package:odin_guild_app/features/deputy/domain/deputy_character.dart';
import 'package:odin_guild_app/features/support/application/support_controller.dart';
import 'package:odin_guild_app/features/support/domain/support_request.dart';
import 'package:odin_guild_app/features/support/presentation/support_screen.dart';

void main() {
  testWidgets('손지원 화면에서 대리 대상·캐릭터와 로그인 회원을 구분해 표시한다', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_MemberDeputyAuthController.new),
          supportOverviewProvider.overrideWith(_EmptySupportController.new),
        ],
        child: MaterialApp(
          theme: AppTheme.iconPurple,
          home: const SupportScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('회원 부주 모드'), findsOneWidget);
    expect(find.textContaining('대상회원 · 대상 본캐 (본캐)'), findsOneWidget);
    expect(find.text('현재 로그인한 회원 부주회원'), findsOneWidget);
    expect(find.text('대상·캐릭터 변경'), findsOneWidget);
    expect(find.text('부주 종료'), findsOneWidget);
  });
}

class _MemberDeputyAuthController extends AuthController {
  @override
  Future<Session?> build() async => Session(
    accessToken: 'delegated-token',
    userId: 20,
    username: 'deputy',
    nickname: '부주회원',
    role: UserRole.member,
    principalType: SessionPrincipalType.memberDeputy,
    activeCharacter: const DeputyCharacter(
      characterKey: 'MAIN:10',
      characterType: 'MAIN',
      ownerUserId: 10,
      ownerNickname: '대상회원',
      characterName: '대상 본캐',
      mainClass: '전사',
      combatPower: 100000,
    ),
    ownerUserId: 10,
    ownerUsername: 'owner',
    ownerNickname: '대상회원',
    deputyUserId: 20,
    deputyUsername: 'deputy',
    deputyNickname: '부주회원',
  );
}

class _EmptySupportController extends SupportController {
  @override
  Future<SupportOverview> build() async => SupportOverview(
    requests: const <SupportRequest>[],
    synchronizedAt: DateTime(2026, 10, 7),
  );
}
