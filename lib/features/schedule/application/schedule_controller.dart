import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../characters/application/character_target_controller.dart';
import '../../boss_vote/application/boss_vote_controller.dart';
import '../data/schedule_repository.dart';
import '../domain/boss_schedule.dart';
import '../domain/schedule_overview.dart';

class ScheduleController extends AsyncNotifier<ScheduleOverview> {
  @override
  Future<ScheduleOverview> build() {
    final session = ref.watch(authControllerProvider).value;
    final selectedKey = ref.watch(selectedCharacterKeyProvider);
    final characterKey = requestedCharacterKey(session, selectedKey);
    final repository = ref.read(scheduleRepositoryProvider);
    if (repository case final CharacterAwareScheduleRepository aware) {
      return aware.fetchOverviewForCharacter(characterKey: characterKey);
    }
    return repository.fetchOverview();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() async {
      final session = ref.read(authControllerProvider).value;
      final selectedKey = ref.read(selectedCharacterKeyProvider);
      final characterKey = requestedCharacterKey(session, selectedKey);
      final repository = ref.read(scheduleRepositoryProvider);
      if (repository case final CharacterAwareScheduleRepository aware) {
        return aware.fetchOverviewForCharacter(characterKey: characterKey);
      }
      return repository.fetchOverview();
    });
  }

  Future<void> cut(BossSchedule schedule) async {
    await ref.read(scheduleRepositoryProvider).cut(schedule);
    await refresh();
    _invalidateBossVotes();
  }

  Future<void> create(BossSchedule schedule) async {
    await ref.read(scheduleRepositoryProvider).createSchedules(<BossSchedule>[
      schedule,
    ]);
    await refresh();
    _invalidateBossVotes();
  }

  Future<void> createMany(List<BossSchedule> schedules) async {
    await ref.read(scheduleRepositoryProvider).createSchedules(schedules);
    await refresh();
    _invalidateBossVotes();
  }

  Future<void> saveParticipationTargets(Set<int> bossDefinitionIds) async {
    await ref
        .read(scheduleRepositoryProvider)
        .saveParticipationTargets(bossDefinitionIds);
    await refresh();
    _invalidateBossVotes();
  }

  Future<void> mung(BossSchedule schedule) async {
    await ref.read(scheduleRepositoryProvider).mung(schedule);
    await refresh();
    _invalidateBossVotes();
  }

  Future<void> deleteSchedule(int id) async {
    await ref.read(scheduleRepositoryProvider).deleteSchedule(id);
    await refresh();
    _invalidateBossVotes();
  }

  Future<void> deleteAll() async {
    await ref.read(scheduleRepositoryProvider).deleteAll();
    await refresh();
    _invalidateBossVotes();
  }

  Future<bool> toggleParticipation(BossSchedule schedule) async {
    final session = ref.read(authControllerProvider).value;
    final selectedKey = ref.read(selectedCharacterKeyProvider);
    final characterKey = requestedCharacterKey(session, selectedKey);
    final repository = ref.read(scheduleRepositoryProvider);
    final joined = switch (repository) {
      final CharacterAwareScheduleRepository aware =>
        await aware.toggleParticipationForCharacter(
          schedule,
          characterKey: characterKey,
        ),
      _ => await repository.toggleParticipation(schedule),
    };
    await refresh();
    return joined;
  }

  /// 보스 목록(고정 일정 규칙 포함)이 바뀐 뒤 목록·일정·투표를 다시 불러온다.
  Future<void> reloadBossCatalog() async {
    ref.invalidate(bossDefinitionsProvider);
    await refresh();
    _invalidateBossVotes();
  }

  void _invalidateBossVotes() {
    ref.invalidate(bossVoteControllerProvider);
  }
}

final scheduleControllerProvider =
    AsyncNotifierProvider<ScheduleController, ScheduleOverview>(
      ScheduleController.new,
    );
