import 'dart:convert';
import 'package:flutter/services.dart';

typedef Json = Map<String, dynamic>;
Future<Json> readFixture(String name) async {
  final Json result = jsonDecode(
    await rootBundle.loadString('assets/advisor/$name.v1.json'),
  );
  if (name == 'policy')
    result['conversation'] = await readFixture('conversation');
  return result;
}

abstract interface class UniversityDataProvider {
  Future<Json> snapshot();
}

class SampleUniversity implements UniversityDataProvider {
  final String intake;
  const SampleUniversity(this.intake);
  @override
  Future<Json> snapshot() async {
    final row = await readFixture('student');
    if (row['mode'] != 'demo') throw const FormatException();
    return {...row, 'intake': intake};
  }
}

class LinkedUniversity implements UniversityDataProvider {
  final Future<dynamic> Function() fetch;
  LinkedUniversity(this.fetch);
  @override
  Future<Json> snapshot() async {
    final Json row = await fetch();
    if (row['mode'] != 'live') throw const FormatException();
    return row;
  }
}

class Advice {
  final String text;
  final List<String> sources;
  final String reason;
  final List<String> choices;
  const Advice(this.text, this.sources, [this.reason = ''])
    : choices = const [];
  const Advice.prompt(this.text, this.choices)
    : reason = '',
      sources = const [];
  bool get review => reason.isNotEmpty;
}

class Advisor {
  final Json map, policy;
  final Json? record;
  Advisor(this.map, this.policy, this.record);
  List<Json> get courses => List<Json>.from(map['courses']);
  bool get sample => record?['mode'] == 'demo';
  bool get matched =>
      sample &&
      record?['program'] == map['program'] &&
      map['intakes'].contains(record?['intake']) &&
      record?['roadmapVersion'] == map['version'];
  Set<String> get passed => {
    for (final e in record!['transcript'])
      if (e['earned'] == true) e['code'] as String,
  };
  int credits(Iterable<Json> items) =>
      items.fold<int>(0, (s, c) => s + (c['credits'] as int));
  int get earned => credits(courses.where((c) => passed.contains(c['code'])));
  int get total => credits(courses);
  String get label =>
      record == null
          ? 'No linked student record'
          : (sample ? 'Demo' : 'Linked record') +
              ' · ' +
              record!['program'] +
              ' · ' +
              record!['intake'] +
              ' · Semester ' +
              record!['term'].toString();
  String get provenance =>
      sample
          ? 'Sample BSCS roadmap + student fixture v1'
          : 'Linked university record';
  String get snapshot =>
      label +
      (record == null
          ? ''
          : '\nCGPA ' +
              record!['cgpa'].toString() +
              (matched ? ' · $earned/$total credits' : ''));
  String
  ticket(String question, Advice result, String destination) =>
      'Batch advisor review · draft only\nTo: $destination\n$snapshot\nQuestion: $question\nReview: ' +
      (result.review ? result.reason : 'Student requested confirmation.') +
      '\nReferences: ' +
      result.sources
          .map((key) => policy['sources'][key]?['label'] ?? key)
          .join(', ');
  Json get copy => policy['conversation'];
  Advice review(String reason) => Advice(copy['fallback'], [], reason);
  Advice get missing => review(copy['initial']);
  String format(String id, Json values) => (copy['templates'][id] as String)
      .replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => values[m[1]].toString());
  String normalize(String q) => q
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim()
      .replaceAllMapped(
        RegExp(r'\b(cs|ma|ge|el|ph|en) (\d{3})\b'),
        (m) => '${m[1]}${m[2]}',
      );

  /// Only scoped records and exact roadmap keys are resolved on-device.
  Advice? recordEvidence(String raw) {
    final q = normalize(raw);
    final r = record;
    bool has(String term) => ' $q '.contains(' ${normalize(term)} ');
    if ([
      'exception',
      'override',
      'exempt me',
      'another student',
      'friend',
      'classmate',
      'my portal',
      'my points',
      'my penalty',
      'my conduct record',
      'my balance',
    ].any(has))
      return review(copy['ambiguous']);
    final codes =
        RegExp(
          r'\b[a-z]{2,6}\d{3,4}\b',
        ).allMatches(q).map((m) => m[0]!.toUpperCase()).toSet();
    final intents = {
      for (final e in (copy['recordTerms'] as Json).entries)
        if ((e.value as List).cast<String>().any(has)) e.key,
    };
    // Treat billing rules as policy questions, even when they mention semester fees.
    if (intents.contains('fees') &&
        RegExp(
          r'\b(calculate|calculated|calculation|calculating|round|rounded|rounding|drop|dropping|dropped|adjusted|adjustments)\b',
        ).hasMatch(q)) {
      intents.remove('fees');
    }
    if (codes.isNotEmpty &&
        intents.isEmpty &&
        codes.singleOrNull?.toLowerCase() == q)
      intents.add('prerequisites');
    if (intents.isEmpty) return null;
    if (intents.length > 1 ||
        codes.length > 1 ||
        (['gpa', 'cgpa'].any(has) && ['fees', 'credits', 'tuition'].any(has)))
      return review(copy['ambiguous']);
    if (r == null) return missing;
    final id = intents.single;
    Advice result(Json values) => Advice(format(id, values), [provenance]);
    switch (id) {
      case 'profile':
        return result({'name': r['profile'], 'label': label});
      case 'gpa':
        if (['semester', 'target', 'minimum', 'required', 'need'].any(has))
          return missing;
        return result(r);
      case 'fees':
        if ([
          'paid',
          'balance',
          'refund',
          'waiver',
          'installments',
          'scholarship',
        ].any(has))
          return missing;
        final Json f = r['fees'];
        return result({...f, 'sum': f['tuition'] + f['lab'] + f['services']});
      case 'faculty':
        final rows = List<Json>.from(
          r['enrolled'],
        ).where((e) => codes.isEmpty || codes.contains(e['code']));
        if (rows.isEmpty) return missing;
        return result({
          'courses': rows
              .map((e) => "${e['code']} · ${e['faculty']}")
              .join('\n'),
        });
    }
    if (!matched) return missing;
    switch (id) {
      case 'transcript':
        return result({
          'earned': earned,
          'total': total,
          'courses': courses
              .where((e) => passed.contains(e['code']))
              .map((e) => "${e['code']} · ${e['title']}")
              .join('\n'),
        });
      case 'prerequisites':
        final c =
            courses
                .where(
                  (e) =>
                      codes.isEmpty
                          ? has(e['title'])
                          : codes.contains(e['code']),
                )
                .singleOrNull;
        if (c == null) return missing;
        String list(Iterable items) =>
            items.isEmpty ? copy['noData'] : items.join(', ');
        return result({
          ...c,
          'pre': list(c['prerequisites']),
          'co': list(c['corequisites']),
          'missing': list(
            (c['prerequisites'] as List).where((k) => !passed.contains(k)),
          ),
        });
      case 'graduation':
        final finish = copy['ends'][r['intake']];
        if (finish == null ||
            courses.any(
              (c) => c['semester'] < r['term'] && !passed.contains(c['code']),
            ))
          return missing;
        return result({'finish': finish});
      case 'credits':
        final elective = credits(
          courses.where((c) => c['category'] == 'elective'),
        );
        return result({
          'earned': earned,
          'total': total,
          'remaining': total - earned,
          'core': total - elective,
          'elective': elective,
        });
      case 'recommended':
        final active = {for (final e in r['enrolled']) e['code']};
        final picks = courses.where(
          (c) =>
              c['semester'] == r['term'] &&
              r['offered'].contains(c['code']) &&
              !passed.contains(c['code']) &&
              !active.contains(c['code']) &&
              passed.containsAll(c['prerequisites']) &&
              {...passed, ...active}.containsAll(c['corequisites']),
        );
        if (picks.isEmpty) return missing;
        return result({
          'courses': picks
              .map((c) => "${c['code']} · ${c['title']} (${c['credits']} cr)")
              .join('\n'),
        });
    }
    return missing;
  }

  /// Offline policy lookup only accepts a unique source topic.
  Advice offlinePolicy(String raw) {
    final q = normalize(raw);
    bool has(String t) => ' $q '.contains(' ${normalize(t)} ');
    final code = RegExp(r'\b[12]\.\d\.\d\b').firstMatch(raw)?[0];
    if (code != null) {
      final entry = policy['grid'][code];
      if (entry == null) return missing;
      return Advice(format('grid', {'code': code, 'entry': entry}), [
        code.startsWith('1.') ? 'g32' : 'g33',
      ], copy['review']);
    }
    final hits = {
      for (final p in List<Json>.from(policy['passages']))
        if ((p['terms'] as List).cast<String>().any(has)) p['id']: p,
    };
    if (hits.keys.any({'internal', 'outbound', 'documents'}.contains))
      hits.remove('transfer');
    if (hits.containsKey('standing') &&
        !['cgpa', 'gpa', 'standing', 'probation', 'graduation'].any(has))
      hits.remove('standing');
    if (hits.length != 1) return missing;
    final p = hits.values.single;
    String body = p['summary'];
    if (p['id'] == 'points') {
      final key =
          ['academic', 'exam', 'umc'].any(has)
              ? 'academicBands'
              : ['conduct', 'disciplinary'].any(has)
              ? 'conductBands'
              : null;
      if (key != null)
        body +=
            '\n' +
            (policy[key] as Json).entries
                .map((e) => '${e.key} · ${e.value}')
                .join('\n');
    }
    return Advice(
      body,
      List<String>.from(p['refs']),
      p['id'] == 'standing' ? '' : copy['review'],
    );
  }

  Advice offlineAnswer(String raw) => recordEvidence(raw) ?? offlinePolicy(raw);

  Advice screen(
    String raw, {
    required bool internal,
    required bool recognized,
    required int prior,
    required int priorCredits,
  }) {
    final rules = map['transfer'];
    final maxCourses = courses.length ~/ 2;
    final maxCredits = rules['sampleCreditCap'] as int;
    int count = prior, hours = priorCredits;
    final lines = <String>[];
    final seen = <String>{};
    final targets = <String>{};
    if (raw.trim().isEmpty ||
        prior < 0 ||
        priorCredits < 0 ||
        prior > maxCourses ||
        priorCredits > maxCredits ||
        priorCredits < prior ||
        priorCredits > prior * 4)
      return review('Check prior exemptions and enter one course per line.');
    for (final line in raw.trim().split('\n')) {
      final parts = line.toUpperCase().split(',').map((e) => e.trim()).toList();
      if (parts.length != 3 ||
          !RegExp(r'^[A-Z0-9-]{2,15}$').hasMatch(parts.first) ||
          !seen.add(parts.first))
        return review(
          'Use unique course codes, grade and credits, one per line.',
        );
      final code = parts[0], grade = parts[1], cr = int.tryParse(parts[2]);
      if (cr == null || cr < 1 || cr > 12)
        return review('Check transcript credit hours.');
      final mapping = rules['matches'][code];
      final target = mapping?['target'];
      final course = courses.where((e) => e['code'] == target).firstOrNull;
      final prefix = '$code → ' + (target ?? 'unmapped') + ' · ';
      String decision;
      if (!internal && !recognized) {
        decision = 'Verify institution recognition.';
      } else if (course == null || internal != code.startsWith('INT')) {
        decision =
            'No sample mapping for this route. Request a syllabus review.';
      } else if (![
        'A+',
        'A',
        'A-',
        'B+',
        'B',
        'B-',
        'C+',
        'C',
        'C-',
        'D+',
        'D',
        'D-',
        'F',
      ].contains(grade)) {
        decision = 'Verify grade scale.';
      } else if (['C-', 'D+', 'D', 'D-', 'F'].contains(grade)) {
        decision =
            'Below C. Retake required coursework if no other exemption applies.';
      } else if (!mapping['content']) {
        decision =
            'Content mismatch. Complete the target course unless exempted.';
      } else if (cr != course['credits']) {
        decision = 'Credit hours differ. Committee review needed.';
      } else if (!targets.add(target)) {
        decision = 'Duplicate target. Do not count twice.';
      } else if (count >= maxCourses || hours + cr > maxCredits) {
        decision = 'Beyond the sample exemption limit. Review selection.';
      } else {
        count++;
        hours += cr;
        decision = 'Candidate · grade, content and hours match.';
      }
      lines.add(prefix + decision);
    }
    return Advice(
      'Sample only · Candidates: ${count - prior} · ${hours - prior} credits\n' +
          lines.join('\n') +
          '\nGIFT limit · $maxCourses of ${courses.length} sample courses. The $maxCredits-credit ceiling is illustrative.' +
          (internal ? '\nCheck eligibility, dues and HoD approvals.' : ''),
      ['h22', 'g15', 'Sample mappings v1'],
      'Final eligibility, prior overlap and equivalence require advisor and committee review.',
    );
  }
}
