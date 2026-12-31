import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gift_genie/main.dart';
import 'package:gift_genie/workspace.dart';

void main() {
  Future<void> start(WidgetTester t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    rootBundle.clear();
    await t.pumpWidget(const Genie());
    await t.pumpAndSettle();
  }

  testWidgets('open hub and return to an unsent draft', (t) async {
    await start(t);
    await t.enterText(find.byType(TextField), 'My credits');
    await t.pumpAndSettle();
    await t.tap(find.text('Genie Instant', findRichText: true));
    await t.pumpAndSettle();
    await t.tap(find.text('Genie Sources'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Campus hub'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.text('Timetable'));
    await t.pumpAndSettle();
    expect(find.text('Weekly classes'), findsOneWidget);
    await t.tap(find.byTooltip('Batch advisor'));
    await t.pumpAndSettle();
    expect(find.text('My credits'), findsOneWidget);
    expect(find.text('Genie Sources', findRichText: true), findsOneWidget);
  });
  testWidgets('fixed tab order, actions and history', (t) async {
    await start(t);
    double x(String name) => t.getCenter(find.byTooltip(name)).dx;
    expect(x('Dashboard'), lessThan(x('Batch advisor')));
    expect(x('Batch advisor'), lessThan(x('Campus hub')));
    final indicator = find.byKey(const ValueKey('active-lens'));
    final restingWidth = t.getSize(indicator).width;
    final center = t.getCenter(indicator).dx;
    await t.tap(find.byTooltip('Dashboard'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final moving = t.getCenter(indicator).dx;
    expect(t.getSize(indicator).width, greaterThan(restingWidth));
    await t.pumpAndSettle();
    expect(moving, lessThan(center));
    expect(moving, greaterThan(t.getCenter(indicator).dx));
    await t.tap(find.byTooltip('Batch advisor'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Add'));
    await t.pumpAndSettle();
    for (final label in [
      'Camera',
      'Photos',
      'Files',
      'Plugins',
      'Think harder',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.text('Check my remaining credits'));
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.byTooltip('Menu'));
    await tap(find.byTooltip('Chat options'));
    await tap(find.text('Pin'));
    await tap(find.text('New chat'));
    expect(find.text('Check my remaining credits'), findsOneWidget);
    await tap(find.byTooltip('Menu'));
    await tap(find.byTooltip('Search chats'));
    await t.enterText(find.byType(TextField).last, 'credits');
    await t.pumpAndSettle();
    await tap(find.text('How many credits remain?'));
    expect(find.textContaining('64 remaining'), findsOneWidget);
  });
  testWidgets(
    'one tap changes system navigation icon polarity and follows system from Settings',
    (t) async {
      await start(t);
      await t.tap(find.byTooltip('Dashboard'));
      await t.pumpAndSettle();
      Brightness? icons() =>
          t
              .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
                find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
              )
              .first
              .value
              .systemNavigationBarIconBrightness;
      expect(icons(), Brightness.dark);
      await t.tap(find.byTooltip('Switch to dark mode'));
      await t.pumpAndSettle();
      expect(icons(), Brightness.light);
      await t.tap(find.byTooltip('Campus hub'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Settings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Follow system'));
      await t.pumpAndSettle();
      expect(icons(), Brightness.dark);
    },
  );
  testWidgets('PKT groups, individual read and bulk read survive navigation', (
    t,
  ) async {
    desk.rows = [
      for (int i = 0; i < 2; i++)
        {
          'kind': 'task',
          'title': 'Deadline $i',
          'id': 'd$i',
          'due':
              DateTime.now().subtract(Duration(days: i)).millisecondsSinceEpoch,
        },
    ];
    addTearDown(() => desk.rows = []);
    await start(t);
    await t.tap(find.byTooltip('Dashboard'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Notifications'));
    await t.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Earlier'), findsOneWidget);
    await t.tap(find.text('Deadline 1'));
    await t.pumpAndSettle();
    expect(desk.inbox.where(desk.unread).length, 1);
    await t.tap(find.text('Mark all read'));
    await t.pumpAndSettle();
    expect(desk.inbox.any(desk.unread), isFalse);
    await t.tap(find.byTooltip('Dashboard'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Notifications'));
    await t.pumpAndSettle();
    expect(find.textContaining('0 unread'), findsOneWidget);
  });
  testWidgets('prompt sheet and anchored composer adapt to the keyboard', (
    t,
  ) async {
    await start(t);
    await t.tap(find.byTooltip('Add'));
    await t.pumpAndSettle();
    await t.tap(find.text('Plugins'));
    await t.pumpAndSettle();
    await t.tap(find.text('Browse questions'));
    await t.pumpAndSettle();
    await t.tap(find.text('Degree progress'));
    await t.pumpAndSettle();
    await t.tap(find.text('How many credits remain?'));
    await t.pumpAndSettle();
    expect(find.textContaining('64 remaining'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Semester fees?');
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    await t.pumpAndSettle();
    expect(t.getBottomLeft(find.byTooltip('Send question')).dy, lessThan(480));
    await t.tap(find.byTooltip('Send question'));
    await t.pumpAndSettle();
    expect(find.textContaining('157000'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
