import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gift_genie/main.dart';

void main() {
  for (final b in Brightness.values) {
    test('AA text contrast for $b', () {
      final c = university(b).colorScheme;
      for (final pair in [
        (c.onSurface, c.surface),
        (c.onSurfaceVariant, c.surface),
        (c.onPrimary, c.primary),
        (c.onPrimaryContainer, c.primaryContainer),
        (gold, navy),
        (Colors.white, navy),
        (c.onSurface, university(b).scaffoldBackgroundColor),
      ]) {
        final l = [
          pair.$1.computeLuminance() + .05,
          pair.$2.computeLuminance() + .05,
        ]..sort();
        expect(l.last / l.first, greaterThanOrEqualTo(4.5));
      }
    });
  }
  testWidgets('mobile More, retained planner values and dark appearance', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const Genie());
    Future<void> tap(String label) async {
      await t.tap(
        label == 'More'
            ? find.byTooltip('Campus hub')
            : label == 'Home'
            ? find.byTooltip('Dashboard')
            : find.text(label).first,
      );
      await t.pumpAndSettle();
    }

    await t.pumpAndSettle();
    await tap('More');
    await tap('GPA planner');
    await t.enterText(find.byType(TextFormField).first, '3.2');
    await t.pumpAndSettle();
    await tap('Home');
    await tap('More');
    await tap('GPA planner');
    expect(find.textContaining('3.20'), findsOneWidget);
    await t.tap(find.byTooltip('Switch to dark mode'));
    await t.pumpAndSettle();
    expect(
      Theme.of(t.element(find.text('Plan your grades'))).brightness,
      Brightness.dark,
    );
    expect(t.takeException(), isNull);
  });
}
