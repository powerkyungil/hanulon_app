import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/theme/app_theme_palette.dart';
import '../../../core/permissions/role_guard.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/status_tag.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/user_role.dart';
import '../application/invasion_server_controller.dart';
import '../domain/invasion_server.dart';
import 'schedule_formatting.dart';

/// 침공 서버 목록. 모든 길드원과 부주가 조회하고, 길드장·부길드장만 추가·이름 변경·삭제한다.
class InvasionServersScreen extends ConsumerStatefulWidget {
  const InvasionServersScreen({super.key});

  @override
  ConsumerState<InvasionServersScreen> createState() =>
      _InvasionServersScreenState();
}

class _InvasionServersScreenState extends ConsumerState<InvasionServersScreen> {
  static const _title = '침공 서버';

  /// 삭제 중인 서버 번호. 처리 중인 행만 비활성화한다.
  int? _busySlot;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider).value;
    // 부주 계정은 역할과 관계없이 조회만 한다. 최종 권한 검사는 백엔드가 한다.
    final canManage =
        session != null &&
        !session.isDelegated &&
        RoleGuard.canManageInvasionServers(session.role);
    final servers = ref.watch(invasionServerControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(_title)),
      body: servers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(
          message: invasionServerErrorMessage(error),
          onRetry: () => ref.invalidate(invasionServerControllerProvider),
        ),
        data: (items) => RefreshIndicator(
          onRefresh: () => ref.refresh(invasionServerControllerProvider.future),
          child: _buildContent(
            items,
            canManage: canManage,
            role: session?.role ?? UserRole.unknown,
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    List<InvasionServer> servers, {
    required bool canManage,
    required UserRole role,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.appPalette;
    final isFull = servers.length >= maxInvasionServers;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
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
                  Expanded(
                    child: Text('사용 중인 서버', style: AppTextStyles.caption),
                  ),
                  StatusTag(
                    label: canManage ? '관리 가능' : '조회 전용',
                    foregroundColor: canManage
                        ? palette.primaryText
                        : scheme.onSurfaceVariant,
                    backgroundColor: canManage
                        ? palette.primarySoft
                        : palette.surfaceSubtle,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.space2),
              Text(
                '${servers.length} / $maxInvasionServers개',
                style: AppTextStyles.cardTitle,
              ),
              const SizedBox(height: AppSpacing.space1),
              Text(
                canManage
                    ? '침공 보스는 서버마다 일정이 따로 있어요. 이름을 바꿔도 기존 일정과 투표는 그대로 이어집니다.'
                    : '서버 추가와 이름 변경은 길드장과 부길드장만 할 수 있어요.',
                style: AppTextStyles.caption.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.space6),
        Text('서버 목록', style: AppTextStyles.sectionTitle),
        const SizedBox(height: AppSpacing.space3),
        if (servers.isEmpty)
          const EmptyView(
            title: '등록된 침공 서버가 없어요',
            message: '새로고침하거나 잠시 후 다시 확인해 주세요.',
          )
        else
          for (final server in servers)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.space2),
              child: _ServerRow(
                server: server,
                canManage: canManage,
                busy: _busySlot == server.slot,
                onRename: () => _rename(server, servers),
                onDelete: () => _delete(server),
              ),
            ),
        if (canManage) ...<Widget>[
          const SizedBox(height: AppSpacing.space4),
          AppButton(
            key: const ValueKey<String>('invasion-server-add'),
            label: '서버 추가',
            icon: Icons.add_rounded,
            expand: true,
            onPressed: isFull || _busySlot != null
                ? null
                : () => _create(servers),
          ),
          if (isFull) ...<Widget>[
            const SizedBox(height: AppSpacing.space2),
            Text(
              '침공 서버는 최대 $maxInvasionServers개까지 만들 수 있어요.',
              style: AppTextStyles.caption.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ],
    );
  }

  Future<void> _create(List<InvasionServer> servers) async {
    final created = await showDialog<InvasionServer>(
      context: context,
      builder: (_) => _ServerNameDialog(
        title: '침공 서버 추가',
        confirmLabel: '추가',
        initialName: '',
        existingNames: servers.map((server) => server.name).toSet(),
        onSubmit: ref.read(invasionServerControllerProvider.notifier).create,
      ),
    );
    if (created == null || !mounted) return;
    _showMessage('${created.slot}번 서버 "${created.name}"을(를) 추가했습니다.');
  }

  Future<void> _rename(
    InvasionServer server,
    List<InvasionServer> servers,
  ) async {
    final renamed = await showDialog<InvasionServer>(
      context: context,
      builder: (_) => _ServerNameDialog(
        title: '${server.slot}번 서버 이름 변경',
        confirmLabel: '저장',
        initialName: server.name,
        existingNames: servers
            .where((item) => item.slot != server.slot)
            .map((item) => item.name)
            .toSet(),
        onSubmit: (name) => ref
            .read(invasionServerControllerProvider.notifier)
            .rename(server.slot, name),
      ),
    );
    if (renamed == null || !mounted) return;
    _showMessage('서버 이름을 "${renamed.name}"(으)로 바꿨습니다.');
  }

  Future<void> _delete(InvasionServer server) async {
    if (server.isDefault) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '"${server.name}" 서버를 삭제할까요?',
      message:
          '이 서버의 현재 침공 일정이 함께 삭제되며 되돌릴 수 없습니다. '
          '지난 투표 이력과 참여 기록은 그대로 남습니다.',
      confirmLabel: '삭제',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busySlot = server.slot);
    try {
      await ref
          .read(invasionServerControllerProvider.notifier)
          .delete(server.slot);
      if (!mounted) return;
      _showMessage('"${server.name}" 서버를 삭제했습니다.');
    } catch (error) {
      if (!mounted) return;
      _showMessage(invasionServerErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busySlot = null);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ServerRow extends StatelessWidget {
  const _ServerRow({
    required this.server,
    required this.canManage,
    required this.busy,
    required this.onRename,
    required this.onDelete,
  });

  final InvasionServer server;
  final bool canManage;
  final bool busy;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.appPalette;
    final colors = bossTypeColors(palette, invasionBossType);
    return AppCard(
      key: ValueKey<String>('invasion-server-${server.slot}'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.space4,
        AppSpacing.space3,
        AppSpacing.space1,
        AppSpacing.space3,
      ),
      child: Row(
        children: <Widget>[
          StatusTag(
            label: '${server.slot}번',
            foregroundColor: colors.$1,
            backgroundColor: colors.$2,
          ),
          const SizedBox(width: AppSpacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  server.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.cardTitle,
                ),
                if (server.isDefault)
                  Text(
                    '기본 서버 · 삭제할 수 없어요',
                    style: AppTextStyles.caption.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.space3),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (canManage)
            PopupMenuButton<String>(
              key: ValueKey<String>('invasion-server-menu-${server.slot}'),
              tooltip: '${server.name} 관리',
              onSelected: (value) {
                if (value == 'rename') onRename();
                if (value == 'delete') onDelete();
              },
              itemBuilder: (_) => <PopupMenuEntry<String>>[
                const PopupMenuItem(value: 'rename', child: Text('이름 변경')),
                if (!server.isDefault)
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('삭제', style: TextStyle(color: palette.danger)),
                  ),
              ],
            )
          else
            const SizedBox(width: AppSpacing.space3),
        ],
      ),
    );
  }
}

/// 이름을 입력받아 저장까지 처리한다. 실패하면 입력값을 유지하고 오류를 아래에 보여 준다.
class _ServerNameDialog extends StatefulWidget {
  const _ServerNameDialog({
    required this.title,
    required this.confirmLabel,
    required this.initialName,
    required this.existingNames,
    required this.onSubmit,
  });

  final String title;
  final String confirmLabel;
  final String initialName;
  final Set<String> existingNames;
  final Future<InvasionServer> Function(String name) onSubmit;

  @override
  State<_ServerNameDialog> createState() => _ServerNameDialogState();
}

class _ServerNameDialogState extends State<_ServerNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  String? _error;
  bool _isSaving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _controller.text.trim();
    final localError =
        validateInvasionServerName(name) ??
        (widget.existingNames.contains(name) ? '이미 같은 이름의 침공 서버가 있습니다.' : null);
    if (localError != null) {
      setState(() => _error = localError);
      return;
    }
    if (name == widget.initialName.trim()) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final saved = await widget.onSubmit(name);
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _error = invasionServerErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey<String>('invasion-server-name-field'),
        controller: _controller,
        autofocus: true,
        enabled: !_isSaving,
        maxLength: 20,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: '서버 이름',
          hintText: '예: 강글',
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
