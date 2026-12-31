import 'dart:convert';
import 'package:flutter/services.dart';
import 'advisor.dart';

/// A reference question must match its published scope, including the institution.
class OpenGuide {
  OpenGuide(this.data);
  final Json data;
  static OpenGuide? _guide;
  static Future<OpenGuide> get instance async {
    final cached = _guide;
    if (cached != null) return cached;
    final bytes = await rootBundle.load('assets/advising/public.json');
    final guide = OpenGuide(
      jsonDecode(
        utf8.decode(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        ),
      ),
    );
    _guide = guide;
    return guide;
  }

  Advice? lookup(Advisor a, String question) {
    final key = a.normalize(question);
    for (final record in data['records']) {
      if (a.normalize(record['question']) !=
          key
              .replaceFirst(RegExp(r'^please '), '')
              .replaceFirst(RegExp(r' please$'), ''))
        continue;
      final source = data['sources'][record['source']];
      return Advice(record['answer'], [source['label']]);
    }
    return null;
  }
}

enum Slot { plan, term, course, attempt }

/// One pending question per thread. Only real entries in the loaded sample
/// roadmap are offered. No student IDs or transcript data go into the prompt.
class AdvisorFlow {
  Slot? slot;
  String original = '';
  String course = '';
  bool get active => slot != null;
  void cancel() {
    slot = null;
    course = '';
    original = '';
  }

  List<int> terms(Advisor a) =>
      a.courses.map((c) => c['semester'] as int).toSet().toList()..sort();

  Advice prompt(Advisor a, Slot next) {
    slot = next;
    final program = a.map['program'];
    return switch (next) {
      Slot.plan => Advice.prompt('Which guide should I use?', [
        if (a.matched) '$program demo plan',
        'HEC guidelines',
        'Other',
      ]),
      Slot.term => Advice.prompt('Which semester are you planning for?', [
        for (final n in terms(a)) 'Semester $n',
        'Other',
      ]),
      Slot.course => Advice.prompt(
        'Which course do you mean? You can type its code or name.',
        [
          for (final c in a.courses
              .where((c) => c['semester'] == a.record?['term'])
              .take(3))
            c['code'] as String,
          'Other',
        ],
      ),
      Slot.attempt => Advice.prompt('Is this your first time taking $course?', [
        'First attempt',
        'Repeat',
      ]),
    };
  }

  Advice handoff(String message) => Advice(
    message,
    [],
    'Your batch advisor can confirm this for your program and intake.',
  );

  Advice load(Advisor a, int n) {
    if (!a.matched || !terms(a).contains(n))
      return handoff('I don’t have a confirmed plan for that semester.');
    final courses = a.courses.where((c) => c['semester'] == n);
    return Advice(
      'The sample plan lists ${a.credits(courses)} credits for Semester $n.\n\n${courses.map((c) => "• ${c['title']} (${c['credits']})").join("\n")}\n\nCheck your registration limits before enrolling.',
      ['${a.map["program"]} demo · illustrative only'],
    );
  }

  Advice? next(Advisor a, String input, OpenGuide guide) {
    final q = a.normalize(input);
    final step = slot;
    if (step != null && (q == 'cancel' || q == 'stop')) {
      cancel();
      return const Advice('Okay. What else would you like to check?', []);
    }
    if (step != null &&
        RegExp(
          r'^(how|what|where|when|can|do|will|is|are|why)\b',
        ).hasMatch(q)) {
      cancel();
      return next(a, input, guide);
    }
    slot = null;
    if (step == null) {
      original = input;
      course = '';
      final known = guide.lookup(a, input);
      if (known != null) return known;
      if (RegExp(r'\bcredits?\b').hasMatch(q) &&
          (q.contains('next semester') ||
              q.contains('per semester') && !q.contains('average') ||
              q.contains('semester') && q.endsWith('a semester'))) {
        if (q.contains('hec')) return guidance(a, guide);
        if (q.contains('next semester') &&
            a.matched &&
            q.contains(a.normalize(a.map['program'])))
          return load(a, a.record!['term'] + 1);
        return prompt(a, Slot.plan);
      }
      if (q.contains('summer') &&
          RegExp(r'\b(take|enrol|enroll|register|repeat)\b').hasMatch(q) &&
          !q.contains('internship')) {
        if (!a.matched)
          return handoff(
            'I need a matching program roadmap to check a summer course.',
          );
        final c = findCourse(a, q);
        if (c == null) return prompt(a, Slot.course);
        course = c['code'];
        if (q.contains('repeat')) return summer(a, true);
        return prompt(a, Slot.attempt);
      }
      return null;
    }
    if (q == 'other')
      return handoff('I don’t have a verified match for that option.');
    switch (step) {
      case Slot.plan:
        if (q.contains('hec')) return guidance(a, guide);
        if (!a.matched || !q.split(' ').contains(a.normalize(a.map['program'])))
          return handoff('I don’t have that degree plan here.');
        if (a.normalize(original).contains('next semester'))
          return load(a, a.record!['term'] + 1);
        return prompt(a, Slot.term);
      case Slot.term:
        final n = int.tryParse(
          q.replaceFirst(RegExp(r'^(semester|term) '), ''),
        );
        return load(a, n ?? 0);
      case Slot.course:
        final c = findCourse(a, q);
        if (c == null)
          return handoff('I couldn’t match that course to the sample plan.');
        course = c['code'];
        return prompt(a, Slot.attempt);
      case Slot.attempt:
        if (['repeat', 'no', 'retake', 'repeating'].contains(q))
          return summer(a, true);
        if (['yes', 'first', 'first attempt', 'first time'].contains(q))
          return summer(a, false);
        return handoff('I couldn’t confirm the attempt type for $course.');
    }
  }

  Advice guidance(Advisor a, OpenGuide guide) =>
      guide.lookup(a, 'What is the normal HEC semester load?') ??
      handoff('I couldn’t verify that guideline.');

  Json? findCourse(Advisor a, String q) =>
      a.courses
          .where(
            (c) =>
                ' $q '.contains(' ${a.normalize(c["code"])} ') ||
                ' $q '.contains(' ${a.normalize(c["title"])} '),
          )
          .singleOrNull;

  Advice summer(Advisor a, bool repeat) {
    final c = a.courses.singleWhere((e) => e['code'] == course);
    final requirements = [...c['prerequisites'], ...c['corequisites']];
    final check =
        repeat
            ? 'Check the repeat and grade replacement rules.'
            : 'Check whether first attempts are allowed.';
    final dependencies =
        requirements.isEmpty
            ? ''
            : ' Check these linked courses too: ${requirements.join(", ")}.';
    return Advice(
      '${c["title"]} ($course) · ${c["credits"]} credits in the sample plan.\n\n$check$dependencies',
      ['Sample degree plan'],
      'Ask your department to confirm summer availability before registering.',
    );
  }
}
