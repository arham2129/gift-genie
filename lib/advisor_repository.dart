import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'advisor.dart';
import 'advisor_copy.dart';

abstract interface class AdvisorRepository {
  Future<Advice> ask(Advisor context, String question);
}

class LocalAdvisorRepository implements AdvisorRepository {
  final String endpoint;
  final http.Client? client;
  const LocalAdvisorRepository({
    this.client,
    this.endpoint = const String.fromEnvironment(
      'GIFT_RAG_URL',
      defaultValue: kDebugMode ? 'http://127.0.0.1:8765/api/advisor/ask' : '',
    ),
  });
  @override
  Future<Advice> ask(Advisor context, String question) async {
    final personal = context.recordEvidence(question);
    if (personal != null) return personal;
    if (endpoint.isEmpty) return context.offlinePolicy(question);
    try {
      final send = client?.post ?? http.post;
      final result = await send(
        Uri.parse(endpoint),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'question': question,
          if (context.record != null &&
              RegExp(
                r'\b(sem\w*|sme\w*|credits?|courses?|curriculum|roadmap|degree|electives?|internships?|program|prerequisites?|graduation|subjects?|syllabus|bs\w*)\b',
                caseSensitive: false,
              ).hasMatch(question)) ...{
            'program': context.record!['program'],
            'intake': context.record!['intake'],
            'semester': context.record!['term'],
          },
        }),
      ).timeout(const Duration(seconds: 30));
      if (result.statusCode != 200) throw const FormatException();
      final Json row = jsonDecode(utf8.decode(result.bodyBytes));
      final refs = List<String>.from(row['citations']);
      if (row['mode'] == 'abstain' || refs.isEmpty) {
        return advisorFallback(row['display_reason'] ?? row['reason']);
      }
      final String text = row['answer'];
      if (text.trim().isEmpty) return context.missing;
      final label = row['source_label'];
      return Advice(formatCourseList(text), [
        for (final ref in refs)
          if (label is String && label.isNotEmpty) label else ref,
      ]);
    } catch (_) {
      final local = context.offlinePolicy(question);
      return local.sources.isEmpty
          ? advisorFallback('connection')
          : local;
    }
  }
}
