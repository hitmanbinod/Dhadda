// Home's month never runs under the buttons beside it once scrolled, on a
// narrow phone, with large text and with the update ring showing.
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in const [320.0, 360.0, 412.0]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets('month beside the buttons at $width, text x$scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 800),
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: CustomScrollView(
                  controller: controller,
                  slivers: [
                    CollapsingTopBar(
                      controller: controller,
                      smallTitle: true,
                      header: const SizedBox(),
                      title: const TopBarTitle('September 2026'),
                      trailing: const SizedBox(width: 96, height: 48),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 2000)),
                  ],
                ),
              ),
            ),
          ),
        );
        final title = find.text('September 2026');
        final rest = tester.getRect(title);
        expect(rest.right, lessThanOrEqualTo(width - 20 + 0.01));
        for (var at = 0.0; at <= TopBarTokens.collapseRange; at += 12) {
          controller.jumpTo(at);
          await tester.pump();
          expect(tester.getRect(title).left, closeTo(20, 0.01));
        }
        final room =
            width -
            20 -
            TopBarTokens.homeActionsWidth(
              withUpdate: false,
            );
        expect(tester.getRect(title).right, lessThanOrEqualTo(room + 0.01));
      });
    }
  }
}
