/// 길드별 길던 요일·시각 설정. 주 1회, 요일 하나와 한국 시각 하나로 구성된다.
class GuildDungeonSetting {
  const GuildDungeonSetting({
    required this.id,
    required this.dayOfWeek,
    required this.timeText,
    required this.effectiveAt,
  });

  /// 서버 계약의 요일 순서(월=1 … 일=7)와 같은 순서의 표시 이름.
  static const dayLabels = <String>['월', '화', '수', '목', '금', '토', '일'];

  final int id;

  /// 1(월요일)부터 7(일요일)까지.
  final int dayOfWeek;

  /// 한국 시각 `HH:mm:ss`.
  final String timeText;

  /// 이 설정이 적용되기 시작한 시각(epoch ms). 이전 회차는 당시 설정을 따른다.
  final int effectiveAt;

  String get dayLabel => dayLabels[dayOfWeek - 1];

  /// `21:30:00` → `21:30`. 초가 0이 아니면 그대로 보여 준다.
  String get displayTime => formatTime(timeText);

  String get summary => '매주 $dayLabel요일 $displayTime';

  static String formatTime(String timeText) {
    final parts = timeText.split(':');
    if (parts.length == 3 && parts[2] == '00') return '${parts[0]}:${parts[1]}';
    return timeText;
  }
}
