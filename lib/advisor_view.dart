import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'advisor.dart';
import 'main.dart' show api, Heading;
import 'offline.dart' show demo;
import 'workspace.dart' show desk;
import 'tools.dart' show Guide;

class Assistant extends StatefulWidget {
  const Assistant({super.key});
  @override
  State<Assistant> createState() => _AssistantState();
}

class _AssistantState extends State<Assistant> {
  int tab = 0;
  final resultAnchor = GlobalKey();
  bool preview = false;
  String intake = 'Fall 2026';
  final field = TextEditingController(),
      rows = TextEditingController(),
      prior = TextEditingController(text: '0'),
      hours = TextEditingController(text: '0');
  bool internal = false, recognized = false;
  Advice? result;
  String asked = '';
  late Future<Advisor> data;
  @override
  void initState() {
    super.initState();
    data = load();
  }

  @override
  void dispose() {
    for (final c in [field, rows, prior, hours]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<Advisor> load() async {
    final map = await readFixture('roadmap'),
        policy = await readFixture('policy');
    Json? student;
    try {
      if (demo || api.localOnly || preview) {
        student = await SampleUniversity(intake).snapshot();
      } else if (desk.user.isNotEmpty) {
        student =
            await LinkedUniversity(() => desk.call('/advisor/me')).snapshot();
      }
    } catch (_) {
      student = null;
    }
    return Advisor(map, policy, student);
  }

  void ask(Advisor a, String q) {
    FocusScope.of(context).unfocus();
    field.text = q;
    setState(() {
      asked = q;
      result = a.answer(q);
    });
    reveal();
  }

  void reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = resultAnchor.currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: 0.1);
    });
  }

  void draft(Advisor a) {
    const address = String.fromEnvironment(
      'ADVISOR_HANDOFF_EMAIL',
      defaultValue: 'Batch advisor · destination not configured',
    );
    final text = a.ticket(asked, result!, address);
    showDialog<void>(
      context: context,
      builder:
          (c) => AlertDialog(
            scrollable: true,
            title: const Text('Review draft'),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Nothing has been sent. Check the recipient and remove sensitive information before sharing.',
                ),
                const SizedBox(height: 14),
                SelectableText(text),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('Copy draft'),
              ),
            ],
          ),
    );
  }

  Widget answer(Advisor a) {
    final reply = result!;
    return Container(
      key: resultAnchor,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Heading(reply.review ? 'Advisor review needed' : 'Answer'),
          Semantics(liveRegion: true, child: Text(reply.text)),
          for (final key in reply.sources)
            if (a.policy['sources'][key] != null)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(a.policy['sources'][key]['label']),
                children: [
                  SelectableText(a.policy['sources'][key]['url']),
                  const SizedBox(height: 12),
                ],
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(key, style: Theme.of(context).textTheme.labelLarge),
              ),
          if (reply.review) ...[const SizedBox(height: 12), Text(reply.reason)],
          TextButton.icon(
            onPressed: () => draft(a),
            icon: const Icon(Icons.forward_to_inbox_outlined),
            label: const Text('Draft advisor request'),
          ),
        ],
      ),
    );
  }

  Widget questions(Advisor a) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Heading('Ask Genie'),
      TextField(
        controller: field,
        maxLength: 350,
        minLines: 1,
        maxLines: 3,
        textInputAction: TextInputAction.search,
        onChanged: (_) {
          if (result != null) setState(() => result = null);
        },
        onSubmitted: (q) => ask(a, q),
        decoration: const InputDecoration(
          labelText: 'Academic question',
          hintText: 'Prerequisites for CS302?',
        ),
      ),
      FilledButton(
        onPressed: () => ask(a, field.text.trim()),
        child: const Text('Get answer'),
      ),
      const SizedBox(height: 16),
      if (result != null) answer(a),
      const SizedBox(height: 12),
      for (final group
          in <String, List<String>>{
            'Degree progress': [
              'How many credits remain?',
              'Which courses are recommended this semester?',
              'Prerequisites and co-requisites for CS302?',
              'When can I graduate?',
            ],
            'GPA, faculty and fees': [
              'What is my CGPA?',
              'Minimum CGPA for good standing?',
              'Who teaches my enrolled courses?',
              'Semester fees?',
            ],
            'Credit transfer': [
              'What are the credit transfer rules?',
              'Which transfer documents are required?',
              'Change department',
              'How do I transfer out of GIFT?',
            ],
            'Grades and conduct': [
              'How do I appeal an F grade?',
              'Appeal a disciplinary decision',
              'Conduct points',
              'Academic UMC points',
            ],
          }.entries)
        ExpansionTile(
          title: Text(group.key),
          children: [
            for (final q in group.value)
              ListTile(title: Text(q), onTap: () => ask(a, q)),
          ],
        ),
      if (a.matched)
        ExpansionTile(
          title: const Text('Eight-semester sample plan'),
          children: [
            for (int i = 1; i <= 8; i++)
              ExpansionTile(
                title: Text('Semester $i'),
                children: [
                  for (final c in a.courses.where((e) => e['semester'] == i))
                    ListTile(
                      title: Text("${c['code']} · ${c['title']}"),
                      subtitle: Text(
                        "${c['credits']} credits · ${c['category']}",
                      ),
                      onTap: () => ask(a, "Prerequisites for ${c['code']}?"),
                    ),
                ],
              ),
          ],
        ),
    ],
  );
  Widget transfer(Advisor a) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Heading('Screen a transcript'),
      const Text(
        'Practice only · simulated BSCS mappings. Omit names and student IDs. Entries stay in memory on this device.',
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Changing department at GIFT'),
        value: internal,
        onChanged:
            (v) => setState(() {
              internal = v;
              result = null;
              recognized = false;
            }),
      ),
      if (!internal)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Institution recognition verified'),
          value: recognized,
          onChanged:
              (v) => setState(() {
                recognized = v!;
                result = null;
              }),
        ),
      TextButton(
        onPressed:
            () => setState(() {
              rows.text =
                  internal ? 'INT101,B,4' : a.map['transfer']['example'];
              result = null;
            }),
        child: const Text('Load sample transcript'),
      ),
      TextField(
        controller: rows,
        maxLines: 5,
        maxLength: 1200,
        onChanged: (_) => setState(() => result = null),
        decoration: const InputDecoration(
          labelText: 'Course, grade, credits',
          hintText: 'EXT101,A,4',
        ),
      ),
      for (final c in [prior, hours])
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() => result = null),
            decoration: InputDecoration(
              labelText:
                  c == prior
                      ? 'Previously exempted courses'
                      : 'Previously exempted credits',
            ),
          ),
        ),
      FilledButton(
        onPressed: () {
          FocusScope.of(context).unfocus();
          setState(() {
            asked =
                internal
                    ? 'Review my department transfer'
                    : 'Review my inbound transfer';
            result = a.screen(
              rows.text,
              internal: internal,
              recognized: recognized,
              prior: int.tryParse(prior.text) ?? -1,
              priorCredits: int.tryParse(hours.text) ?? -1,
            );
          });
          reveal();
        },
        child: const Text('Check courses'),
      ),
      if (result != null) ...[const SizedBox(height: 16), answer(a)],
    ],
  );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 6,
        children: [
          for (int i = 0; i < 3; i++)
            ChoiceChip(
              label: Text(['Advisor', 'Transfer', 'Guides'][i]),
              selected: tab == i,
              onSelected:
                  (_) => setState(() {
                    tab = i;
                    result = null;
                  }),
            ),
        ],
      ),
      const SizedBox(height: 16),
      if (tab == 2)
        const Guide()
      else
        FutureBuilder<Advisor>(
          future: data,
          builder: (c, s) {
            if (s.hasError)
              return const Text(
                'Reference data unavailable. Contact your batch advisor.',
              );
            if (s.connectionState != ConnectionState.done)
              return const LinearProgressIndicator();
            final a = s.requireData;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(a.label, style: Theme.of(context).textTheme.titleSmall),
                if (!demo && !api.localOnly && (preview || a.record == null))
                  TextButton(
                    onPressed:
                        () => setState(() {
                          preview = !preview;
                          result = null;
                          data = load();
                        }),
                    child: Text(
                      preview
                          ? 'Exit sample workspace'
                          : 'Explore sample BSCS data',
                    ),
                  ),
                if (a.sample) ...[
                  const Text(
                    'Simulated records, fees and roadmap. No live GIFT connection.',
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final t in a.map['intakes'])
                        ChoiceChip(
                          label: Text(t),
                          selected: t == intake,
                          onSelected:
                              (_) => setState(() {
                                intake = t;
                                data = load();
                                result = null;
                              }),
                        ),
                    ],
                  ),
                ] else
                  TextButton(
                    onPressed:
                        () => setState(() {
                          data = load();
                          result = null;
                        }),
                    child: const Text('Refresh student record'),
                  ),
                Text(
                  a.policy['scope'],
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                if (tab == 0) questions(a) else transfer(a),
              ],
            );
          },
        ),
    ],
  );
}
