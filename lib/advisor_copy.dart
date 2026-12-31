import 'advisor.dart';

// Older saved turns may carry the file identifier instead of a display label.
String readableSource(String key) =>
    RegExp(r'\.json\s*#\d+$', caseSensitive: false).hasMatch(key)
        ? 'Advisor Q&A'
        : key;

Advice advisorFallback(String? reason) {
  switch (reason) {
    case 'program_required':
      return const Advice(
        'Which degree program do you mean?',
        [],
        'Include the program name in your question so I can check the right requirements.',
      );
    case 'outside_records':
      return const Advice(
        'I couldn’t find this topic in the verified advising records.',
        [],
        'I can help with courses, credit hours and university policies.',
      );
    case 'connection':
      return const Advice(
        'I couldn’t reach the advising service.',
        [],
        'Check the connection and try again in a moment.',
      );
    default:
      return const Advice(
        'I couldn’t find a reliable answer to that question.',
        [],
        'Try rephrasing it with your program and semester, or ask your batch advisor.',
      );
  }
}

// Split only complete lists with explicit credit units. Keep names, qualifiers
// and supplied totals intact. Never calculate a missing total from the list.
String formatCourseList(String text) {
  final colon = text.indexOf(':');
  if (colon < 1 || text.contains('\n')) return text;
  final heading = text.substring(0, colon);
  if (!RegExp(
    r'\b(courses?|semester|credits?)\b',
    caseSensitive: false,
  ).hasMatch(heading))
    return text;
  final items = text
      .substring(colon + 1)
      .trim()
      .replaceFirst(RegExp(r'\.$'), '')
      .split(
        RegExp(
          r'(?<=credits\)),\s+(?:and\s+)?|(?<=credits),\s+(?:and\s+)?|(?<=credit\)),\s+(?:and\s+)?|(?<=credit),\s+(?:and\s+)?',
        ),
      );
  String? total;
  final last = RegExp(
    r'^totaling (\d+ credits?)$',
    caseSensitive: false,
  ).firstMatch(items.last);
  if (last != null) total = items.removeLast().substring('totaling '.length);
  if (items.length < 2 ||
      items.any((item) => !RegExp(r'\d+ credits?\)?$').hasMatch(item)))
    return text;
  final header = heading.replaceFirst(
    RegExp(r' (?:with courses|including)$'),
    '',
  );
  return [
    header,
    for (final item in items) '• $item',
    if (total != null) 'Total · $total',
  ].join('\n');
}
