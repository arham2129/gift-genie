import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:gift_genie/main.dart';
import 'package:gift_genie/tools.dart';

void main() {
  test('target GPA handles impossible input and weighted credits', () {
    expect(target(3, 60, 3.2, 20), closeTo(3.8, .001));
    expect(target(3, 60, 3.2, 0), isNull);
    expect(target(4, 60, 2, 10), 0);
  });
  for (final w in [360.0, 1280.0]) {
    testWidgets('dashboard and keyboard navigation $w', (t) async {
      t.view.physicalSize = Size(w, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      rootBundle.clear();
      await t.pumpWidget(const Genie());
      await t.pumpAndSettle();
      if (w < 960) {
        await t.tap(find.byTooltip('Dashboard'));
        await t.pumpAndSettle();
      } else {
        await t.tap(find.text('Dashboard'));
        await t.pumpAndSettle();
      }
      expect(find.text('Data Structures'), findsOneWidget);
      await t.tap(find.text('View timetable'));
      await t.pumpAndSettle();
      expect(find.text('Weekly classes'), findsOneWidget);
      await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.digit6);
      await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await t.pumpAndSettle();
      expect(find.textContaining('3.80'), findsOneWidget);
      await t.tap(find.text('Semester GPA'));
      await t.pumpAndSettle();
      expect(find.textContaining('3.50'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
