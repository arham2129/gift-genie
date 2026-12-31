import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gift_genie/main.dart';

void main() {
  testWidgets('narrow viewport, motion disabled, enlarged text', (t) async {
    t.view.physicalSize = const Size(320, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(320, 800),
            disableAnimations: true,
            textScaler: TextScaler.linear(1.5),
          ),
          child: Desk(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.tap(find.byTooltip('Dashboard'));
    await t.pumpAndSettle();
    expect(
      t
          .widget<TweenAnimationBuilder<double>>(
            find.byType(TweenAnimationBuilder<double>).first,
          )
          .duration,
      Duration.zero,
    );
  });
}
