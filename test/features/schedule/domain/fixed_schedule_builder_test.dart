import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/features/schedule/domain/boss_definition.dart';
import 'package:odin_guild_app/features/schedule/domain/fixed_schedule_builder.dart';

void main() {
  test('고정 일정은 서울 기준 오늘과 내일의 설정 요일에 생성한다', () {
    final now = DateTime.utc(2026, 8, 11, 3).millisecondsSinceEpoch;
    final schedules = FixedScheduleBuilder.build(
      definitions: const <BossDefinition>[
        BossDefinition(
          id: 1,
          type: '고정',
          region: '공통',
          boss: '고정 보스',
          cooldownHours: 0,
          timeText: '21:30:00',
          days: <String>['화', '수'],
        ),
      ],
      nowMilliseconds: now,
    );

    expect(schedules, hasLength(2));
    expect(schedules.every((item) => item.isFixed), isTrue);
    expect(
      schedules.first.spawnTime,
      DateTime.utc(2026, 8, 11, 12, 30).millisecondsSinceEpoch,
    );
    expect(
      schedules.last.spawnTime,
      DateTime.utc(2026, 8, 12, 12, 30).millisecondsSinceEpoch,
    );
  });

  test('30분보다 오래 지난 고정 일정은 목록에 다시 주입하지 않는다', () {
    final now = DateTime.utc(2026, 8, 11, 13, 1).millisecondsSinceEpoch;
    final schedules = FixedScheduleBuilder.build(
      definitions: const <BossDefinition>[
        BossDefinition(
          id: 1,
          type: '고정',
          region: '공통',
          boss: '지난 고정 보스',
          cooldownHours: 0,
          timeText: '21:30:00',
          days: <String>['화'],
        ),
      ],
      nowMilliseconds: now,
    );

    expect(schedules, isEmpty);
  });

  group('길던처럼 적용 시작 시각(effectiveAt)이 있는 고정 일정', () {
    // 2026-08-10(월) 21:30 KST = 12:30 UTC
    final mondaySpawn = DateTime.utc(
      2026,
      8,
      10,
      12,
      30,
    ).millisecondsSinceEpoch;
    final now = DateTime.utc(2026, 8, 10, 12, 40).millisecondsSinceEpoch;

    BossDefinition guildDungeon({required int effectiveAt}) => BossDefinition(
      id: 105,
      type: '고정',
      region: '공통',
      boss: '길던',
      cooldownHours: 0,
      timeText: '21:30:00',
      days: const <String>['월'],
      effectiveAt: effectiveAt,
    );

    test('적용 시작 이전 회차는 현재 규칙으로 만들지 않는다', () {
      final schedules = FixedScheduleBuilder.build(
        definitions: <BossDefinition>[
          // 21:35에 월요일 21:30으로 바꿨다면 오늘 21:30 회차는 이전 규칙의 회차다.
          guildDungeon(
            effectiveAt:
                mondaySpawn + const Duration(minutes: 5).inMilliseconds,
          ),
        ],
        nowMilliseconds: now,
      );

      expect(schedules, isEmpty);
    });

    test('적용 시작 이후 회차는 그대로 만든다', () {
      final schedules = FixedScheduleBuilder.build(
        definitions: <BossDefinition>[
          guildDungeon(
            effectiveAt: mondaySpawn - const Duration(days: 1).inMilliseconds,
          ),
        ],
        nowMilliseconds: now,
      );

      expect(schedules, hasLength(1));
      expect(schedules.single.boss, '길던');
      expect(schedules.single.bossDefinitionId, 105);
      expect(schedules.single.spawnTime, mondaySpawn);
    });

    test('적용 시작 시각과 같은 회차는 만든다', () {
      final schedules = FixedScheduleBuilder.build(
        definitions: <BossDefinition>[guildDungeon(effectiveAt: mondaySpawn)],
        nowMilliseconds: now,
      );

      expect(schedules, hasLength(1));
    });
  });
}
