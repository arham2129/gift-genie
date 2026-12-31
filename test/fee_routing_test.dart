import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gift_genie/advisor.dart';
import 'package:gift_genie/advisor_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Keep individual charges local and send billing rules to the advisor',
    () async {
      final a = Advisor(
        await readFixture('roadmap'),
        await readFixture('policy'),
        {
          'fees': {'tuition': 70, 'lab': 5, 'services': 2},
          'mode': 'demo',
        },
      );
      final sent = <String>[];
      final repo = LocalAdvisorRepository(
        endpoint: 'http://localhost/advisor',
        client: MockClient((r) async {
          final body = jsonDecode(r.body);
          sent.add(body['question']);
          expect(body.containsKey('fees'), isFalse);
          return http.Response(
            jsonEncode({
              'mode': 'review_summary',
              'citations': ['moon.json#1'],
              'answer': 'Sample billing policy',
            }),
            200,
          );
        }),
      );
      for (final q in [
        'Show my fees please',
        'What are my semester fees today?',
      ]) {
        expect((await repo.ask(a, q)).text, contains('77'));
      }
      expect(sent, isEmpty);
      final policy = [
        'How does the school calculate semester fees?',
        'How are semester fees rounded for studio classes?',
        'How do fees get rounded?',
        'What happens if I drop a studio course?',
        'Do semester fees change when dropping a studio course?',
      ];
      for (final q in policy) {
        expect((await repo.ask(a, q)).text, 'Sample billing policy');
      }
      expect(sent, policy);
    },
  );
}
