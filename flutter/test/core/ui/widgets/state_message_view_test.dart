import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

void main() {
  testWidgets(
    'StateMessageView keeps icon vertical anchor identical across 1-line and multi-line messages',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SctvTheme.light(),
          home: const Scaffold(
            body: SizedBox(
              width: 412,
              height: 680,
              child: StateMessageView(
                icon: Icons.download_for_offline_outlined,
                title: '暂无正在下载的任务',
                message: '单行说明文字。',
              ),
            ),
          ),
        ),
      );

      final singleLineIconTop = tester
          .getTopLeft(find.byIcon(Icons.download_for_offline_outlined))
          .dy;

      await tester.pumpWidget(
        MaterialApp(
          theme: SctvTheme.light(),
          home: const Scaffold(
            body: SizedBox(
              width: 412,
              height: 680,
              child: StateMessageView(
                icon: Icons.offline_pin_outlined,
                title: '暂无已下载视频',
                message:
                    '这是一段更长的多行说明文字，用于模拟在两个空状态标签页之间切换时，底部文案行数变化但上方图标位置必须保持完全不动。',
              ),
            ),
          ),
        ),
      );

      final multiLineIconTop = tester
          .getTopLeft(find.byIcon(Icons.offline_pin_outlined))
          .dy;

      expect(multiLineIconTop, equals(singleLineIconTop));
    },
  );

  testWidgets(
    'StateMessageView supports intrinsic queries inside SliverFillRemaining',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SctvTheme.light(),
          home: const Scaffold(
            body: CustomScrollView(
              slivers: <Widget>[
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: StateMessageView(
                    icon: Icons.error_outline_rounded,
                    title: '加载失败',
                    message: '请检查网络后重试。',
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('加载失败'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
