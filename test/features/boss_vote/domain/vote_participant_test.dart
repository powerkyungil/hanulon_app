import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/features/boss_vote/domain/vote_participant.dart';

void main() {
  test('MEMBER_DEPUTY 행위자는 기존 DEPUTY와 다른 라벨을 사용한다', () {
    const memberDeputy = VoteActor(
      accountType: 'MEMBER_DEPUTY',
      accountId: 20,
      nickname: '부주회원',
    );
    const deputy = VoteActor(
      accountType: 'DEPUTY',
      accountId: 30,
      nickname: '공용부주',
    );

    expect(memberDeputy.isMemberDeputy, isTrue);
    expect(memberDeputy.isDelegated, isTrue);
    expect(memberDeputy.label, '회원 부주');
    expect(deputy.isMemberDeputy, isFalse);
    expect(deputy.label, '부주 계정');
  });
}
