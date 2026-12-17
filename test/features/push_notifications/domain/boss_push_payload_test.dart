import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/features/push_notifications/domain/boss_push_payload.dart';

void main() {
  const data = <String, String>{
    'type': 'BOSS_SCHEDULE',
    'notificationKey': 'boss:1:7:1787461500000:300',
    'guildId': '1',
    'scheduleId': '',
    'bossDefinitionId': '7',
    'bossType': '고정',
    'region': '미드가르드',
    'boss': '파르바',
    'spawnTime': '1787461500000',
    'leadSeconds': '300',
  };

  test('고정 보스 payload는 빈 scheduleId 대신 정의 ID와 출현 시각을 사용한다', () {
    final payload = BossPushPayload.tryParse(data);

    expect(payload, isNotNull);
    expect(payload?.scheduleId, isNull);
    expect(payload?.bossDefinitionId, 7);
    expect(payload?.spawnTime, 1787461500000);
    expect(payload?.occurrenceKey, '7:1787461500000:300');
    expect(
      payload?.scheduleLocation,
      '/schedule?bossDefinitionId=7&spawnTime=1787461500000',
    );
  });

  test('지원하지 않는 leadSeconds 또는 다른 type은 무시한다', () {
    expect(
      BossPushPayload.tryParse(<String, String>{...data, 'leadSeconds': '30'}),
      isNull,
    );
    expect(
      BossPushPayload.tryParse(<String, String>{...data, 'type': 'NOTICE'}),
      isNull,
    );
  });

  test('로컬 알림 payload JSON을 탭 데이터로 복원한다', () {
    final original = BossPushPayload.tryParse(data)!;
    final restored = BossPushPayload.tryParseJson(original.toJsonPayload());

    expect(restored?.notificationKey, original.notificationKey);
    expect(restored?.bossDefinitionId, original.bossDefinitionId);
    expect(restored?.spawnTime, original.spawnTime);
  });

  test('침공 서버 필드를 파싱하고 2번 이상 서버만 occurrence 키를 구분한다', () {
    final payload = BossPushPayload.tryParse(<String, String>{
      ...data,
      'notificationKey': 'boss:1:7:s2:1787461500000:300',
      'bossType': '침공',
      'invasionServer': '2',
      'invasionServerName': '빵글',
    })!;

    expect(payload.invasionServer, 2);
    expect(payload.invasionServerName, '빵글');
    expect(payload.invasionServerLabel, '빵글');
    expect(payload.occurrenceKey, '7:s2:1787461500000:300');
    expect(
      payload.scheduleLocation,
      '/schedule?bossDefinitionId=7&spawnTime=1787461500000&invasionServer=2',
    );

    final first = BossPushPayload.tryParse(<String, String>{
      ...data,
      'bossType': '침공',
      'invasionServer': '1',
      'invasionServerName': '강글',
    })!;
    expect(first.occurrenceKey, '7:1787461500000:300');

    final restored = BossPushPayload.tryParseJson(payload.toJsonPayload())!;
    expect(restored.invasionServer, 2);
    expect(restored.invasionServerName, '빵글');
  });

  test('침공이 아닌 payload는 빈 침공 서버 값을 null로 처리한다', () {
    final payload = BossPushPayload.tryParse(<String, String>{
      ...data,
      'invasionServer': '',
      'invasionServerName': '',
    })!;

    expect(payload.invasionServer, isNull);
    expect(payload.invasionServerName, isNull);
    expect(payload.invasionServerLabel, isNull);
    expect(payload.toData()['invasionServer'], '');
  });

  test('로컬 알림 문구에 서버 이름 접두사를 붙인다', () {
    expect(
      bossNotificationBody('침공 파르바 5분 전입니다.', '강글'),
      '[강글] 침공 파르바 5분 전입니다.',
    );
    expect(bossNotificationBody('본섭 파르바 5분 전입니다.', null), '본섭 파르바 5분 전입니다.');
  });
}
