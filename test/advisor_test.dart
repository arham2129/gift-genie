import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gift_genie/advisor.dart';
import 'package:gift_genie/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Advisor a;
  setUp(() async {
    a = Advisor(
      await readFixture('roadmap'),
      await readFixture('policy'),
      await const SampleUniversity('Fall 2026').snapshot(),
    );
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
    expect(a.answer('What credits remain?').text, contains('64 remaining'));
    expect(a.answer('When will I graduate?').text, contains('Spring 2030'));
    a.record!['intake'] = 'Spring 2027';
    expect(a.answer('Graduation timeline').text, contains('Fall 2030'));
    expect(a.answer('Co-requisites for CS302').text, contains('CS301'));
    expect(a.answer('CS999').review, isTrue);
    expect(
      a.answer('what should I take this semester?').text,
      contains('CS303'),
    );
    a.record!['transcript'].removeWhere((e) => e['code'] == 'CS205');
    expect(a.answer('recommend courses').text, isNot(contains('CS303')));
    expect(
      a.answer('Which courses this semester?').text,
      isNot(contains('CS301')),
    );
  });
  test('provider and policy boundaries', () async {
    expect(a.answer('my profile').text, contains('Ayesha'));
    expect(a.answer('my transcript').text, contains('CS101'));
    expect(a.answer('my GPA and fees').review, isTrue);
    expect(a.answer('my portal points').review, isTrue);
    expect(a.answer('case 2.2.5 points').text, contains('1 point'));
    expect(a.answer('Course exception for CS302').review, isTrue);
    expect(a.answer('semester fee structure').text, contains('157000'));
    expect(a.answer('Who teaches CS301?').text, contains('Sara'));
    expect(a.answer('Minimum GPA to pass?').text, contains('2.00'));
    expect(a.answer('How do I appeal an F grade?').sources, contains('h24'));
    expect(
      a.answer('Appeal disciplinary committee decision').sources,
      contains('g31'),
    );
    expect(a.answer('UMC points').text, contains('F in the course'));
    expect(a.answer('Credit transfer documents').review, isTrue);
    expect(a.answer('transfer out of GIFT').text, contains('destination'));
    expect(a.answer('internal transfer').text, contains('Facilitation'));
    expect(a.answer('appeal').review, isTrue);
    expect(a.answer('parking?').review, isTrue);
    expect(
      a.ticket('help', a.answer('parking?'), 'test').contains('64/128'),
      isTrue,
    );
    expect(
      a.ticket('help', a.answer('parking?'), 'test'),
      isNot(contains('Ayesha')),
    );
    final disconnected = Advisor(a.map, a.policy, null);
    expect(disconnected.answer('my gpa').review, isTrue);
    expect(disconnected.answer('my fees').text, isNot(contains('157000')));
    expect(disconnected.answer('appeal an F').sources, contains('h24'));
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
    await t.tap(find.text('Genie'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'remaining credits');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(find.textContaining('64 remaining'), findsOneWidget);
    await t.ensureVisible(find.text('Transfer'));
    await t.pumpAndSettle();
    await t.tap(find.text('Transfer'));
    await t.pumpAndSettle();
    expect(find.text('Load sample transcript'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
