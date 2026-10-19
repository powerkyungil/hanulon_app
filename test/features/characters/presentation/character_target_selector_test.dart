import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/app/theme/app_theme.dart';
import 'package:odin_guild_app/features/auth/application/auth_controller.dart';
import 'package:odin_guild_app/features/auth/domain/alternate_character.dart';
import 'package:odin_guild_app/features/auth/domain/session.dart';
import 'package:odin_guild_app/features/auth/domain/user_role.dart';
import 'package:odin_guild_app/features/deputy/domain/deputy_character.dart';
import 'package:odin_guild_app/features/characters/presentation/character_target_selector.dart';
import 'package:odin_guild_app/features/members/application/members_controller.dart';
import 'package:odin_guild_app/features/members/domain/guild_member.dart';
import 'package:odin_guild_app/features/members/domain/member_equipment.dart';

void main() {
  testWidgets('투표 캐릭터 선택은 닉네임만 표시하고 내부 ID를 숨긴다', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_MemberAuthController.new),
          membersControllerProvider.overrideWith(_MembersController.new),
        ],
        child: MaterialApp(
          theme: AppTheme.darkBlue,
          home: const Scaffold(body: CharacterTargetSelector()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('로그인 닉네임'), findsOneWidget);
    expect(find.text('private-login-id'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('character-target-selector')),
    );
    await tester.pumpAndSettle();

    expect(find.text('대상 캐릭터 선택'), findsOneWidget);
    expect(find.text('소유자 닉네임 · 부캐 · 부캐 클래스'), findsOneWidget);
    expect(find.text('private-login-id'), findsNothing);
    expect(find.text('ALTERNATE:2048'), findsNothing);

    await tester.tap(find.text('부캐 닉네임'));
    await tester.pumpAndSettle();

    expect(find.text('부캐 닉네임'), findsOneWidget);
    expect(find.text('소유자 닉네임 · 부캐'), findsOneWidget);
    expect(find.text('private-login-id'), findsNothing);
    expect(find.text('ALTERNATE:2048'), findsNothing);
    expect(find.text('2048'), findsNothing);
  });

  testWidgets('회원 부주 모드에서는 중복 참여 캐릭터 박스를 숨긴다', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_MemberDeputyAuthController.new),
        ],
        child: MaterialApp(
          theme: AppTheme.darkBlue,
          home: const Scaffold(body: CharacterTargetSelector()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('character-target-selector')),
      findsNothing,
    );
    expect(find.text('참여 캐릭터'), findsNothing);
  });
}

class _MemberAuthController extends AuthController {
  @override
  Future<Session?> build() async => const Session(
    accessToken: 'test-token',
    userId: 1,
    username: 'private-login-id',
    nickname: '로그인 닉네임',
    role: UserRole.member,
  );
}

class _MemberDeputyAuthController extends AuthController {
  @override
  Future<Session?> build() async => const Session(
    accessToken: 'member-deputy-token',
    userId: 1,
    username: 'private-login-id',
    nickname: '부주 회원 닉네임',
    role: UserRole.member,
    principalType: SessionPrincipalType.memberDeputy,
    ownerUserId: 2048,
    ownerNickname: '소유자 닉네임',
    deputyUserId: 1,
    deputyUsername: 'private-login-id',
    deputyNickname: '부주 회원 닉네임',
    activeCharacter: DeputyCharacter(
      characterKey: 'MAIN:2048',
      characterType: 'MAIN',
      ownerUserId: 2048,
      ownerNickname: '소유자 닉네임',
      characterName: '본캐 닉네임',
      mainClass: '클래스명',
      combatPower: 100000,
    ),
  );
}

class _MembersController extends MembersController {
  @override
  Future<List<GuildMember>> build() async => const <GuildMember>[
    GuildMember(
      id: 2048,
      username: 'private-login-id',
      role: UserRole.member,
      nickname: '소유자 닉네임',
      occupation: '마법사',
      mainClass: '클래스명',
      combatPower: 100000,
      maxCritRate: 0,
      maxCritResist: 0,
      statusEffectAccuracy: 0,
      equipment: <String, MemberEquipment>{},
      activeSkills: <String, String>{},
      passiveSkills: <String, String>{},
      alternateCharacters: <AlternateCharacter>[
        AlternateCharacter(characterName: '부캐 닉네임', mainClass: '부캐 클래스'),
      ],
    ),
  ];
}
