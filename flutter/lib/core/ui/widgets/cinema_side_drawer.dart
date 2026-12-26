import 'package:flutter/material.dart';

import '../theme/sctv_motion.dart';

/// Presents a dark fullscreen right-side slide-over drawer over the landscape
/// video player, unifying playback settings and fullscreen episodes drawers.
Future<T?> showCinemaSideDrawer<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder bodyBuilder,
  double width = 280,
  String barrierLabel = '关闭面板',
  Widget? headerTrailing,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black54,
    transitionDuration: SctvMotion.medium,
    pageBuilder: (dialogContext, _, _) {
      return Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: const Color(0xEE12151E),
          child: SizedBox(
            width: width,
            height: double.infinity,
            child: SafeArea(
              left: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        ?headerTrailing,
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Colors.white12),
                  Expanded(child: bodyBuilder(dialogContext)),
                ],
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) {
      final slide = Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
          .animate(
            CurvedAnimation(parent: animation, curve: SctvMotion.standardCurve),
          );
      return SlideTransition(position: slide, child: child);
    },
  );
}
