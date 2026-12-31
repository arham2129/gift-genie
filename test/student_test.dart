import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gift_genie/main.dart';
import 'package:gift_genie/workspace.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'local edits survive a restart and stay separate from guest data',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final local = Workspace()..prefs = prefs;
      local.save({'id': 't', 'kind': 'task', 'title': 'Essay', 'due': 1000});
      final restarted = Workspace()..prefs = prefs;
      restarted.restore();
      expect(restarted.tasks.single['title'], 'Essay');
      expect(restarted.operation, isNotEmpty);
      restarted.user = 'student';
      restarted.restore();
      expect(restarted.rows, isEmpty);
    },
  );
  testWidgets(
    'attendance recovery, task filters and semester history on a phone',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      addTearDown(() => desk.rows.clear());
      desk.rows = [
        {
          'kind': 'class',
          'title': 'Algorithms',
          'id': 'c',
          'day': 0,
          'start': 500,
          'end': 600,
        },
        for (int i = 0; i < 20; i++)
          {
            'kind': 'mark',
            'title': 'Algorithms',
            'id': 'm:$i',
            'detail': i < 14 ? 'Present' : 'Absent',
          },
        {'kind': 'task', 'id': 'task', 'title': 'Essay', 'due': 10000},
        {
          'kind': 'grade',
          'title': 'Fall',
          'id': 'g',
          'value': 3.5,
          'credits': 15,
        },
      ];
      await t.pumpWidget(const Genie());
      await t.pumpAndSettle();
      Future<void> go(String title) async {
        await t.tap(find.byTooltip('Campus hub'));
        await t.pumpAndSettle();
        await t.ensureVisible(find.text(title).last);
        await t.tap(find.text(title).last);
        await t.pumpAndSettle();
      }

      await go('Attendance');
      expect(find.textContaining('Attend 4 consecutive'), findsOneWidget);
      await go('Assignments');
      await t.tap(find.byType(Checkbox));
      await t.pumpAndSettle();
      expect(desk.tasks.single['done'], true);
      await go('GPA planner');
      expect(find.textContaining('Weighted CGPA  3.50'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
