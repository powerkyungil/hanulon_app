import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'theme/app_radii.dart';
import 'theme/app_spacing.dart';
import 'theme/app_text_styles.dart';
import 'theme/app_theme_palette.dart';
import '../features/auth/application/auth_controller.dart';
import '../features/auth/domain/session.dart';
import '../features/boss_vote/application/boss_vote_controller.dart';
import '../features/content_groups/application/content_group_controller.dart';
import '../features/schedule/application/schedule_controller.dart';
import '../features/support/application/support_controller.dart';
import '../features/member_delegations/presentation/member_deputy_target_picker_sheet.dart';

class AppShell extends ConsumerWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.appPalette;
    final session = ref.watch(authControllerProvider).value;
    ref.listen(memberDeputySessionNoticeProvider, (previous, next) {
      final message = next;
      if (message == null || !context.mounted) return;
      _invalidateMemberDeputyFeatureState(ref);
      context.go('/home');
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    });
    return Scaffold(
      extendBody: true,
      body: Column(
        children: <Widget>[
          if (session?.isMemberDeputy == true)
            _MemberDeputyBanner(
              session: session!,
              onSwitch: () => showMemberDeputyTargetPicker(
                context: context,
                session: session,
              ),
              onExit: () async {
                await ref
                    .read(authControllerProvider.notifier)
                    .exitMemberDeputyMode();
                _invalidateMemberDeputyFeatureState(ref);
                if (context.mounted) context.go('/home');
              },
            ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                MediaQuery.removePadding(
                  context: context,
                  removeTop: session?.isMemberDeputy == true,
                  child: navigationShell,
                ),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 132,
                  child: _BottomNavigationFade(),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          AppSpacing.space4,
          0,
          AppSpacing.space4,
          AppSpacing.space3,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.floatingNavigation),
            border: Border.all(color: palette.cardBorder),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: palette.shadow,
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.floatingNavigation),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              child: NavigationBar(
                selectedIndex: navigationShell.currentIndex,
                onDestinationSelected: (index) {
                  navigationShell.goBranch(
                    index,
                    initialLocation: index == navigationShell.currentIndex,
                  );
                },
                destinations: const <NavigationDestination>[
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home_rounded),
                    label: '홈',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.schedule_outlined),
                    selectedIcon: Icon(Icons.schedule_rounded),
                    label: '일정',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.how_to_vote_outlined),
                    selectedIcon: Icon(Icons.how_to_vote_rounded),
                    label: '투표',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.menu_rounded),
                    selectedIcon: Icon(Icons.menu_open_rounded),
                    label: '전체',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _invalidateMemberDeputyFeatureState(WidgetRef ref) {
    ref.invalidate(scheduleControllerProvider);
    ref.invalidate(bossVoteControllerProvider);
    ref.invalidate(supportOverviewProvider);
    ref.invalidate(contentGroupOverviewProvider);
  }
}

class _MemberDeputyBanner extends StatelessWidget {
  const _MemberDeputyBanner({
    required this.session,
    required this.onSwitch,
    required this.onExit,
  });

  final Session session;
  final VoidCallback onSwitch;
  final Future<void> Function() onExit;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final character = session.activeCharacter;
    return Material(
      color: palette.primarySoft,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            AppSpacing.space2,
            AppSpacing.space2,
            AppSpacing.space2,
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.switch_account_rounded, color: palette.accent),
              const SizedBox(width: AppSpacing.space2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '부주 모드 · ${session.ownerNickname ?? '대상 회원'}',
                      style: AppTextStyles.label.copyWith(
                        color: palette.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space1),
                    Text(
                      '${character?.displayName ?? '캐릭터 미선택'} · 로그인 회원 ${session.actualNickname}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              TextButton(onPressed: onSwitch, child: const Text('전환')),
              TextButton(onPressed: onExit, child: const Text('종료')),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavigationFade extends StatelessWidget {
  const _BottomNavigationFade();

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Colors.transparent,
              palette.backgroundBottom.withValues(
                alpha: palette.isDark ? 0.08 : 0.04,
              ),
              palette.backgroundBottom.withValues(
                alpha: palette.isDark ? 0.26 : 0.16,
              ),
            ],
            stops: const <double>[0, 0.58, 1],
          ),
        ),
      ),
    );
  }
}
