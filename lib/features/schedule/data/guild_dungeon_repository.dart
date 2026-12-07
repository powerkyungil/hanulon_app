import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/api_paths.dart';
import '../../../core/network/api_client.dart';
import '../domain/guild_dungeon_setting.dart';

abstract interface class GuildDungeonRepository {
  /// 설정하지 않은 길드는 null.
  Future<GuildDungeonSetting?> fetch();

  Future<GuildDungeonSetting> save({
    required int dayOfWeek,
    required String timeText,
  });
}

class ApiGuildDungeonRepository implements GuildDungeonRepository {
  ApiGuildDungeonRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<GuildDungeonSetting?> fetch() {
    return _apiClient.get<GuildDungeonSetting?>(
      ApiPaths.guildDungeonSchedule,
      decode: _decodeOptional,
    );
  }

  @override
  Future<GuildDungeonSetting> save({
    required int dayOfWeek,
    required String timeText,
  }) {
    return _apiClient.put<GuildDungeonSetting>(
      ApiPaths.guildDungeonSchedule,
      data: <String, dynamic>{'dayOfWeek': dayOfWeek, 'timeText': timeText},
      decode: (data) {
        final setting = _decodeOptional(data);
        if (setting == null) {
          throw const FormatException('길던 설정 응답 형식이 올바르지 않습니다.');
        }
        return setting;
      },
    );
  }

  static GuildDungeonSetting? _decodeOptional(Object? data) {
    if (data == null) return null;
    if (data is! Map<String, dynamic>) {
      throw const FormatException('길던 설정 응답 형식이 올바르지 않습니다.');
    }
    // v1 응답은 {"data": ...}로 감싸며, 미설정이면 data가 null이다.
    final Object? payload = data.containsKey('data') ? data['data'] : data;
    if (payload == null) return null;
    if (payload is! Map<String, dynamic>) {
      throw const FormatException('길던 설정 응답 형식이 올바르지 않습니다.');
    }
    final dayOfWeek = _int(payload['dayOfWeek']);
    final timeText = payload['timeText']?.toString().trim() ?? '';
    if (dayOfWeek == null ||
        dayOfWeek < 1 ||
        dayOfWeek > 7 ||
        timeText.isEmpty) {
      throw const FormatException('길던 설정 응답 형식이 올바르지 않습니다.');
    }
    return GuildDungeonSetting(
      id: _int(payload['id']) ?? 0,
      dayOfWeek: dayOfWeek,
      timeText: timeText,
      effectiveAt: _int(payload['effectiveAt']) ?? 0,
    );
  }

  static int? _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }
}

final guildDungeonRepositoryProvider = Provider<GuildDungeonRepository>((ref) {
  return ApiGuildDungeonRepository(ref.watch(apiClientProvider));
});
