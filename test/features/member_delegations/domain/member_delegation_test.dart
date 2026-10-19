import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/features/auth/domain/session.dart';
import 'package:odin_guild_app/features/member_delegations/domain/member_delegation.dart';

void main() {
  test('회원 부주 세션 JSON은 MEMBER_DEPUTY와 대상 캐릭터를 보존한다', () {
    final session = MemberDelegationSession.fromJson(<String, dynamic>{
      'token': 'delegated-token',
      'guildId': 1,
      'ownerUserId': 10,
      'ownerUsername': 'owner',
      'ownerNickname': '대상회원',
      'deputyUserId': 20,
      'deputyUsername': 'deputy',
      'deputyNickname': '부주회원',
      'activeCharacter': <String, dynamic>{
        'characterKey': 'ALTERNATE:10',
        'characterType': 'ALTERNATE',
        'ownerUserId': 10,
        'ownerNickname': '대상회원',
        'characterName': '대상 부캐',
        'mainClass': '클래스',
        'combatPower': 200000,
      },
      'principalType': 'MEMBER_DEPUTY',
    });

    expect(session.principalType, SessionPrincipalType.memberDeputy);
    expect(session.ownerUserId, 10);
    expect(session.deputyUserId, 20);
    expect(session.activeCharacter?.characterKey, 'ALTERNATE:10');
  });
}
