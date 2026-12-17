import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/api_paths.dart';
import '../../../core/network/api_client.dart';
import '../domain/invasion_server.dart';

abstract interface class InvasionServerRepository {
  /// 길드의 침공 서버 목록. slot 오름차순.
  Future<List<InvasionServer>> fetchAll();

  /// 비어 있는 가장 작은 번호로 서버를 만든다.
  Future<InvasionServer> create(String name);

  Future<InvasionServer> rename(int slot, String name);

  /// 서버의 현재 일정도 함께 지워진다. 1번 서버는 삭제할 수 없다.
  Future<void> delete(int slot);
}

class ApiInvasionServerRepository implements InvasionServerRepository {
  const ApiInvasionServerRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<List<InvasionServer>> fetchAll() {
    return _apiClient.get<List<InvasionServer>>(
      ApiPaths.invasionServers,
      decode: (data) {
        final payload = _envelopeData(data);
        if (payload is! List<dynamic>) {
          throw const FormatException('침공 서버 응답 형식이 올바르지 않습니다.');
        }
        return payload.map(_decodeServer).toList()
          ..sort((a, b) => a.slot.compareTo(b.slot));
      },
    );
  }

  @override
  Future<InvasionServer> create(String name) {
    return _apiClient.post<InvasionServer>(
      ApiPaths.invasionServers,
      data: <String, dynamic>{'name': name.trim()},
      decode: (data) => _decodeServer(_envelopeData(data)),
    );
  }

  @override
  Future<InvasionServer> rename(int slot, String name) {
    return _apiClient.patch<InvasionServer>(
      ApiPaths.invasionServer(slot),
      data: <String, dynamic>{'name': name.trim()},
      decode: (data) => _decodeServer(_envelopeData(data)),
    );
  }

  @override
  Future<void> delete(int slot) {
    return _apiClient.delete<void>(
      ApiPaths.invasionServer(slot),
      decode: (_) {},
    );
  }

  static Object? _envelopeData(Object? data) {
    if (data is Map<String, dynamic> && data.containsKey('data')) {
      return data['data'];
    }
    return data;
  }

  static InvasionServer _decodeServer(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('침공 서버 응답 형식이 올바르지 않습니다.');
    }
    final rawSlot = value['slot'];
    final slot = rawSlot is int ? rawSlot : int.tryParse('$rawSlot');
    final name = value['name']?.toString().trim() ?? '';
    if (slot == null || slot < 1 || slot > maxInvasionServers) {
      throw const FormatException('침공 서버 응답 형식이 올바르지 않습니다.');
    }
    return InvasionServer(
      slot: slot,
      name: name.isEmpty ? '$invasionBossType$slot' : name,
    );
  }
}

final invasionServerRepositoryProvider = Provider<InvasionServerRepository>((
  ref,
) {
  return ApiInvasionServerRepository(ref.watch(apiClientProvider));
});
