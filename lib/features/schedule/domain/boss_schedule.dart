import 'invasion_server.dart';

class BossSchedule {
  const BossSchedule({
    required this.id,
    required this.bossDefinitionId,
    required this.type,
    required this.region,
    required this.boss,
    required this.spawnTime,
    required this.isMung,
    this.isFixed = false,
    this.invasionServer,
    this.invasionServerName,
  });

  final int? id;
  final int? bossDefinitionId;
  final String type;
  final String region;
  final String boss;
  final int spawnTime;
  final bool isMung;
  final bool isFixed;

  /// 침공 서버 번호(1~5). 침공이 아니거나 서버를 생략한 경우 null이며,
  /// 생략한 침공 일정은 백엔드가 1번 서버로 처리한다.
  final int? invasionServer;

  /// 침공 서버 이름. 삭제된 서버면 null이다.
  final String? invasionServerName;

  bool get isInvasion => type == invasionBossType;

  /// 화면에 표시할 침공 서버 이름. 침공이 아니거나 서버 정보가 없으면 null.
  String? get invasionServerLabel => invasionServerDisplayName(
    slot: isInvasion ? invasionServer : null,
    name: invasionServerName,
  );

  BossSchedule withBossDefinitionId(int value) {
    return copyWith(bossDefinitionId: value);
  }

  BossSchedule copyWith({
    int? bossDefinitionId,
    int? invasionServer,
    String? invasionServerName,
  }) {
    return BossSchedule(
      id: id,
      bossDefinitionId: bossDefinitionId ?? this.bossDefinitionId,
      type: type,
      region: region,
      boss: boss,
      spawnTime: spawnTime,
      isMung: isMung,
      isFixed: isFixed,
      invasionServer: invasionServer ?? this.invasionServer,
      invasionServerName: invasionServerName ?? this.invasionServerName,
    );
  }

  /// 일정 응답에는 voteKey가 없으므로 백엔드 규칙대로 만든다.
  /// 1번 서버와 침공이 아닌 보스는 `type|region|boss|spawnTime`,
  /// 침공 2~5번 서버는 `침공#<slot>|region|boss|spawnTime`이다.
  String get voteKey {
    final server = invasionServer;
    final typeKey = isInvasion && server != null && server > 1
        ? '$invasionBossType#$server'
        : type;
    return '$typeKey|$region|$boss|$spawnTime';
  }

  /// 같은 보스라도 침공 서버마다 일정이 따로 있으므로 보스 정의와 서버를 함께 쓴다.
  /// 1번 서버와 서버 미지정은 같은 키를 쓴다.
  String get definitionServerKey =>
      invasionServerKey(bossDefinitionId, isInvasion ? invasionServer : null);
}
