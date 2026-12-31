import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gift_genie/advisor.dart';
import 'package:gift_genie/main.dart';
import 'package:gift_genie/advisor_flow.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Advisor a;
  setUp(() async {
    rootBundle.clear();
    a = Advisor(
      await readFixture('roadmap'),
      await readFixture('policy'),
      await const SampleUniversity('Fall 2026').snapshot(),
    );
  });
  test('private follow-up state and scoped lookup', () async {
    final flow = AdvisorFlow();
    final guide = await OpenGuide.instance;
    expect(
      flow.next(a, 'Can I take this in summer?', guide)!.choices,
      contains('Other'),
    );
    expect(flow.next(a, 'CS301', guide)!.choices, contains('Repeat'));
    expect(flow.next(a, 'Repeat', guide)!.text, contains('grade replacement'));
    expect(flow.active, isFalse);
    flow.next(a, 'How many credits per semester?', guide);
    expect(flow.next(a, 'Other', guide)!.review, isTrue);
    expect(
      flow
          .next(a, 'What is the normal HEC semester load?', guide)!
          .sources
          .first,
      contains('HEC'),
    );
  });

  testWidgets('mobile reply by chip and keyboard', (t) async {
    rootBundle.clear();
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const Genie());
    await t.pumpAndSettle();
    Future<void> send(String text) async {
      await t.enterText(find.byType(TextField).first, text);
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pumpAndSettle();
    }

    await send('How many credits per semester?');
    await t.tap(find.text('BSCS demo plan'));
    await t.pumpAndSettle();
    expect(find.text('Which semester are you planning for?'), findsOneWidget);
    await send('6');
    expect(find.textContaining('sample plan lists'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('curriculum invariants and graduation by intake', () {
    expect(a.courses.length, 40);
    expect(a.courses.map((c) => c['code']).toSet(), hasLength(40));
    for (final c in a.courses) {
      for (final k in c['prerequisites']) {
        expect(
          a.courses.singleWhere((e) => e['code'] == k)['semester'],
          lessThan(c['semester']),
        );
      }
    }
    expect(a.earned, 64);
    expect(a.total, 128);
    expect(
      a.offlineAnswer('What credits remain?').text,
      contains('64 remaining'),
    );
    expect(
      a.offlineAnswer('When will I graduate?').text,
      contains('Spring 2030'),
    );
    a.record!['intake'] = 'Spring 2027';
    expect(a.offlineAnswer('Graduation timeline').text, contains('Fall 2030'));
    expect(a.offlineAnswer('Co-requisites for CS302').text, contains('CS301'));
    expect(a.offlineAnswer('CS999').review, isTrue);
    expect(
      a.offlineAnswer('what should I take this semester?').text,
      contains('CS303'),
    );
    a.record!['transcript'].removeWhere((e) => e['code'] == 'CS205');
    expect(a.offlineAnswer('recommend courses').text, isNot(contains('CS303')));
    expect(
      a.offlineAnswer('Which courses this semester?').text,
      isNot(contains('CS301')),
    );
  });
  test('provider and policy boundaries', () async {
    expect(a.offlineAnswer('my profile').text, contains('Ayesha'));
    expect(a.offlineAnswer('my transcript').text, contains('CS101'));
    expect(a.offlineAnswer('my GPA and fees').review, isTrue);
    expect(a.offlineAnswer('my portal points').review, isTrue);
    expect(a.offlineAnswer('case 2.2.5 points').text, contains('1 point'));
    expect(a.offlineAnswer('Course exception for CS302').review, isTrue);
    expect(a.offlineAnswer('semester fee structure').text, contains('157000'));
    expect(a.offlineAnswer('Who teaches CS301?').text, contains('Sara'));
    expect(a.offlineAnswer('Minimum GPA to pass?').text, contains('2.00'));
    expect(
      a.offlineAnswer('How do I appeal an F grade?').sources,
      contains('h24'),
    );
    expect(
      a.offlineAnswer('Appeal disciplinary committee decision').sources,
      contains('g31'),
    );
    expect(a.offlineAnswer('UMC points').text, contains('F in the course'));
    expect(a.offlineAnswer('Credit transfer documents').review, isTrue);
    expect(
      a.offlineAnswer('transfer out of GIFT').text,
      contains('destination'),
    );
    expect(a.offlineAnswer('internal transfer').text, contains('Facilitation'));
    expect(a.offlineAnswer('appeal').review, isTrue);
    expect(a.offlineAnswer('parking?').review, isTrue);
    expect(
      a.ticket('help', a.offlineAnswer('parking?'), 'test').contains('64/128'),
      isTrue,
    );
    expect(
      a.ticket('help', a.offlineAnswer('parking?'), 'test'),
      isNot(contains('Ayesha')),
    );
    final disconnected = Advisor(a.map, a.policy, null);
    expect(disconnected.offlineAnswer('my gpa').review, isTrue);
    expect(
      disconnected.offlineAnswer('my fees').text,
      isNot(contains('157000')),
    );
    expect(disconnected.offlineAnswer('appeal an F').sources, contains('h24'));
    await expectLater(
      LinkedUniversity(() async => a.record).snapshot(),
      throwsFormatException,
    );
  });
  test('screening respects recognition, course matching and both ceilings', () {
    Advice screen(
      String rows, {
      bool internal = false,
      bool known = true,
      int prior = 0,
      int credits = 0,
    }) => a.screen(
      rows,
      internal: internal,
      recognized: known,
      prior: prior,
      priorCredits: credits,
    );
    final r = screen(a.map['transfer']['example']);
    expect(r.review, isTrue);
    for (final text in [
      'Candidates: 1',
      'Below C',
      'Content mismatch',
      'No sample mapping',
    ]) {
      expect(r.text, contains(text));
    }
    expect(screen('EXT101,C,4', known: false).text, contains('recognition'));
    expect(
      screen('EXT101,C,4', prior: 20, credits: 60).text,
      contains('Beyond'),
    );
    expect(
      screen('EXT101,C,4', prior: 16, credits: 64).text,
      contains('Beyond'),
    );
    expect(screen('INT101,C,4', internal: true).text, contains('Candidate'));
    expect(screen('EXT101,A,4\nEXT101,A,4').reason, contains('unique'));
    expect(screen('EXT101,C-,4').text, contains('Below C'));
  });
  testWidgets('advisor phone flow without persistent chat', (t) async {
    rootBundle.clear();
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const Genie());
    await t.pumpAndSettle();
    expect(find.text('Check my remaining credits'), findsOneWidget);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'remaining credits');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pumpAndSettle();
    expect(find.textContaining('64 remaining'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Semester fees?');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Send question'));
    await t.pumpAndSettle();
    expect(find.textContaining('157000'), findsOneWidget);
    expect(find.textContaining('64 remaining'), findsOneWidget);
    await t.tap(find.byTooltip('Add'));
    await t.pumpAndSettle();
    await t.tap(find.text('Plugins'));
    await t.pumpAndSettle();
    await t.tap(find.text('Transfer'));
    await t.pumpAndSettle();
    expect(find.text('Load sample transcript'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
