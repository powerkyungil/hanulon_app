import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_radii.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_palette.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/permissions/role_guard.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/status_tag.dart';
import '../../auth/application/auth_controller.dart';
import '../application/guild_dungeon_controller.dart';
import '../domain/guild_dungeon_setting.dart';

/// 운영진(길드장·부길드장)이 주 1회 길던의 요일과 시각을 정하는 화면.
class GuildDungeonSettingsScreen extends ConsumerStatefulWidget {
  const GuildDungeonSettingsScreen({super.key});

  @override
  ConsumerState<GuildDungeonSettingsScreen> createState() =>
      _GuildDungeonSettingsScreenState();
}

class _GuildDungeonSettingsScreenState
    extends ConsumerState<GuildDungeonSettingsScreen> {
  static const _title = '길던 일정';

  bool _didApply = false;
  int? _dayOfWeek;
  TimeOfDay? _time;
  bool _isSaving = false;
  String? _formError;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider);
    if (session.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final current = session.value;
    if (current == null ||
        current.isDelegated ||
        !RoleGuard.canManageGuildDungeon(current.role)) {
      return Scaffold(
        appBar: AppBar(title: const Text(_title)),
        body: EmptyView(
          title: '운영진 전용 메뉴예요',
          message: current?.isDelegated == true
              ? '부주 계정에서는 길던 일정을 설정할 수 없습니다.'
              : '길던 요일과 시각은 길드장과 부길드장만 설정할 수 있습니다.',
          icon: Icons.lock_outline_rounded,
        ),
      );
    }

    final setting = ref.watch(guildDungeonControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text(_title)),
      body: setting.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(
          message: error is ApiException ? error.message : '길던 설정을 불러오지 못했습니다.',
          onRetry: () {
            _didApply = false;
            ref.invalidate(guildDungeonControllerProvider);
          },
        ),
        data: (value) {
          if (!_didApply) {
            _didApply = true;
            _dayOfWeek = value?.dayOfWeek;
            _time = value == null ? null : _parseTime(value.timeText);
          }
          return _buildContent(value);
        },
      ),
    );
  }

  Widget _buildContent(GuildDungeonSetting? saved) {
    final palette = context.appPalette;
    final scheme = Theme.of(context).colorScheme;
    final timeText = _time == null ? null : _formatTimeText(_time!);
    final hasChanges =
        _dayOfWeek != null &&
        timeText != null &&
        (saved == null ||
            saved.dayOfWeek != _dayOfWeek ||
            saved.timeText != timeText);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.space2,
        AppSpacing.screenHorizontal,
        AppSpacing.space8,
      ),
      children: <Widget>[
        AppCard(
          emphasized: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(child: Text('현재 설정', style: AppTextStyles.caption)),
                  StatusTag(
                    label: saved == null ? '미설정' : '설정됨',
                    foregroundColor: saved == null
                        ? scheme.onSurfaceVariant
                        : palette.primaryText,
                    backgroundColor: saved == null
                        ? palette.surfaceSubtle
                        : palette.primarySoft,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.space2),
              Text(
                saved?.summary ?? '아직 설정하지 않았어요',
                style: AppTextStyles.cardTitle,
              ),
              const SizedBox(height: AppSpacing.space1),
              Text(
                saved == null
                    ? '설정하기 전에는 일정과 투표에 길던이 표시되지 않습니다.'
                    : '길드원 모두의 일정과 투표에 이 시각으로 표시됩니다.',
                style: AppTextStyles.caption.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.space6),
        Text('요일', style: AppTextStyles.sectionTitle),
        const SizedBox(height: AppSpacing.space3),
        Wrap(
          spacing: AppSpacing.space2,
          runSpacing: AppSpacing.space2,
          children: <Widget>[
            for (var day = 1; day <= 7; day++)
              ChoiceChip(
                label: Text(GuildDungeonSetting.dayLabels[day - 1]),
                selected: _dayOfWeek == day,
                onSelected: _isSaving
                    ? null
                    : (_) => setState(() {
                        _dayOfWeek = day;
                        _formError = null;
                      }),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.space6),
        Text('시각', style: AppTextStyles.sectionTitle),
        const SizedBox(height: AppSpacing.space3),
        Material(
          color: palette.surfaceSubtle,
          borderRadius: BorderRadius.circular(AppRadii.control),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            key: const ValueKey<String>('guild-dungeon-time'),
            enabled: !_isSaving,
            minTileHeight: 56,
            leading: const Icon(Icons.schedule_rounded),
            title: Text(
              _time == null ? '시각을 선택해 주세요' : _displayTime(_time!),
              style: _time == null
                  ? AppTextStyles.body.copyWith(color: scheme.onSurfaceVariant)
                  : AppTextStyles.bodyStrong,
            ),
            subtitle: const Text('한국 시각 기준', style: AppTextStyles.caption),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickTime,
          ),
        ),
        const SizedBox(height: AppSpacing.space4),
        Text(
          '저장하면 다음 회차부터 바뀐 요일·시각이 적용됩니다. 지난 회차와 투표 기록은 그대로 남습니다.',
          style: AppTextStyles.caption.copyWith(color: scheme.onSurfaceVariant),
        ),
        if (_formError != null) ...<Widget>[
          const SizedBox(height: AppSpacing.space3),
          Text(
            _formError!,
            style: AppTextStyles.label.copyWith(color: palette.danger),
          ),
        ],
        const SizedBox(height: AppSpacing.space6),
        AppButton(
          label: saved == null ? '길던 일정 설정' : '변경 저장',
          expand: true,
          isBusy: _isSaving,
          onPressed: hasChanges && !_isSaving ? _save : null,
        ),
      ],
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 21, minute: 0),
      helpText: '길던 시각 선택',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _time = picked;
      _formError = null;
    });
  }

  Future<void> _save() async {
    final day = _dayOfWeek;
    final time = _time;
    if (day == null || time == null) return;
    setState(() {
      _isSaving = true;
      _formError = null;
    });
    try {
      final saved = await ref
          .read(guildDungeonControllerProvider.notifier)
          .save(dayOfWeek: day, timeText: _formatTimeText(time));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('길던 일정을 저장했습니다. ${saved.summary}')),
      );
    } catch (error) {
      if (!mounted) return;
      // 실패하면 선택한 값은 그대로 두고 안내만 보여 준다.
      setState(() {
        _formError = error is ApiException
            ? error.message
            : '길던 일정을 저장하지 못했습니다.';
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  static TimeOfDay? _parseTime(String value) {
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  static String _formatTimeText(TimeOfDay time) =>
      '${_two(time.hour)}:${_two(time.minute)}:00';

  static String _displayTime(TimeOfDay time) =>
      '${_two(time.hour)}:${_two(time.minute)}';
}
