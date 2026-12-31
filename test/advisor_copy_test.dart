import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gift_genie/advisor.dart';
import 'package:gift_genie/advisor_copy.dart';
import 'package:gift_genie/advisor_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Show supplied totals and preserve course details', () {
    expect(
      formatCourseList(
        'Semester XI has 6 credits including: Fern (2 credits), and Moss (4 credits).',
      ),
      'Semester XI has 6 credits\n• Fern (2 credits)\n• Moss (4 credits)',
    );
    expect(
      formatCourseList(
        'Courses: Fern (F) - 2 credits, and Moss (M) - 4 credits, totaling 6 credits.',
      ),
      'Courses\n• Fern (F) - 2 credits\n• Moss (M) - 4 credits\nTotal · 6 credits',
    );
    const prose = 'Courses: call the office, then check your plan.';
    expect(formatCourseList(prose), prose);
    expect(readableSource('imaginary.json#8'), 'Advisor Q&A');
  });
  test(
    'Responses retain review actions and distinguish missing evidence from network errors',
    () async {
      final context = Advisor(
        await readFixture('roadmap'),
        await readFixture('policy'),
        null,
      );
      Future<Advice> ask(String reason) async {
        final repo = LocalAdvisorRepository(
          endpoint: 'http://localhost/ask',
          client: MockClient((request) async {
            if (reason == 'connection') throw http.ClientException('offline');
            return http.Response(
              jsonEncode({
                'mode': reason.isEmpty ? 'source_quote' : 'abstain',
                'answer': 'Imaginary studio',
                'citations': reason.isEmpty ? ['imaginary.json#2'] : [],
                'source_label': 'BSCS Q&A',
                'reason':
                    reason == 'outside_records' ? 'low_confidence' : reason,
                if (reason == 'outside_records') 'display_reason': reason,
              }),
              200,
            );
          }),
        );
        return repo.ask(context, 'Where is the moon rover studio?');
      }

      expect((await ask('')).sources, ['BSCS Q&A']);
      for (final entry
          in {
            'connection': 'reach',
            'program_required': 'degree program',
            'outside_records': 'verified advising records',
            'low_confidence': 'rephrasing',
          }.entries) {
        final reply = await ask(entry.key);
        expect(reply.review, isTrue);
        expect('${reply.text} ${reply.reason}', contains(entry.value));
      }
    },
  );
}
