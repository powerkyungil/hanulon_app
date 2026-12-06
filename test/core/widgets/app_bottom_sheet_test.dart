import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/app/theme/app_theme.dart';
import 'package:odin_guild_app/app/theme/app_theme_palette.dart';
import 'package:odin_guild_app/core/widgets/app_bottom_sheet.dart';

void main() {
  testWidgets('탭 안에서 연 바텀시트도 하단 탭을 덮고 primaryText 버튼 색상을 사용한다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.sandGold,
        home: Scaffold(
          body: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (context) => TextButton(
                onPressed: () => showAppBottomSheet<void>(
                  context: context,
                  builder: (_) => SizedBox(
                    key: const ValueKey<String>('sheet'),
                    height: 200,
                    child: TextButton(
                      onPressed: () {},
                      child: const Text('시트 버튼'),
                    ),
                  ),
                ),
                child: const Text('열기'),
              ),
            ),
          ),
          bottomNavigationBar: const SizedBox(
            key: ValueKey<String>('tabs'),
            height: 80,
          ),
        ),
      ),
    );

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    final sheet = tester.getRect(find.byKey(const ValueKey<String>('sheet')));
    final tabs = tester.getRect(find.byKey(const ValueKey<String>('tabs')));
    expect(sheet.bottom, greaterThan(tabs.top));

    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, '시트 버튼'),
    );
    final context = tester.element(find.text('시트 버튼'));
    final foreground = Theme.of(
      context,
    ).textButtonTheme.style!.foregroundColor!.resolve(<WidgetState>{});
    expect(button.onPressed, isNotNull);
    expect(
      foreground,
      AppTheme.sandGold.extension<AppThemePalette>()!.primaryText,
    );
  });
}
