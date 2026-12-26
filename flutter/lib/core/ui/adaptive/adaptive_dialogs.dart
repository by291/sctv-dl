import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/sctv_extra_colors.dart';
import 'platform_adaptive.dart';

/// Displays a platform-native confirmation dialog and resolves to `true` only
/// when the user explicitly confirms.
///
/// Renders [CupertinoAlertDialog] on iOS and Material 3 [AlertDialog] on Android.
Future<bool> showAdaptiveConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = '取消',
  bool destructive = false,
}) async {
  if (isCupertinoPlatform(context)) {
    final result = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: <Widget>[
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: destructive,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  final colorScheme = Theme.of(context).colorScheme;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: colorScheme.error,
                  foregroundColor: colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Displays a platform-native confirmation dialog with an optional boolean
/// toggle (for example, "同时删除本地视频文件"), returning `null` when canceled
/// or `({bool toggleValue})` when confirmed.
Future<({bool confirmed, bool toggleValue})>
showAdaptiveConfirmDialogWithToggle(
  BuildContext context, {
  required String title,
  required String message,
  required String toggleLabel,
  required String confirmLabel,
  String cancelLabel = '取消',
  bool initialToggleValue = false,
  bool destructive = false,
}) async {
  var toggleValue = initialToggleValue;

  if (isCupertinoPlatform(context)) {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => CupertinoAlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(height: 6),
              Text(message),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      toggleLabel,
                      textAlign: TextAlign.left,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CupertinoSwitch(
                    value: toggleValue,
                    onChanged: (next) =>
                        setDialogState(() => toggleValue = next),
                  ),
                ],
              ),
            ],
          ),
          actions: <Widget>[
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(cancelLabel),
            ),
            CupertinoDialogAction(
              isDestructiveAction: destructive,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        ),
      ),
    );
    return (confirmed: confirmed ?? false, toggleValue: toggleValue);
  }

  final colorScheme = Theme.of(context).colorScheme;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(message),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: toggleValue,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(toggleLabel),
              onChanged: (next) =>
                  setDialogState(() => toggleValue = next ?? false),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: colorScheme.error,
                    foregroundColor: colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  );
  return (confirmed: confirmed ?? false, toggleValue: toggleValue);
}

/// Presents a platform-native modal bottom sheet.
///
/// On iOS, displays a rounded popup sheet with a drag pill and optional title
/// header via [showCupertinoModalPopup]. On Android, uses Material 3
/// [showModalBottomSheet] with a native drag handle.
Future<T?> showAdaptiveModalSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
}) {
  final theme = Theme.of(context);
  final extraColors = SctvExtraColors.of(context);

  if (isCupertinoPlatform(context)) {
    return showCupertinoModalPopup<T>(
      context: context,
      builder: (sheetContext) {
        final screenHeight = MediaQuery.sizeOf(sheetContext).height;
        final topPadding = MediaQuery.paddingOf(sheetContext).top;
        final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
        final maxSheetHeight = math.max(
          0.0,
          math.min(screenHeight - topPadding - bottomInset, screenHeight * 0.9),
        );

        return Padding(
          padding: EdgeInsets.only(top: topPadding, bottom: bottomInset),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxSheetHeight),
            child: Material(
              key: const ValueKey<String>('adaptive-sheet-surface'),
              color: theme.cardColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const SizedBox(height: 10),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: extraColors.dividerHairline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    if (title != null) ...<Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Divider(height: 1, color: extraColors.dividerHairline),
                    ] else
                      const SizedBox(height: 8),
                    Flexible(child: builder(sheetContext)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: theme.cardColor,
    builder: (sheetContext) {
      final screenHeight = MediaQuery.sizeOf(sheetContext).height;
      final topPadding = MediaQuery.paddingOf(sheetContext).top;
      final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      final maxSheetHeight = math.max(
        0.0,
        math.min(screenHeight - topPadding - bottomInset, screenHeight * 0.9),
      );

      return Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: ConstrainedBox(
          key: const ValueKey<String>('adaptive-sheet-surface'),
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (title != null) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                Divider(height: 1, color: extraColors.dividerHairline),
              ],
              Flexible(child: builder(sheetContext)),
            ],
          ),
        ),
      );
    },
  );
}
