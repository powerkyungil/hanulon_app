import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/features/auth/domain/session.dart';
import 'package:odin_guild_app/features/auth/domain/user_role.dart';
import 'package:odin_guild_app/features/deputy/domain/deputy_character.dart';

DeputyCharacter _character(int ownerUserId, String key) => DeputyCharacter(
  characterKey: key,
  characterType: 'MAIN',
  ownerUserId: ownerUserId,
  ownerNickname: 'owner$ownerUserId',
  characterName: 'char$key',
  mainClass: '전사',
  combatPower: 100,
);

Session _session({
  SessionPrincipalType type = SessionPrincipalType.user,
  DeputyCharacter? character,
  String token = 'token',
}) => Session(
  accessToken: token,
  userId: 7,
  username: 'member',
  nickname: '회원',
  role: UserRole.member,
  principalType: type,
  activeCharacter: character,
  ownerUserId: character?.ownerUserId,
);

void main() {
  test('기본 세션과 회원 부주 세션은 데이터 범위가 다르다', () {
    final primary = _session();
    final deputy = _session(
      type: SessionPrincipalType.memberDeputy,
      character: _character(11, 'a'),
    );

    expect(primary.dataScopeKey, isNot(deputy.dataScopeKey));
  });

  test('부주 대상 회원이나 캐릭터를 바꾸면 데이터 범위가 바뀐다', () {
    final first = _session(
      type: SessionPrincipalType.memberDeputy,
      character: _character(11, 'a'),
    );
    final otherCharacter = _session(
      type: SessionPrincipalType.memberDeputy,
      character: _character(11, 'b'),
    );
    final otherOwner = _session(
      type: SessionPrincipalType.memberDeputy,
      character: _character(12, 'a'),
    );

    expect(first.dataScopeKey, isNot(otherCharacter.dataScopeKey));
    expect(first.dataScopeKey, isNot(otherOwner.dataScopeKey));
  });

  test('토큰만 갱신되면 데이터 범위는 그대로다', () {
    expect(
      _session(token: 'old').dataScopeKey,
      _session(token: 'new').dataScopeKey,
    );
  });
}
