import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_palette.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/session.dart';
import '../../boss_vote/application/boss_vote_controller.dart';
import '../../content_groups/application/content_group_controller.dart';
import '../../deputy/domain/deputy_character.dart';
import '../../schedule/application/schedule_controller.dart';
import '../../support/application/support_controller.dart';
import '../data/member_delegation_repository.dart';
import '../domain/member_delegation.dart';
import '../../../core/widgets/app_bottom_sheet.dart';

Future<void> showMemberDeputyTargetPicker({
  required BuildContext context,
  required Session session,
}) {
  return showAppBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => MemberDeputyTargetPickerSheet(session: session),
  );
}

class MemberDeputyTargetPickerSheet extends ConsumerStatefulWidget {
  const MemberDeputyTargetPickerSheet({required this.session, super.key});

  final Session session;

  @override
  ConsumerState<MemberDeputyTargetPickerSheet> createState() =>
      _MemberDeputyTargetPickerSheetState();
}

class _MemberDeputyTargetPickerSheetState
    extends ConsumerState<MemberDeputyTargetPickerSheet> {
  late CancelToken _targetCancelToken;
  late Future<List<MemberDelegationTarget>> _targetsFuture;
  CancelToken? _sessionCancelToken;
  String? _switchingCharacterKey;
  int _sessionRevision = 0;

  @override
  void initState() {
    super.initState();
    _targetCancelToken = CancelToken();
    _targetsFuture = _fetchTargets(_targetCancelToken);
  }

  @override
  void dispose() {
    _sessionRevision++;
    _targetCancelToken.cancel('부주 대상 선택 화면을 닫았습니다.');
    _sessionCancelToken?.cancel('부주 세션 전환을 취소했습니다.');
    super.dispose();
  }

  Future<List<MemberDelegationTarget>> _fetchTargets(CancelToken token) {
    return ref
        .read(memberDelegationRepositoryProvider)
        .fetchTargets(cancelToken: token);
  }

  void _refreshTargets() {
    _targetCancelToken.cancel('새로운 대상 목록 요청으로 교체되었습니다.');
    final token = CancelToken();
    setState(() {
      _targetCancelToken = token;
      _targetsFuture = _fetchTargets(token);
    });
  }

  Future<void> _switchTo(
    MemberDelegationTarget owner,
    DeputyCharacter character,
  ) async {
    if (_switchingCharacterKey != null) return;
    final revision = ++_sessionRevision;
    final cancelToken = CancelToken();
    final selectionKey = '${owner.ownerUserId}:${character.characterKey}';
    _sessionCancelToken = cancelToken;
    setState(() => _switchingCharacterKey = selectionKey);
    try {
      final response = await ref
          .read(memberDelegationRepositoryProvider)
          .createSession(
            ownerUserId: owner.ownerUserId,
            characterKey: character.characterKey.toString(),
            cancelToken: cancelToken,
          );
      if (!mounted || revision != _sessionRevision || cancelToken.isCancelled) {
        return;
      }
      await ref
          .read(authControllerProvider.notifier)
          .startMemberDeputySession(response, selectedCharacter: character);
      if (!mounted || revision != _sessionRevision) return;
      ref.invalidate(scheduleControllerProvider);
      ref.invalidate(bossVoteControllerProvider);
      ref.invalidate(supportOverviewProvider);
      ref.invalidate(contentGroupOverviewProvider);
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted || revision != _sessionRevision || cancelToken.isCancelled) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(_messageFor(error))));
    } finally {
      if (mounted && revision == _sessionRevision) {
        setState(() => _switchingCharacterKey = null);
      }
      if (identical(_sessionCancelToken, cancelToken)) {
        _sessionCancelToken = null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final character = widget.session.activeCharacter;
    return PopScope(
      canPop: _switchingCharacterKey == null,
      child: FractionallySizedBox(
        heightFactor: .86,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                0,
                AppSpacing.screenHorizontal,
                AppSpacing.space3,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          '대상·캐릭터 전환',
                          style: AppTextStyles.sectionTitle,
                        ),
                        const SizedBox(height: AppSpacing.space1),
                        Text(
                          '기본 회원 ${widget.session.actualNickname} · 현재 ${widget.session.ownerNickname ?? '대상 회원'} ${character?.displayName ?? ''}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.label.copyWith(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _switchingCharacterKey == null
                        ? _refreshTargets
                        : null,
                    tooltip: '대상 목록 새로고침',
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenHorizontal,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.space3),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.info_outline_rounded, color: palette.accent),
                      const SizedBox(width: AppSpacing.space2),
                      Expanded(
                        child: Text(
                          '대상과 캐릭터는 기본 회원 세션으로 확인한 뒤 새 부주 세션으로 전환합니다.',
                          style: AppTextStyles.caption,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.space3),
            Expanded(
              child: FutureBuilder<List<MemberDelegationTarget>>(
                future: _targetsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return ErrorView(
                      title:
                          snapshot.error is ApiException &&
                              (snapshot.error! as ApiException).type ==
                                  ApiErrorType.forbidden
                          ? '권한 오류'
                          : '대상 목록을 불러오지 못했어요',
                      message: _messageFor(snapshot.error!),
                      onRetry: _refreshTargets,
                    );
                  }
                  final targets =
                      snapshot.data ?? const <MemberDelegationTarget>[];
                  final entries = <_TargetEntry>[
                    for (final owner in targets)
                      for (final character in owner.characters)
                        _TargetEntry(owner: owner, character: character),
                  ];
                  if (entries.isEmpty) {
                    return const EmptyView(
                      title: '전환할 대상이 없어요',
                      message: '나에게 등록된 활성 부주 관계와 캐릭터가 없습니다.',
                      icon: Icons.switch_account_outlined,
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      AppSpacing.space2,
                      AppSpacing.screenHorizontal,
                      AppSpacing.space6,
                    ),
                    itemCount: entries.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.space2),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final key =
                          '${entry.owner.ownerUserId}:${entry.character.characterKey}';
                      final isCurrent =
                          widget.session.ownerUserId ==
                              entry.owner.ownerUserId &&
                          widget.session.activeCharacterKey ==
                              entry.character.characterKey;
                      final busy = _switchingCharacterKey != null;
                      return AppCard(
                        key: ValueKey<String>('member-deputy-target-$key'),
                        onTap: busy
                            ? null
                            : () => _switchTo(entry.owner, entry.character),
                        borderColor: isCurrent
                            ? Theme.of(context).colorScheme.primary
                            : null,
                        child: Row(
                          children: <Widget>[
                            Icon(
                              entry.character.isAlternate
                                  ? Icons.person_add_alt_1_outlined
                                  : Icons.person_outline_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: AppSpacing.space3),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    entry.character.displayName,
                                    style: AppTextStyles.cardTitle,
                                  ),
                                  const SizedBox(height: AppSpacing.space1),
                                  Text(
                                    '${entry.owner.ownerNickname} · ${entry.character.typeLabel}${entry.character.mainClass.isEmpty ? '' : ' · ${entry.character.mainClass}'}',
                                    style: AppTextStyles.caption,
                                  ),
                                  const SizedBox(height: AppSpacing.space1),
                                  Text(
                                    '전투력 ${NumberFormat.decimalPattern('ko_KR').format(entry.character.combatPower)}',
                                    style: AppTextStyles.caption.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isCurrent)
                              Text(
                                '사용 중',
                                style: AppTextStyles.caption.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            else if (_switchingCharacterKey == key)
                              const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            else
                              const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _messageFor(Object error) {
    if (error is ApiException) {
      if (error.type == ApiErrorType.forbidden) {
        return '회원 부주 대상이나 캐릭터를 조회할 권한이 없습니다.';
      }
      if (error.type == ApiErrorType.unauthorized) {
        return '기본 회원 세션이 만료되었습니다. 다시 로그인해 주세요.';
      }
      return error.message;
    }
    if (error is FormatException) return error.message;
    return '대상 목록이나 부주 세션을 처리하지 못했습니다. 다시 시도해 주세요.';
  }
}

class _TargetEntry {
  const _TargetEntry({required this.owner, required this.character});

  final MemberDelegationTarget owner;
  final DeputyCharacter character;
}
