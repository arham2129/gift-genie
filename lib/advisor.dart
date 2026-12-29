import 'dart:convert';
import 'package:flutter/services.dart';

typedef Json = Map<String, dynamic>;
Future<Json> readFixture(String name) async =>
    jsonDecode(await rootBundle.loadString('assets/advisor/$name.v1.json'));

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
  const Advice(this.text, this.sources, [this.reason = '']);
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
  Advice review(String reason) =>
      Advice('Please ask your batch advisor to confirm.', [], reason);
  List<Json> get passages => List<Json>.from(policy['passages']);
  Advice cite(String topic, {String extra = '', String reason = ''}) {
    final entry = passages.firstWhere((e) => e['id'] == topic);
    return Advice(
      entry['summary'] + extra,
      List<String>.from(entry['refs']),
      reason,
    );
  }

  Advice answer(String raw) {
    final q = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9.]+'), ' ')
        .trim()
        .replaceAllMapped(
          RegExp(r'\b(cs|ma|ge|el|ph|en) (\d{3})\b'),
          (m) => '${m[1]}${m[2]}',
        );
    bool has(String p) => RegExp('\\b(?:$p)\\b').hasMatch(q);
    if (q.isEmpty) return review('Please clarify the question.');
    if (has(
      'overrid(e|ing)|exception|special permission|exempt me|can i skip|without taking|without passing',
    ))
      return review('Exceptions require a documented department decision.');
    if (has('gpa|cgpa') && has('credits?|tuition|fees?|faculty'))
      return review(
        'Ask one question at a time so each figure can be checked separately.',
      );
    if (has(
      'my portal|my points|my conduct record|my penalty|my deduction|my sanction|how many points do i have',
    )) {
      return cite(
        'points',
        reason:
            'No verified decision or personal points ledger is linked. Contact your advisor with the notice.',
      );
    }
    final code = RegExp(r'\b[12]\.\d\.\d\b').firstMatch(q)?[0];
    if (code != null) {
      final entry = policy['grid'][code];
      if (entry == null)
        return review('Confirm the exact code and grid on the notice.');
      return Advice(
        'Handbook $code · $entry. This is a reference band, not a portal balance.',
        [code.startsWith('1.') ? 'g32' : 'g33'],
        'Confirm the assigned points, repeat history and academic effect with the committee.',
      );
    }
    if (has('another student|friend|other student|someone else|classmate'))
      return review('Only your own verified record can be used.');
    if (has(
      'scholarship|refund|visa|waiver|attendance|parking|bus|housing|internship policy',
    ))
      return review('A separate policy or individual decision is needed.');
    final topics = {
      for (final p in passages)
        if ((p['terms'] as List).any((t) => has(t))) p['id'] as String,
    };
    if (has('change department|switch department|department change'))
      topics.add('internal');
    if (has('transfers?|transferring|migration|equivalenc(e|ies)')) {
      topics.add('transfer');
      if (has('documents?|paperwork|checklist')) topics.add('documents');
      if (has('out|outbound|leaving|destination|to another institution'))
        topics.add('outbound');
      if (has('department|departments|major|internal')) topics.add('internal');
    }
    if (has('prerequisites?|co ?requisites?|pre requisites?|required for'))
      topics.remove('standing');
    if (has('appeal|challenge|contest') && has('grade|f|marks'))
      topics.add('grade');
    if (has('disciplinary|discipline|dc|conduct') &&
        has('appeal|committee|decision'))
      topics.add('discipline');
    if (has('deducted|deductions|points?|umc|penalty|penalties') &&
        !has('grade point average'))
      topics.add('points');
    if (topics.any({'outbound', 'internal', 'documents'}.contains))
      topics.remove('transfer');
    if (topics.contains('standing') &&
        !has('cgpa|gpa|standing|probation|graduate|graduation'))
      return review('Specify a course or a degree-level GPA requirement.');
    if (topics.length > 1 && topics.contains('points') && !has('appeal'))
      topics.remove('discipline');
    if (topics.length > 1 || (has('appeal') && topics.isEmpty))
      return review(
        'Specify one case at a time. For appeals, contact your advisor immediately with the dated decision.',
      );
    if (topics.isNotEmpty) {
      final t = topics.single;
      if (t == 'points') {
        final academic = has('academic|umc|exam');
        final conduct = has('disciplinary|conduct|dc');
        String extra = '';
        if (academic != conduct) {
          final Json bands =
              policy[academic ? 'academicBands' : 'conductBands'];
          extra =
              '\n' +
              bands.entries.map((e) => e.key + ' · ' + e.value).join('\n');
        }
        return cite(
          t,
          extra: extra,
          reason:
              'Confirm the offense code, repeated offenses, total and any additional sanctions with the committee.',
        );
      }
      if (t == 'standing') {
        if (has('course|class|exam|graduate program|masters|phd|mphil|ms'))
          return review(
            'Confirm your program and course-specific pass criteria.',
          );
        return cite(
          t,
          extra:
              record == null
                  ? ''
                  : '\n$label · CGPA ' + record!['cgpa'].toString(),
        );
      }
      return cite(
        t,
        reason: switch (t) {
          'grade' || 'discipline' =>
            'Confirm the applicable appeal window and submission channel today.',
          'documents' => 'The official transfer checklist is missing.',
          'outbound' =>
            'Only the receiving institution can confirm acceptance.',
          'internal' =>
            'Department approval and individual eligibility are required.',
          _ =>
            'The Equivalence Committee must confirm the mapping and exemption limits.',
        },
      );
    }
    final r = record;
    if (r == null)
      return review(
        'No verified student record. Sign in to a linked service or request a record check.',
      );
    Advice personal(String text) => Advice(text, [provenance]);
    if (has('my profile|my program|my intake|who am i|which semester am i in'))
      return personal("${r['profile']}\n$label");
    if (has(
          'my transcript|completed courses|passed courses|completed subjects',
        ) &&
        matched) {
      return personal(
        'Earned · $earned of $total credits\n' +
            courses
                .where((c) => passed.contains(c['code']))
                .map((c) => "${c['code']} · ${c['title']}")
                .join('\n'),
      );
    }
    if (has('fees?|tuition|dues|cost|charges')) {
      if (has('paid|balance|scholarship|waiver|refund|installments?'))
        return review('A verified billing ledger or aid decision is required.');
      final f = r['fees'];
      return personal(
        'Semester charges · PKR ' +
            (f['tuition'] + f['lab'] + f['services']).toString() +
            '\nTuition ${f['tuition']} · Lab ${f['lab']} · Services ${f['services']}\nExcludes any adjustments or payments.',
      );
    }
    if (has(
      'faculty|teachers?|instructors?|teaches|teaching|enrolled|enrolments?',
    )) {
      final rows = List<Json>.from(r['enrolled']);
      final selected =
          RegExp(
            r'\b[a-z]{2,6}\d{3,4}\b',
          ).firstMatch(q)?.group(0)?.toUpperCase();
      final lines = rows
          .where((e) => selected == null || e['code'] == selected)
          .map((e) {
            final course =
                matched
                    ? courses.where((c) => c['code'] == e['code']).firstOrNull
                    : null;
            final name = course?['title'];
            return "${e['code']}${name == null ? '' : ' $name'} · ${e['faculty']}";
          });
      return lines.isEmpty
          ? review('No matching faculty assignment.')
          : personal(lines.join('\n'));
    }
    if (has('sgpa|semester gpa'))
      return review('Semester GPA requires a verified term grade report.');
    if (has('gpa|cgpa'))
      return has('need|required|target|semester|sgpa')
          ? review('Clarify which GPA threshold or semester you mean.')
          : personal('CGPA · ' + r['cgpa'].toString());
    if (!matched)
      return review(
        'No verified roadmap is available for this program and intake.',
      );
    if (has(
          'prerequisites?|pre ?reqs?|pre requisites?|co ?requisites?|coreqs?|requirements?|eligible',
        ) ||
        RegExp(r'\b[a-z]{2,6}\d{3,4}\b').hasMatch(q)) {
      final keys =
          RegExp(
            r'\b[a-z]{2,6}\d{3,4}\b',
          ).allMatches(q).map((m) => m[0]!.toUpperCase()).toSet();
      final hits =
          courses
              .where(
                (c) =>
                    keys.isEmpty
                        ? q.contains(c['title'].toString().toLowerCase())
                        : keys.contains(c['code']),
              )
              .toList();
      if (hits.length != 1 || keys.length > 1)
        return review('Enter one exact course code, for example CS302.');
      final c = hits.single;
      String list(String k) => c[k].isEmpty ? 'None listed' : c[k].join(', ');
      final missing = List<String>.from(
        c['prerequisites'],
      ).where((k) => !passed.contains(k));
      return personal(
        "${c['code']} · ${c['title']}\nPrerequisites · ${list('prerequisites')}\nCo-requisites · ${list('corequisites')}" +
            (missing.isEmpty ? '' : '\nMissing · ' + missing.join(', ')),
      );
    }
    if (has('graduat(e|ion|ing)|timeline|finish|complete my degree')) {
      final fall = r['intake'] == 'Fall 2026';
      if (courses
          .where((c) => c['semester'] < r['term'])
          .any((c) => !passed.contains(c['code'])))
        return review(
          'Unfinished earlier courses require a revised graduation plan.',
        );
      return personal(
        'Projected finish · ' +
            (fall ? 'Spring 2030' : 'Fall 2030') +
            '\nAssumes all eight terms on schedule, including outstanding requirements. Not a degree audit.',
      );
    }
    if (has('credits?|academic progress|degree progress|progress')) {
      final elective = credits(
        courses.where((c) => c['category'] == 'elective'),
      );
      return personal(
        '$earned of $total credits completed · ${total - earned} remaining\nDegree plan · ${total - elective} core and $elective elective credits. Enrolled courses are excluded from earned hours.',
      );
    }
    if (has(
      'recommend(ed|ations)?|which courses|what courses|take this semester|roadmap|register for|course suggestions|subjects this semester',
    )) {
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
      return picks.isEmpty
          ? review('No open matches. Confirm offerings with your advisor.')
          : personal(
            'Suggested this term · prerequisites met\n' +
                picks
                    .map(
                      (c) =>
                          "${c['code']} · ${c['title']} (${c['credits']} cr)",
                    )
                    .join('\n'),
          );
    }
    return review(
      'No supported answer. Please clarify with your batch advisor.',
    );
  }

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
