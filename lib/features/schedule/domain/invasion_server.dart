const invasionBossType = '침공';

/// 길드별 침공 서버 개수 상한.
const maxInvasionServers = 5;

/// 1번 서버는 기본 서버로 삭제할 수 없다.
const defaultInvasionServerSlot = 1;

class InvasionServer {
  const InvasionServer({required this.slot, required this.name});

  final int slot;
  final String name;

  bool get isDefault => slot == defaultInvasionServerSlot;

  @override
  bool operator ==(Object other) =>
      other is InvasionServer && other.slot == slot && other.name == name;

  @override
  int get hashCode => Object.hash(slot, name);
}

/// 서버 이름을 표시용으로 만든다. 삭제된 서버(이름 없음)는 `침공<번호>`로 표시한다.
String? invasionServerDisplayName({required int? slot, required String? name}) {
  if (slot == null) return null;
  final trimmed = name?.trim() ?? '';
  return trimmed.isEmpty ? '$invasionBossType$slot' : trimmed;
}

/// `bossDefinitionId`와 침공 서버를 묶은 키. 1번 서버와 미지정은 기존 키와 같다.
String invasionServerKey(Object? bossDefinitionId, int? invasionServer) {
  final server = invasionServer;
  return server != null && server > 1
      ? '$bossDefinitionId:s$server'
      : '$bossDefinitionId';
}

/// 로컬 알림과 FCM 중복 제거에 쓰는 occurrence 키.
/// 2~5번 서버만 `s<n>`을 붙여 기존 키와 호환한다.
String bossOccurrenceKey({
  required int bossDefinitionId,
  required int? invasionServer,
  required int spawnTime,
  required int leadSeconds,
}) {
  return '${invasionServerKey(bossDefinitionId, invasionServer)}'
      ':$spawnTime:$leadSeconds';
}

/// 침공 서버 이름 규칙: 공백을 잘라낸 뒤 1~20자, `|` 금지.
String? validateInvasionServerName(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '서버 이름을 입력해 주세요.';
  if (trimmed.length > 20) return '서버 이름은 20자 이내로 입력해 주세요.';
  if (trimmed.contains('|')) return '서버 이름에는 | 문자를 쓸 수 없습니다.';
  return null;
}
