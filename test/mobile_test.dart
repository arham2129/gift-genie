import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gift_genie/api.dart';
import 'package:gift_genie/main.dart';
import 'package:gift_genie/offline.dart';
import 'package:gift_genie/workspace.dart';

void main() {
  testWidgets('populated phone opens a cited guide and returns with Back', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    desk.rows = fixtures(DateTime.now());
    addTearDown(() {
      desk.rows = [];
    });
    await tester.pumpWidget(const Genie());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plugins'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guides'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guides'));
    await tester.pumpAndSettle();
    final example = find.text('When does the library open on weekdays?');
    await tester.ensureVisible(example);
    await tester.tap(example);
    await tester.pumpAndSettle();
    expect(find.text('Source · Library guide'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Ask anything'), findsOneWidget);
    await tester.tap(find.byTooltip('Dashboard'));
    await tester.pumpAndSettle();
    expect(find.text('View timetable'), findsOneWidget);
  });
  test(
    'offline answers cite exact passages and abstain outside the guides',
    () async {
      final client = CampusApi()..setServer('');
      expect(client.local, isTrue);
      for (final question in [
        'When does the library open on weekdays?',
        'What do I need to borrow books?',
        'When does registration open?',
        'How do I calculate semester GPA?',
      ]) {
        final data =
            (await client.request('/ask', {'question': question}))['data'];
        final citation = data['citations'].single;
        final doc = await client.request('/documents/${citation['document']}');
        expect(doc['text'], contains(data['answer']));
        expect(citation['quote'], data['answer']);
      }
      expect(
        localRequest('/ask', {'question': 'Bus fares?'})['data']['citations'],
        isEmpty,
      );
      expect(localRequest('/search?q=books'), hasLength(1));
      expect(() => localRequest('/account/login'), throwsFormatException);
    },
  );

  test('demo covers weekend launches, deadlines and unique records', () {
    final now = DateTime.utc(2026, 12, 26, 9);
    final rows = fixtures(now);
    expect(rows.map((e) => e['id']).toSet(), hasLength(rows.length));
    expect(rows.where((e) => e['kind'] == 'mark'), hasLength(36));
    expect(
      rows.any(
        (e) => e['kind'] == 'class' && e['day'] == 5 && e['start'] == 865,
      ),
      isTrue,
    );
    expect(
      rows.any(
        (e) =>
            e['kind'] == 'task' &&
            e['due'] ==
                now.add(const Duration(minutes: 20)).millisecondsSinceEpoch,
      ),
      isTrue,
    );
    expect(fixtures(now.add(const Duration(days: 2))), isNot(equals(rows)));
  });

  testWidgets('undo stays within the originating workspace', (tester) async {
    final item = <String, dynamic>{
      'id': 'example',
      'title': 'Example',
      'kind': 'task',
    };
    desk.rows = [item];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(builder: (context) => remove(context, item)),
        ),
      ),
    );
    for (final reset in [false, true]) {
      await tester.tap(find.byTooltip('Remove Example'));
      await tester.pumpAndSettle();
      expect(desk.rows, isEmpty);
      if (reset) desk.generation++;
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(desk.rows, hasLength(reset ? 0 : 1));
    }
  });
}
