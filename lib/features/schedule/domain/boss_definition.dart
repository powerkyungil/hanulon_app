class BossDefinition {
  const BossDefinition({
    required this.id,
    required this.type,
    required this.region,
    required this.boss,
    required this.cooldownHours,
    this.timeText,
    this.days = const <String>[],
    this.color,
    this.sortOrder = 0,
    this.effectiveAt,
  });

  final int id;
  final String type;
  final String region;
  final String boss;
  final double cooldownHours;
  final String? timeText;
  final List<String> days;
  final String? color;
  final int sortOrder;

  /// 현재 고정 규칙(days·timeText)이 적용되기 시작한 시각(epoch ms).
  /// 서버가 길던처럼 규칙이 바뀌는 고정 일정에만 내려준다.
  final int? effectiveAt;

  bool get isFixed => type == '고정';

  String get label =>
      isFixed ? '$boss · ${timeText ?? '-'} · 고정' : '$boss · $region · $type';
}
