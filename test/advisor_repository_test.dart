import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gift_genie/advisor.dart';
import 'package:gift_genie/advisor_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'public questions retrieve evidence while private records stay local',
    () async {
      final context = Advisor(
        await readFixture('roadmap'),
        await readFixture('policy'),
        await const SampleUniversity('Fall 2026').snapshot(),
      );
      int requests = 0;
      final repo = LocalAdvisorRepository(
        client: MockClient((request) async {
          requests++;
          expect(jsonDecode(request.body).keys.toList(), ['question']);
          return http.Response(
            jsonEncode({
              'mode': requests == 1 ? 'llm_quote' : 'abstain',
              'answer': 'Evidence',
              'citations': requests == 1 ? ['Q.json#2'] : [],
            }),
            200,
          );
        }),
      );
      expect((await repo.ask(context, 'my CGPA')).text, contains('3.5'));
      expect(requests, 0);
      expect((await repo.ask(context, 'Campus parking hours?')).sources, [
        'Q.json#2',
      ]);
      expect((await repo.ask(context, 'Appeal an F grade')).review, isTrue);
      expect(requests, 2);
    },
  );
}
