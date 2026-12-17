import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../auth/application/auth_controller.dart';
import '../../boss_vote/application/boss_vote_controller.dart';
import '../data/invasion_server_repository.dart';
import '../domain/invasion_server.dart';
import 'schedule_controller.dart';

class InvasionServerController extends AsyncNotifier<List<InvasionServer>> {
  @override
  Future<List<InvasionServer>> build() {
    final userId = ref.watch(
      authControllerProvider.select((state) => state.value?.userId),
    );
    if (userId == null) {
      return Future<List<InvasionServer>>.value(const <InvasionServer>[]);
    }
    return ref.read(invasionServerRepositoryProvider).fetchAll();
  }

  Future<InvasionServer> create(String name) async {
    final created = await ref
        .read(invasionServerRepositoryProvider)
        .create(name);
    await _reloadAfterChange();
    return created;
  }

  Future<InvasionServer> rename(int slot, String name) async {
    final renamed = await ref
        .read(invasionServerRepositoryProvider)
        .rename(slot, name);
    await _reloadAfterChange();
    return renamed;
  }

  Future<void> delete(int slot) async {
    await ref.read(invasionServerRepositoryProvider).delete(slot);
    await _reloadAfterChange();
  }

  /// 서버 이름과 서버별 일정이 바뀌므로 서버 목록·일정·투표를 모두 다시 불러온다.
  Future<void> _reloadAfterChange() async {
    state = await AsyncValue.guard(
      ref.read(invasionServerRepositoryProvider).fetchAll,
    );
    ref.invalidate(scheduleControllerProvider);
    ref.invalidate(bossVoteControllerProvider);
  }
}

final invasionServerControllerProvider =
    AsyncNotifierProvider<InvasionServerController, List<InvasionServer>>(
      InvasionServerController.new,
    );

/// 침공 서버 API 오류를 사용자에게 보여 줄 한국어 문구로 바꾼다.
String invasionServerErrorMessage(Object error) {
  if (error is! ApiException) return '침공 서버 요청을 처리하지 못했습니다.';
  return switch (error.code) {
    'INVASION_SERVER_LIMIT' => '침공 서버는 최대 $maxInvasionServers개까지 만들 수 있습니다.',
    'INVASION_SERVER_NAME_DUPLICATED' => '이미 같은 이름의 침공 서버가 있습니다.',
    'INVASION_SERVER_NAME_INVALID' =>
      '서버 이름은 공백을 제외하고 1~20자로, | 문자 없이 입력해 주세요.',
    'INVASION_SERVER_DEFAULT_REQUIRED' => '1번 서버는 삭제할 수 없습니다.',
    'INVASION_SERVER_NOT_FOUND' => '침공 서버를 찾을 수 없습니다. 목록을 새로고침해 주세요.',
    'INVASION_SERVER_NOT_ALLOWED' => '침공 보스에만 서버를 지정할 수 있습니다.',
    'FORBIDDEN' => '침공 서버는 길드장과 부길드장만 변경할 수 있습니다.',
    _ =>
      error.type == ApiErrorType.forbidden
          ? '침공 서버는 길드장과 부길드장만 변경할 수 있습니다.'
          : error.message,
  };
}
