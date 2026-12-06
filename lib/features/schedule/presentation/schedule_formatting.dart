import 'package:flutter/material.dart';

import '../../../app/theme/app_theme_palette.dart';

/// Text color and soft background for a boss type tag.
(Color, Color) bossTypeColors(AppThemePalette palette, String type) {
  return switch (type) {
    '본섭' => (palette.bossMain, palette.bossMainSoft),
    '침공' => (palette.bossInvasion, palette.bossInvasionSoft),
    '공통' => (palette.bossCommon, palette.bossCommonSoft),
    _ => (palette.bossFixed, palette.bossFixedSoft),
  };
}

/// `mm:ss` under an hour, `h시간 m분` above it.
String countdownLabel(Duration duration) {
  if (duration.isNegative || duration == Duration.zero) return '곧 시작';
  if (duration.inHours > 0) {
    return '${duration.inHours}시간 ${duration.inMinutes.remainder(60)}분';
  }
  final minutes = duration.inMinutes.toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

/// Minute-level label for screen readers so the countdown is not announced
/// every second.
String remainingSemanticsLabel(Duration duration) {
  if (duration.isNegative || duration == Duration.zero) return '곧 시작';
  if (duration.inHours > 0) {
    return '${duration.inHours}시간 ${duration.inMinutes.remainder(60)}분';
  }
  return '${duration.inMinutes + 1}분 이내';
}
