import 'package:flutter/material.dart';
import 'workspace.dart';
import 'dart:async';
import 'main.dart' show api, Heading, palette;

class Assistant extends StatefulWidget {
  const Assistant({super.key});
  @override
  State<Assistant> createState() => _AssistantState();
}

class _AssistantState extends State<Assistant> {
  final field = TextEditingController();
  String result = '';
  List refs = [];
  String previous = '';
  String? document;
  bool busy = false;
  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  Future<void> ask() async {
    if (busy) return;
    final q = field.text.trim();
    setState(() {
      result = '';
      refs = [];
      busy = q.length >= 2;
    });
    if (!busy) {
      setState(() => result = 'Enter at least two characters.');
      return;
    }
    try {
      final data =
          (await desk.call('/ask', {
            'question': q,
            'context': previous,
            'document': document,
          }))['data'];
      if (!mounted) return;
      refs = data['citations'] as List;
      previous = q;
      desk.save({
        'id': uid(),
        'title': q,
        'kind': 'chat',
        'detail': data['answer'],
      });
      setState(() {
        result = data['answer'];
      });
    } catch (_) {
      if (mounted)
        setState(
          () =>
              result =
                  'Could not reach the library. Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Heading('Ask the document library'),
      ValueListenableBuilder<bool>(
        valueListenable: api.offline,
        builder:
            (c, offline, _) =>
                offline
                    ? const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text('Offline search · Sample guides only'),
                    )
                    : const SizedBox.shrink(),
      ),
      if (document != null)
        InputChip(
          label: const Text('Selected document'),
          onDeleted: () => setState(() => document = null),
        ),
      const Text('Open a source to check the exact passage.'),
      const SizedBox(height: 24),
      TextField(
        textInputAction: TextInputAction.search,
        controller: field,
        readOnly: busy,
        maxLength: 500,
        onSubmitted: (_) => ask(),
        decoration: const InputDecoration(
          labelText: 'Your question',
          hintText: 'When does the library open?',
        ),
      ),
      FilledButton.icon(
        onPressed: busy ? null : ask,
        icon: const Icon(Icons.arrow_forward),
        label: const Text('Ask Genie'),
      ),
      const SizedBox(height: 20),
      if (busy) const LoadingRows(),
      if (result.startsWith('Could not reach'))
        TextButton(onPressed: ask, child: const Text('Retry question')),
      if (result.isEmpty && !busy) ...[
        const SizedBox(height: 14),
        LayoutBuilder(
          builder:
              (context, c) => Stack(
                children: [
                  if (c.maxWidth > 700)
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: 200,
                      child: CustomPaint(
                        painter: _CampusLines(
                          palette(context).primary.withValues(alpha: .22),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.only(right: c.maxWidth > 700 ? 205 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Heading('Try a question'),
                        for (final q in [
                          'When does the library open on weekdays?',
                          'What do I need to borrow books?',
                          'When does registration open?',
                        ])
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.north_west,
                              color: palette(context).primary,
                            ),
                            title: Text(q),
                            onTap: () {
                              field.text = q;
                              ask();
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
        ),
      ] else if (result.isNotEmpty)
        Semantics(
          liveRegion: true,
          child: Container(
            width: double.infinity,

            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: palette(context).primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.isEmpty
                      ? 'Answers come from indexed campus documents.'
                      : result,
                  style: TextStyle(
                    fontSize: 18,
                    height: 1.5,
                    color: palette(context).onPrimaryContainer,
                  ),
                ),
                for (final ref in refs)
                  TextButton.icon(
                    icon: const Icon(Icons.open_in_new),
                    label: Text("Source · ${ref['title']}"),
                    onPressed:
                        () => openDoc(
                          context,
                          ref['document'],
                          ref['title'],
                          ref['quote'],
                        ),
                  ),
                if (refs.isNotEmpty)
                  Wrap(
                    children: [
                      TextButton(
                        onPressed:
                            () => setState(
                              () => document = refs.first['document'],
                            ),
                        child: const Text('Ask this document'),
                      ),
                      for (final score in ['Helpful', 'Unhelpful'])
                        TextButton(
                          onPressed: () {
                            desk.save({
                              'kind': 'feedback',
                              'id': uid(),
                              'title': previous,
                              'detail': score,
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Feedback recorded'),
                              ),
                            );
                          },
                          child: Text(score),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      if (desk.of('chat').isNotEmpty)
        ExpansionTile(
          title: const Text('Recent questions'),
          children: [
            for (final e in desk.of('chat').reversed.take(10))
              ListTile(
                title: Text(e['title']),
                subtitle: Text(e['detail']),
                onTap: () {
                  field.text = e['title'];
                },
                trailing: remove(context, e),
              ),
          ],
        ),
    ],
  );
}

class Documents extends StatefulWidget {
  const Documents({super.key});
  @override
  State<Documents> createState() => DocumentsState();
}

Future<dynamic> cached(String path) async {
  try {
    final r = await api.request(path);
    if (r is Map && r['text'] != null)
      desk.prefs?.setString('doc:$path', r['text']);
    return r;
  } catch (_) {
    final saved = desk.prefs?.getString('doc:$path');
    if (saved != null) return {'text': saved, 'cached': true};
    rethrow;
  }
}

void openDoc(BuildContext context, String id, String title, String? quote) {
  final data = cached('/documents/$id');
  showDialog<void>(
    context: context,
    builder:
        (c) => AlertDialog(
          title: Text(title),
          scrollable: true,
          content: FutureBuilder(
            future: data,
            builder: (c, s) {
              if (!s.hasData)
                return Text(
                  s.hasError
                      ? 'Unavailable offline. Open online once to cache.'
                      : 'Loading…',
                );
              final String body = s.data['text'];
              final index = quote == null ? -1 : body.indexOf(quote);
              return Column(
                children: [
                  if (s.data['cached'] == true) const Text('Offline copy'),
                  if (index < 0)
                    SelectableText(body)
                  else
                    SelectableText.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: body.substring(0, index)),
                          TextSpan(
                            text: quote,
                            style: TextStyle(
                              backgroundColor: palette(c).primaryContainer,
                              color: palette(c).onPrimaryContainer,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          TextSpan(text: body.substring(index + quote!.length)),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Close'),
            ),
          ],
        ),
  );
}

class DocumentsState extends State<Documents> {
  late Future<dynamic> data = api.request('/documents');
  Timer? timer;
  bool saved = false;
  String query = '';
  Future<void> reload() async {
    search();
    try {
      await data;
    } catch (_) {
      /* FutureBuilder presents retry. */
    }
  }

  void search() {
    setState(
      () =>
          data = api.request(
            query.isEmpty
                ? '/documents'
                : '/search?q=${Uri.encodeQueryComponent(query)}',
          ),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Heading('Campus library'),
      ValueListenableBuilder<bool>(
        valueListenable: api.offline,
        builder:
            (c, offline, _) =>
                offline
                    ? const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text('Offline · Sample guides and saved copies'),
                    )
                    : const SizedBox.shrink(),
      ),
      TextField(
        onChanged: (s) {
          query = s.trim();
          timer?.cancel();
          timer = Timer(const Duration(milliseconds: 350), search);
        },
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search),
          labelText: 'Search titles and passages',
        ),
      ),
      FilterChip(
        label: const Text('Bookmarks'),
        selected: saved,
        onSelected: (v) => setState(() => saved = v),
      ),
      FutureBuilder(
        future: data,
        builder: (c, s) {
          if (!saved && s.hasError)
            return TextButton(
              onPressed: search,
              child: const Text('Library unavailable. Retry'),
            );
          if (!saved && !s.hasData) return const LoadingRows();
          final rows =
              saved
                  ? desk
                      .of('bookmark')
                      .where(
                        (e) => e['title'].toLowerCase().contains(
                          query.toLowerCase(),
                        ),
                      )
                      .toList()
                  : s.data as List;
          if (rows.isEmpty)
            return Text(
              saved
                  ? 'Bookmark a guide to find it here.'
                  : 'No matches. Try a shorter search.',
            );
          return Column(
            children: [
              for (final e in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.description_outlined,
                    color: palette(c).primary,
                  ),
                  title: Text(e['title']),
                  subtitle:
                      e['quote'] == null
                          ? null
                          : Text(
                            e['quote'],
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                  onTap: () => openDoc(c, e['id'], e['title'], e['quote']),
                  trailing: IconButton(
                    tooltip: 'Toggle bookmark',
                    icon: Icon(
                      desk.of('bookmark').any((r) => r['id'] == e['id'])
                          ? Icons.bookmark
                          : Icons.bookmark_outline,
                    ),
                    onPressed: () {
                      final id = e['id'];
                      desk.save({
                        'id': id,
                        'kind': 'bookmark',
                        'title': e['title'],
                      }, remove: desk.of('bookmark').any((r) => r['id'] == id));
                      unawaited(
                        cached('/documents/$id').catchError((_) => null),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

double? target(double current, double earned, double goal, double future) {
  if (![current, earned, goal, future].every((v) => v.isFinite && v >= 0) ||
      current > 4 ||
      goal > 4 ||
      future <= 0)
    return null;
  return ((goal * (earned + future) - current * earned) / future)
      .clamp(0, double.infinity)
      .toDouble();
}

class Planner extends StatefulWidget {
  const Planner({super.key});
  @override
  State<Planner> createState() => _PlannerState();
}

class _PlannerState extends State<Planner> {
  final inputs = ['3.0', '60', '3.2', '20'];
  final courses = [(3, 4.0), (3, 3.0)];
  bool semester = false;
  @override
  Widget build(BuildContext context) {
    final values = inputs.map((s) => double.tryParse(s) ?? double.nan).toList();
    final g = target(values[0], values[1], values[2], values[3]);
    final avg =
        courses.fold<double>(0, (s, c) => s + c.$1 * c.$2) /
        courses.fold<int>(0, (s, c) => s + c.$1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Heading('Plan your grades'),
        Wrap(
          spacing: 10,
          children: [
            for (final mode in [false, true])
              ChoiceChip(
                selected: semester == mode,
                label: Text(mode ? 'Semester GPA' : 'Target GPA'),
                onSelected: (_) => setState(() => semester = mode),
              ),
          ],
        ),
        const SizedBox(height: 22),
        if (!semester)
          LayoutBuilder(
            builder: (context, c) {
              final units =
                  c.maxWidth / MediaQuery.textScalerOf(context).scale(1);
              final count =
                  units >= 900
                      ? 4
                      : units >= 450
                      ? 2
                      : 1;
              return Wrap(
                spacing: 18,
                runSpacing: 20,
                children: [
                  for (int i = 0; i < 4; i++)
                    SizedBox(
                      width: (c.maxWidth - 18 * (count - 1)) / count,
                      child: TextFormField(
                        initialValue: inputs[i],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              [
                                'Current GPA',
                                'Earned credits',
                                'Target GPA',
                                'Remaining credits',
                              ][i],
                        ),
                        onChanged: (s) => setState(() => inputs[i] = s),
                      ),
                    ),
                ],
              );
            },
          )
        else ...[
          for (int i = 0; i < courses.length; i++)
            Wrap(
              spacing: 14,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Course ${i + 1}'),
                DropdownButton<int>(
                  value: courses[i].$1,
                  items: [
                    for (int c = 1; c <= 6; c++)
                      DropdownMenuItem(value: c, child: Text('$c cr')),
                  ],
                  onChanged:
                      (c) => setState(() => courses[i] = (c!, courses[i].$2)),
                ),
                DropdownButton<double>(
                  value: courses[i].$2,
                  items: [
                    for (final p in [
                      4.0,
                      3.7,
                      3.3,
                      3.0,
                      2.7,
                      2.3,
                      2.0,
                      1.7,
                      1.3,
                      1.0,
                      0.0,
                    ])
                      DropdownMenuItem(value: p, child: Text('$p pts')),
                  ],
                  onChanged:
                      (p) => setState(() => courses[i] = (courses[i].$1, p!)),
                ),
                IconButton(
                  tooltip: 'Remove course ${i + 1}',
                  onPressed:
                      courses.length > 1
                          ? () => setState(() => courses.removeAt(i))
                          : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ],
            ),
          TextButton(
            onPressed: () => setState(() => courses.add((3, 4.0))),
            child: const Text('Add course'),
          ),
        ],
        const SizedBox(height: 28),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: palette(context).primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Heading(
                  semester
                      ? 'Semester GPA  ${avg.toStringAsFixed(2)}'
                      : g == null
                      ? 'Check GPA (0–4) and credit values.'
                      : g > 4
                      ? 'Target exceeds the 4.0 scale.'
                      : 'Required average  ${g.toStringAsFixed(2)}',
                ),
              ),
              if (semester || (g != null && g <= 4))
                LinearProgressIndicator(
                  value: (semester ? avg : g!) / 4,
                  minHeight: 9,
                  borderRadius: BorderRadius.circular(5),
                  semanticsLabel: 'Grade points on a four point scale',
                  backgroundColor: palette(context).surface,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const GradeHistory(),
        const Text(
          'Planning estimate on a 4.0 scale. Edit the example values to use your own grades.',
        ),
      ],
    );
  }
}

// The paired gables and glazed central bay echo the main block.
class _CampusLines extends CustomPainter {
  final Color color;
  const _CampusLines(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final pen =
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25;
    canvas.translate(0, (size.height - 136) / 2);
    void line(double x, double y, double u, double v) =>
        canvas.drawLine(Offset(x, y), Offset(u, v), pen);
    for (final x in [18.0, 146.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, 134)
          ..lineTo(x, 55)
          ..lineTo(x + 18, 6)
          ..lineTo(x + 36, 55)
          ..lineTo(x + 36, 134),
        pen,
      );
      line(x + 18, 6, x + 18, 55);
      for (double y = 55; y < 130; y += 20) {
        line(x, y, x + 36, y);
        line(x + 14, y, x + 14, y + 13);
        line(x + 22, y, x + 22, y + 13);
      }
    }
    for (double y = 44; y <= 124; y += 10) {
      line(54, y, 146, y);
    }
    for (double x = 54; x <= 146; x += 11.5) {
      line(x, 44, x, 134);
    }
    line(0, 134, 200, 134);
  }

  @override
  bool shouldRepaint(_CampusLines oldDelegate) => oldDelegate.color != color;
}

class LoadingRows extends StatelessWidget {
  const LoadingRows({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: 'Loading',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final width in [1.0, .8, .55])
          FractionallySizedBox(
            widthFactor: width,
            child: Container(
              height: 14,
              margin: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                color: palette(context).primaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
      ],
    ),
  );
}
