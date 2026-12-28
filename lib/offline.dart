import 'package:flutter/services.dart';

const demo = appFlavor == 'demo';

const locations = [
  {
    'title': 'Room 204',
    'detail': 'Teaching block · Level 2',
    'info': 'Data Structures',
  },
  {
    'title': 'Lab 04',
    'detail': 'Computing block · Level 1',
    'info': 'Software Engineering',
  },
  {
    'title': 'Room 112',
    'detail': 'Teaching block · Level 1',
    'info': 'Database Systems',
  },
  {
    'title': 'Library',
    'detail': 'Main block · Ground floor',
    'info': 'Books and study areas',
  },
  {
    'title': 'Academic office',
    'detail': 'Main block · Level 1',
    'info': 'Registration and course advice',
  },
];

const guides = {
  'Library guide': [
    'The library opens at 8 AM on weekdays.',
    'Bring your student identification card to borrow books.',
    'Quiet study areas are on the ground floor of the main block.',
  ],
  'Academic calendar': [
    'Course registration opens on Monday at 9 AM.',
    'For registration help, visit the academic office on level 1 of the main block.',
  ],
  'Student handbook': [
    'Software Engineering meets in Lab 04 in the computing block.',
    'The sample attendance target is 75%. Excused and cancelled sessions are excluded from the count.',
  ],
  'GPA guide': [
    'Grades use a four-point scale, from 0.0 to 4.0.',
    'To calculate semester GPA, multiply each grade by its credits, add the products and divide by total credits.',
  ],
};

Set<String> terms(String text) {
  const aliases = {
    'opening': 'opens',
    'open': 'opens',
    'books': 'book',
    'weekdays': 'weekday',
    'register': 'registration',
    'id': 'identification',
    'grades': 'grade',
    'labs': 'lab',
    'borrowing': 'borrow',
  };
  const skip = {
    'the',
    'a',
    'an',
    'do',
    'i',
    'on',
    'what',
    'when',
    'where',
    'is',
    'can',
    'does',
    'are',
    'it',
    'to',
    'need',
    'for',
    'of',
    'in',
    'at',
    'how',
    'my',
    'and',
    'that',
    'time',
    'please',
    'with',
    'you',
    'from',
    'this',
    'your',
    'get',
  };
  return RegExp('[a-z0-9]+')
      .allMatches(text.toLowerCase())
      .map((m) => m.group(0)!)
      .where((v) => !skip.contains(v))
      .map((v) => aliases[v] ?? v)
      .toSet();
}

dynamic localRequest(String path, [Map<String, dynamic>? payload]) {
  final uri = Uri.parse(path);
  if (uri.path == '/places') return locations;
  final docs = [
    for (final e in guides.entries)
      {
        'id': 'sample-${guides.keys.toList().indexOf(e.key)}',
        'title': e.key,
        'text': e.value.join('\n'),
      },
  ];
  if (uri.path == '/documents') return docs;
  if (uri.path.startsWith('/documents/'))
    return docs.firstWhere((d) => d['id'] == uri.pathSegments.last);
  if (uri.path == '/search') {
    final q = terms(uri.queryParameters['q'] ?? '');
    return [
      for (final d in docs)
        if (terms(d.values.join(' ')).containsAll(q))
          {...d, 'quote': d['text']},
    ];
  }
  if (uri.path != '/ask' || payload == null)
    throw const FormatException('Connect to a server to use this feature.');
  final String question = payload['question'];
  final q = terms(question);
  if (RegExp(r'\b(it|there|that)\b', caseSensitive: false).hasMatch(question))
    q.addAll(terms(payload['context'] ?? ''));
  Map<String, dynamic>? best;
  double score = 0;
  for (final d in docs) {
    if (payload['document'] != null && payload['document'] != d['id']) continue;
    final lines = guides[d['title']]!;
    for (var i = 0; i < lines.length; i++) {
      final matched = terms(lines[i]).intersection(q);
      final value =
          matched.length + .25 * terms(d['title']!).intersection(q).length;
      if (matched.isNotEmpty &&
          matched.length * 2 >= q.length &&
          value > score) {
        score = value;
        best = {
          'document': d['id'],
          'title': d['title'],
          'quote': lines[i],
          'chunk': i,
        };
      }
    }
  }
  return {
    'data': {
      'answer':
          best?['quote'] ??
          'No matching passage in the sample guides. Try library hours, registration or GPA.',
      'citations': [if (best != null) best],
    },
  };
}

List<Map<String, dynamic>> fixtures(DateTime now) {
  final pkt = now.toUtc().add(const Duration(hours: 5));
  final today = pkt.weekday - 1;
  const courses = [
    'Data Structures',
    'Software Engineering',
    'Database Systems',
  ];
  const rooms = ['Room 204', 'Lab 04', 'Room 112'];
  final entries = <Map<String, dynamic>>[
    {
      'kind': 'profile',
      'title': 'Ayesha Khan',
      'detail': 'Computer Science · Semester 5',
      'id': 'profile',
      'value': 30,
    },
    for (int i = 0; i < 4; i++)
      {
        'kind': 'grade',
        'title': 'Semester ${i + 1}',
        'credits': 15,
        'value': [3.1, 3.4, 3.5, 3.6][i],
        'id': 'g$i',
      },
    for (int i = 0; i < 4; i++)
      {
        'kind': 'task',
        'id': 't$i',
        'title':
            [
              'Submit lab report',
              'Revise graph traversal',
              'Prepare schema diagram',
              'Read chapter 4',
            ][i],
        'detail': courses[(i + 1) % 3],
        'due':
            now
                .add(Duration(minutes: [20, 1440, -180, -1440][i]))
                .millisecondsSinceEpoch,
        'done': i == 3,
      },
  ];
  for (int day = 0; day < 5; day++) {
    for (int i = 0; i < 3; i++) {
      final minute = 540 + 120 * i;
      entries.add({
        'kind': 'class',
        'id': 'c$day-$i',
        'day': day,
        'start': minute,
        'end': minute + 90,
        'title': courses[i],
        'detail': rooms[i],
      });
    }
  }
  // Include a session close to launch even on weekends and after hours.
  final soon = pkt.add(const Duration(minutes: 25));
  final start = soon.hour * 60 + soon.minute;
  if (start < 1380 && (today >= 5 || start + 60 <= 540 || start >= 870)) {
    entries.add({
      'kind': 'class',
      'id': 'extra',
      'day': soon.weekday - 1,
      'start': start,
      'end': start + 60,
      'title': 'Project workshop',
      'detail': 'Lab 04',
    });
  }
  for (int i = 0; i < 3; i++) {
    for (int n = 12; n > 0; n--) {
      final date = pkt
          .subtract(Duration(days: n))
          .toIso8601String()
          .substring(0, 10);
      entries.add({
        'id': 'm$i:$date',
        'kind': 'mark',
        'title': courses[i],
        'detail': n <= [1, 3, 4][i] ? 'Absent' : 'Present',
      });
    }
  }
  return entries;
}
