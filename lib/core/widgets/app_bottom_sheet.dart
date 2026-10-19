import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';

/// Opens a modal bottom sheet over the whole app, bottom navigation included,
/// with the sheet's original button colors.
///
/// Feature screens live inside the bottom navigation shell, so sheets go to
/// the root navigator to keep their full-screen layout.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool? showDragHandle,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    builder: (sheetContext) => Theme(
      data: AppTheme.bottomSheetTheme(Theme.of(sheetContext)),
      child: Builder(builder: builder),
    ),
  );
}
