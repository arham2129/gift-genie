import 'package:flutter/material.dart';
import 'main.dart' show api, Heading, ink, accent, mint;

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
      Semantics(
        liveRegion: true,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 160),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: mint,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                result.isEmpty
                    ? 'Answers come from indexed campus documents.'
                    : result,
                style: const TextStyle(fontSize: 20, height: 1.5, color: ink),
              ),
              if (source.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Text(
                    'Source · $source',
                    style: const TextStyle(
                      color: accent,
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
                  leading: const Icon(
                    Icons.description_outlined,
                    color: accent,
                  ),
                  title: Text(d['title']),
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
          Wrap(
            spacing: 18,
            runSpacing: 20,
            children: [
              for (int i = 0; i < 4; i++)
                SizedBox(
                  width: 210,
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
        const Text(
          'Planning estimate on a 4.0 scale. Edit the example values to use your own grades.',
        ),
      ],
    );
  }
}
