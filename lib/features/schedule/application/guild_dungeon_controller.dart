import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/guild_dungeon_repository.dart';
import '../domain/guild_dungeon_setting.dart';
import 'schedule_controller.dart';

class GuildDungeonController extends AsyncNotifier<GuildDungeonSetting?> {
  @override
  Future<GuildDungeonSetting?> build() {
    final userId = ref.watch(
      authControllerProvider.select((state) => state.value?.userId),
    );
    if (userId == null) return Future<GuildDungeonSetting?>.value();
    return ref.read(guildDungeonRepositoryProvider).fetch();
  }

  /// 저장 후 보스 목록과 일정을 다시 불러와 바뀐 규칙을 바로 반영한다.
  Future<GuildDungeonSetting> save({
    required int dayOfWeek,
    required String timeText,
  }) async {
    final saved = await ref
        .read(guildDungeonRepositoryProvider)
        .save(dayOfWeek: dayOfWeek, timeText: timeText);
    state = AsyncData(saved);
    await ref.read(scheduleControllerProvider.notifier).reloadBossCatalog();
    return saved;
  }
}

final guildDungeonControllerProvider =
    AsyncNotifierProvider<GuildDungeonController, GuildDungeonSetting?>(
      GuildDungeonController.new,
    );
