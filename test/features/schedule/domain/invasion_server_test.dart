import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/core/config/api_paths.dart';
import 'package:odin_guild_app/features/schedule/domain/boss_schedule.dart';
import 'package:odin_guild_app/features/schedule/domain/invasion_server.dart';

BossSchedule _schedule({
  String type = '침공',
  int? invasionServer,
  String? invasionServerName,
}) {
  return BossSchedule(
    id: 1,
    bossDefinitionId: 7,
    type: type,
    region: '미드가르드',
    boss: '파르바',
    spawnTime: 1787461500000,
    isMung: false,
    invasionServer: invasionServer,
    invasionServerName: invasionServerName,
  );
}

void main() {
  group('BossSchedule.voteKey', () {
    test('침공 1번 서버는 기존 형식을 유지한다', () {
      expect(
        _schedule(invasionServer: 1, invasionServerName: '강글').voteKey,
        '침공|미드가르드|파르바|1787461500000',
      );
      expect(
        _schedule().voteKey,
        '침공|미드가르드|파르바|1787461500000',
        reason: '서버를 생략한 침공 일정은 1번 서버로 처리된다.',
      );
    });

    test('침공 2~5번 서버는 침공#<slot> 접두사를 쓴다', () {
      expect(
        _schedule(invasionServer: 2, invasionServerName: '빵글').voteKey,
        '침공#2|미드가르드|파르바|1787461500000',
      );
      expect(
        _schedule(invasionServer: 5).voteKey,
        '침공#5|미드가르드|파르바|1787461500000',
      );
    });

    test('침공이 아닌 보스는 서버 값이 있어도 기존 형식을 쓴다', () {
      expect(
        _schedule(type: '본섭', invasionServer: 3).voteKey,
        '본섭|미드가르드|파르바|1787461500000',
      );
    });

    test('2번 서버 voteKey를 경로에 넣을 때 #을 인코딩한다', () {
      final path = ApiPaths.voteParticipation(
        _schedule(invasionServer: 2).voteKey,
      );
      expect(path, contains('%23'));
      expect(path, isNot(contains('#')));
    });
  });

  test('서버 이름이 없으면 침공<번호>로 표시하고 침공이 아니면 표시하지 않는다', () {
    expect(_schedule(invasionServer: 3).invasionServerLabel, '침공3');
    expect(
      _schedule(
        invasionServer: 2,
        invasionServerName: '빵글',
      ).invasionServerLabel,
      '빵글',
    );
    expect(_schedule(type: '본섭').invasionServerLabel, isNull);
    expect(_schedule().invasionServerLabel, isNull);
  });

  test('보스 정의·서버 키는 2번 이상 서버만 구분한다', () {
    expect(_schedule().definitionServerKey, '7');
    expect(_schedule(invasionServer: 1).definitionServerKey, '7');
    expect(_schedule(invasionServer: 2).definitionServerKey, '7:s2');
    expect(_schedule(type: '본섭', invasionServer: 2).definitionServerKey, '7');
  });

  test('occurrence 키는 2번 이상 서버에만 s<n>을 붙여 기존 키와 호환한다', () {
    expect(
      bossOccurrenceKey(
        bossDefinitionId: 7,
        invasionServer: null,
        spawnTime: 1787461500000,
        leadSeconds: 300,
      ),
      '7:1787461500000:300',
    );
    expect(
      bossOccurrenceKey(
        bossDefinitionId: 7,
        invasionServer: 1,
        spawnTime: 1787461500000,
        leadSeconds: 300,
      ),
      '7:1787461500000:300',
    );
    expect(
      bossOccurrenceKey(
        bossDefinitionId: 7,
        invasionServer: 2,
        spawnTime: 1787461500000,
        leadSeconds: 60,
      ),
      '7:s2:1787461500000:60',
    );
  });

  test('서버 이름은 공백을 잘라 1~20자이며 | 를 쓸 수 없다', () {
    expect(validateInvasionServerName(' 강글 '), isNull);
    expect(validateInvasionServerName('   '), isNotNull);
    expect(validateInvasionServerName('가' * 21), isNotNull);
    expect(validateInvasionServerName('가' * 20), isNull);
    expect(validateInvasionServerName('강|글'), isNotNull);
  });
}
