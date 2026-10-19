import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Mirrors the app router shape: feature screens are extra root routes inside
/// a shell branch, and other tabs push them by path.
void main() {
  testWidgets('다른 탭에서 push한 기능 화면도 하단 탭을 유지하고 뒤로 돌아갈 수 있다', (tester) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: <RouteBase>[
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => Scaffold(
            body: shell,
            bottomNavigationBar: Text('탭 ${shell.currentIndex}'),
          ),
          branches: <StatefulShellBranch>[
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: '/home',
                  builder: (context, _) => TextButton(
                    onPressed: () => context.push('/notices'),
                    child: const Text('공지 열기'),
                  ),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(path: '/more', builder: (_, _) => const Text('전체')),
                GoRoute(
                  path: '/notices',
                  builder: (_, _) =>
                      Scaffold(appBar: AppBar(), body: const Text('공지 화면')),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('공지 열기'));
    await tester.pumpAndSettle();

    expect(find.text('공지 화면'), findsOneWidget);
    // 하단 탭은 그대로 보이고, 출발한 탭이 선택된 상태로 남는다.
    expect(find.text('탭 0'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('공지 열기'), findsOneWidget);
    expect(find.text('탭 0'), findsOneWidget);
  });
}
