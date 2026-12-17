import 'dart:convert';

import '../../schedule/domain/invasion_server.dart';

/// 침공 서버 이름이 있으면 FCM과 같이 `[강글] ` 접두사를 붙인다.
String bossNotificationBody(String message, String? invasionServerName) {
  final server = invasionServerName?.trim() ?? '';
  return server.isEmpty ? message : '[$server] $message';
}

class BossPushPayload {
  const BossPushPayload({
    required this.notificationKey,
    required this.guildId,
    required this.scheduleId,
    required this.bossDefinitionId,
    required this.bossType,
    required this.region,
    required this.boss,
    required this.spawnTime,
    required this.leadSeconds,
    this.invasionServer,
    this.invasionServerName,
  });

  static const type = 'BOSS_SCHEDULE';
  static const supportedLeadSeconds = <int>{300, 60, 0};

  final String notificationKey;
  final int? guildId;
  final int? scheduleId;
  final int bossDefinitionId;
  final String bossType;
  final String region;
  final String boss;
  final int spawnTime;
  final int leadSeconds;

  /// 침공 서버 번호. 침공이 아니면 null.
  final int? invasionServer;

  /// 침공 서버 이름. 침공이 아니거나 이름이 없으면 null.
  final String? invasionServerName;

  /// 2~5번 서버만 `s<n>`을 붙여 기존 키와 호환한다.
  String get occurrenceKey => bossOccurrenceKey(
    bossDefinitionId: bossDefinitionId,
    invasionServer: invasionServer,
    spawnTime: spawnTime,
    leadSeconds: leadSeconds,
  );

  /// 화면에 표시할 침공 서버 이름. 삭제된 서버는 `침공<번호>`.
  String? get invasionServerLabel =>
      invasionServerDisplayName(slot: invasionServer, name: invasionServerName);

  String get scheduleLocation => Uri(
    path: '/schedule',
    queryParameters: <String, String>{
      'bossDefinitionId': '$bossDefinitionId',
      'spawnTime': '$spawnTime',
      if (invasionServer case final server? when server > 1)
        'invasionServer': '$server',
    },
  ).toString();

  Map<String, String> toData() => <String, String>{
    'type': type,
    'notificationKey': notificationKey,
    'guildId': guildId?.toString() ?? '',
    'scheduleId': scheduleId?.toString() ?? '',
    'bossDefinitionId': '$bossDefinitionId',
    'bossType': bossType,
    'region': region,
    'boss': boss,
    'spawnTime': '$spawnTime',
    'leadSeconds': '$leadSeconds',
    'invasionServer': invasionServer?.toString() ?? '',
    'invasionServerName': invasionServerName ?? '',
  };

  String toJsonPayload() => jsonEncode(toData());

  static BossPushPayload? tryParse(Map<String, dynamic> data) {
    if (data['type']?.toString() != type) return null;
    final notificationKey = data['notificationKey']?.toString().trim() ?? '';
    final bossDefinitionId = int.tryParse(
      data['bossDefinitionId']?.toString() ?? '',
    );
    final spawnTime = int.tryParse(data['spawnTime']?.toString() ?? '');
    final leadSeconds = int.tryParse(data['leadSeconds']?.toString() ?? '');
    if (notificationKey.isEmpty ||
        bossDefinitionId == null ||
        bossDefinitionId <= 0 ||
        spawnTime == null ||
        spawnTime <= 0 ||
        leadSeconds == null ||
        !supportedLeadSeconds.contains(leadSeconds)) {
      return null;
    }

    return BossPushPayload(
      notificationKey: notificationKey,
      guildId: _optionalPositiveInt(data['guildId']),
      scheduleId: _optionalPositiveInt(data['scheduleId']),
      bossDefinitionId: bossDefinitionId,
      bossType: data['bossType']?.toString() ?? '',
      region: data['region']?.toString() ?? '',
      boss: data['boss']?.toString() ?? '',
      spawnTime: spawnTime,
      leadSeconds: leadSeconds,
      invasionServer: _optionalPositiveInt(data['invasionServer']),
      invasionServerName: _nullableString(data['invasionServerName']),
    );
  }

  static String? _nullableString(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  static BossPushPayload? tryParseJson(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded case final Map<String, dynamic> data) {
        return tryParse(data);
      }
    } catch (_) {
      // Invalid notification payloads are ignored without exposing their data.
    }
    return null;
  }

  static int? _optionalPositiveInt(Object? value) {
    final parsed = int.tryParse(value?.toString() ?? '');
    return parsed != null && parsed > 0 ? parsed : null;
  }
}
