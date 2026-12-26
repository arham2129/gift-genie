import 'package:flutter/material.dart';
import 'main.dart' show api, Heading, palette;

class Assistant extends StatefulWidget {
  const Assistant({super.key});
  @override
  State<Assistant> createState() => _AssistantState();
}

class _AssistantState extends State<Assistant> {
  final field = TextEditingController();
  String result = '', source = '';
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
      source = '';
      result = '';
      busy = q.length >= 2;
    });
    if (!busy) {
      setState(() => result = 'Enter at least two characters.');
      return;
    }
    try {
      final data = (await api.request('/ask', q))['data'];
      if (!mounted) return;
      final refs = data['citations'] as List;
      setState(() {
        result = data['answer'];
        if (refs.isNotEmpty) source = refs.first['title'];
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
      const Text(
        'Genie searches indexed passages and cites the document it finds.',
      ),
      const SizedBox(height: 24),
      TextField(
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
      SizedBox(height: 4, child: busy ? const LinearProgressIndicator() : null),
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
                if (source.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: Text(
                      'Source · $source',
                      style: TextStyle(
                        color: palette(context).onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class Documents extends StatefulWidget {
  const Documents({super.key});
  @override
  State<Documents> createState() => _DocumentsState();
}

class _DocumentsState extends State<Documents> {
  late Future<dynamic> data = api.request('/documents');
  String query = '';
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Heading('Campus library'),
      const Text('Open a document to read the full text used by Genie.'),
      const SizedBox(height: 22),
      TextField(
        onChanged: (s) => setState(() => query = s.toLowerCase()),
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search),
          labelText: 'Find a document',
        ),
      ),
      const SizedBox(height: 20),
      FutureBuilder(
        future: data,
        builder: (context, s) {
          if (s.hasError)
            return TextButton(
              onPressed: () => setState(() => data = api.request('/documents')),
              child: const Text('Library unavailable. Retry'),
            );
          if (!s.hasData) return const LinearProgressIndicator();
          final rows = (s.data as List).where(
            (d) => d['title'].toString().toLowerCase().contains(query),
          );
          if (rows.isEmpty) return const Text('No matching documents.');
          return Column(
            children: [
              for (final d in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: palette(context).primaryContainer,
                    child: Icon(
                      Icons.description_outlined,
                      color: palette(context).onPrimaryContainer,
                    ),
                  ),
                  title: Text(
                    d['title'],
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  minTileHeight: 76,
                  trailing: const Icon(Icons.chevron_right),
                  onTap:
                      () => showDialog(
                        context: context,
                        builder:
                            (context) => AlertDialog(
                              title: Text(d['title']),
                              scrollable: true,
                              content: FutureBuilder(
                                future: api.request('/documents/${d["id"]}'),
                                builder:
                                    (context, s) => SelectableText(
                                      s.hasData
                                          ? s.data['text']
                                          : s.hasError
                                          ? 'Unable to load this document.'
                                          : 'Loading…',
                                    ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Close'),
                                ),
                              ],
                            ),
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
