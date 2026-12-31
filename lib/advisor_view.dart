import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'advisor_repository.dart';
import 'advisor_copy.dart';
import 'advisor_flow.dart';
import 'advisor.dart';
import 'main.dart' show api, Heading;
import 'navigation.dart';
import 'offline.dart' show demo;
import 'workspace.dart' show desk;
import 'tools.dart' show Guide;

typedef Attachment = ({String name, Uint8List bytes});
typedef Turn =
    ({String question, Advice reply, bool expanded, Attachment? attachment});

class Conversation {
  final flow = AdvisorFlow();
  bool pinned = false;
  final turns = <Turn>[];
  String draft = '';
  Attachment? pending;
  String get title => turns.first.question;
  Map<String, dynamic> toJson() => {
    'pinned': pinned,
    if (flow.active) 'followup': [flow.slot!.name, flow.original, flow.course],
    'turns': [
      for (final t in turns)
        [
          t.question,
          t.reply.text,
          t.reply.sources,
          t.reply.reason,
          t.expanded,
          t.reply.choices,
        ],
    ],
  };
  Conversation();
  Conversation.restore(Map<String, dynamic> saved) {
    pinned = saved['pinned'];
    final pending = saved['followup'];
    if (pending != null) {
      flow.slot = Slot.values.byName(pending[0]);
      flow.original = pending[1];
      flow.course = pending[2];
    }
    for (final row in saved['turns']) {
      turns.add((
        question: row[0] as String,
        reply:
            row.length > 5 && row[5].isNotEmpty
                ? Advice.prompt(row[1], List<String>.from(row[5]))
                : Advice(row[1], List<String>.from(row[2]), row[3]),
        expanded: row[4] as bool,
        attachment: null,
      ));
    }
  }
}

class ChatDrawer extends StatefulWidget {
  final List<Conversation> chats;
  final VoidCallback save;
  const ChatDrawer(this.chats, this.save, {super.key});
  @override
  State<ChatDrawer> createState() => _ChatDrawerState();
}

class _ChatDrawerState extends State<ChatDrawer> {
  bool searching = false;
  String query = '';
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Drawer(
      width: MediaQuery.sizeOf(context).width * .81,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 10, 16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child:
                        searching
                            ? TextField(
                              autofocus: true,
                              decoration: const InputDecoration(
                                hintText: 'Search chats',
                              ),
                              onChanged:
                                  (v) => setState(
                                    () => query = v.trim().toLowerCase(),
                                  ),
                            )
                            : Text(
                              'GIFT Genie',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                  ),
                  IconButton(
                    tooltip: searching ? 'Close search' : 'Search chats',
                    icon: Icon(searching ? Icons.close : Icons.search),
                    onPressed:
                        () => setState(() {
                          searching = !searching;
                          query = '';
                        }),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  children: [
                    for (final pin in [true, false]) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 24, 0, 10),
                        child: Text(
                          pin ? 'Pinned' : 'Recents',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (!widget.chats.any((chat) => matches(chat, pin)))
                        Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text(
                            searching
                                ? 'No matches'
                                : pin
                                ? 'No pinned chats'
                                : 'No recent chats',
                            style: TextStyle(color: c.onSurfaceVariant),
                          ),
                        ),
                      for (final chat in widget.chats.where(
                        (v) => matches(v, pin),
                      ))
                        ListTile(
                          contentPadding: const EdgeInsets.only(left: 4),
                          leading:
                              pin
                                  ? const Icon(Icons.chat_bubble_outline)
                                  : null,
                          title: Text(
                            chat.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => Navigator.pop(context, chat),
                          trailing: PopupMenuButton<String>(
                            tooltip: 'Chat options',
                            onSelected: (v) {
                              setState(() {
                                if (v == 'Delete') {
                                  widget.chats.remove(chat);
                                } else {
                                  chat.pinned = !pin;
                                }
                              });
                              widget.save();
                            },
                            itemBuilder:
                                (_) => [
                                  for (final v in [
                                    pin ? 'Unpin' : 'Pin',
                                    'Delete',
                                  ])
                                    PopupMenuItem(value: v, child: Text(v)),
                                ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, Conversation()),
                  icon: const Icon(Icons.edit_square),
                  label: const Text('New chat'),
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool matches(Conversation chat, bool pin) =>
      chat.pinned == pin &&
      chat.turns.any(
        (t) => '${t.question} ${t.reply.text}'.toLowerCase().contains(query),
      );
}

class Assistant extends StatefulWidget {
  const Assistant({super.key});
  @override
  State<Assistant> createState() => _AssistantState();
}

class _AssistantState extends State<Assistant> {
  final input = FocusNode();
  bool sources = false;
  Conversation current = Conversation();
  final chats = <Conversation>[];
  List<Turn> get turns => current.turns;
  String get historyKey => 'demoChats.v1.$intake';
  void restore() {
    chats.clear();
    if (!demo) return;
    try {
      final saved =
          jsonDecode(desk.prefs?.getString(historyKey) ?? '[]') as List;
      for (final entry in saved) {
        final chat = Conversation.restore(entry);
        if (chat.turns.isNotEmpty) chats.add(chat);
      }
    } catch (_) {
      chats.clear();
    }
  }

  void save() {
    if (demo)
      desk.prefs?.setString(historyKey, jsonEncode(chats.take(40).toList()));
  }

  void openChat(Conversation next) {
    current.draft = field.text;
    setState(() {
      current = next;
      field.text = current.draft;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && thread.hasClients)
        thread.jumpTo(thread.position.maxScrollExtent);
    });
  }

  Future<void> history() async {
    input.unfocus();
    final next = await showGeneralDialog<Conversation>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close history',
      transitionDuration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 250,
      ),
      transitionBuilder:
          (c, anim, _, child) => SlideTransition(
            position: Tween(
              begin: const Offset(-1, 0),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
      pageBuilder:
          (c, _, __) => Align(
            alignment: Alignment.centerLeft,
            child: ChatDrawer(chats, save),
          ),
    );
    if (!mounted) return;
    if (next != null) {
      openChat(next);
    } else if (turns.isNotEmpty && !chats.contains(current)) {
      openChat(Conversation());
    }
  }

  Widget attachment(Attachment file, {bool removable = false}) => ListTile(
    leading: Image.memory(
      file.bytes,
      width: 36,
      height: 36,
      cacheWidth: 90,
      errorBuilder: (_, __, ___) => const Icon(Icons.attach_file),
    ),
    title: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: const Text('Local only · Not analyzed'),
    trailing:
        removable
            ? IconButton(
              tooltip: 'Remove attachment',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => current.pending = null),
            )
            : null,
  );
  Future<void> actions(Advisor a) async {
    final colors = Theme.of(context).colorScheme;
    final choice = await showDialog<String>(
      context: context,
      barrierColor: Colors.black12,
      builder:
          (c) => Dialog(
            alignment: Alignment.bottomLeft,
            insetPadding: const EdgeInsets.fromLTRB(14, 8, 14, 88),
            backgroundColor: colors.surface,
            elevation: 14,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(32),
            ),
            child: SizedBox(
              width: 280,
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 10),
                children: [
                  for (final (name, icon) in [
                    ('Camera', Icons.photo_camera_outlined),
                    ('Photos', Icons.photo_library_outlined),
                    ('Files', Icons.attach_file),
                    ('Plugins', Icons.extension_outlined),
                    ('Think harder', Icons.speed_rounded),
                  ])
                    ListTile(
                      minTileHeight: 62,
                      leading: CircleAvatar(
                        backgroundColor: colors.onSurface.withValues(
                          alpha: .08,
                        ),
                        foregroundColor: colors.onSurface,
                        child: Icon(icon),
                      ),
                      title: Text(
                        name,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      onTap: () => Navigator.pop(c, name),
                    ),
                ],
              ),
            ),
          ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'Plugins') {
      tools(a);
      return;
    }
    if (choice == 'Think harder') {
      setState(() => sources = true);
      input.requestFocus();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sources enabled. Policy links will open with your answer.',
          ),
        ),
      );
      return;
    }
    try {
      final file = await const MethodChannel(
        'gift_genie/speech',
      ).invokeMapMethod<String, dynamic>(choice);
      if (mounted && file != null)
        setState(
          () =>
              current.pending = (
                name: file['name'] as String,
                bytes: file['bytes'] as Uint8List,
              ),
        );
    } on PlatformException catch (e) {
      if (mounted)
        unavailable(
          e.code == 'attachment'
              ? 'Choose a readable file up to 5 MB.'
              : '$choice unavailable on this device.',
        );
    } on MissingPluginException {
      if (mounted) unavailable('Attachments are available on Android.');
    }
  }

  void unavailable(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  final thread = ScrollController();
  final latest = GlobalKey();
  bool preview = false;
  String intake = 'Fall 2026';
  final field = TextEditingController(),
      rows = TextEditingController(),
      prior = TextEditingController(text: '0'),
      hours = TextEditingController(text: '0');
  bool internal = false, recognized = false;
  late Future<Advisor> data;
  @override
  void initState() {
    super.initState();
    restore();
    data = load();
  }

  @override
  void dispose() {
    input.dispose();
    thread.dispose();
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

  final AdvisorRepository repository = const LocalAdvisorRepository();
  bool busy = false;
  Future<void> send(Advisor a, String prompt, {Advice? screening}) async {
    final q = prompt.trim();
    if (q.isEmpty || busy) return;
    FocusScope.of(context).unfocus();
    final origin = current;
    final expanded = sources;
    final attached = screening == null ? origin.pending : null;
    setState(() => busy = true);
    if (screening != null) origin.flow.cancel();
    final previous = origin.flow.active ? origin.flow.original : '';
    final reply =
        screening ??
        origin.flow.next(a, q, await OpenGuide.instance) ??
        await repository.ask(a, q);
    if (!mounted) return;
    setState(() => busy = false);
    if (origin != current) return;
    if (screening == null && field.text.trim() == q) field.clear();
    setState(
      () => turns.add((
        question:
            previous.isNotEmpty &&
                    reply.review &&
                    origin.flow.original == previous
                ? [
                  previous,
                  if (origin.flow.course.isNotEmpty) origin.flow.course,
                  q,
                ].join(' · ')
                : q,
        reply: reply,
        expanded: expanded,
        attachment: attached,
      )),
    );
    if (screening == null && origin.pending == attached) origin.pending = null;
    chats.remove(current);
    chats.insert(0, current);
    save();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !thread.hasClients) return;
      final target = latest.currentContext;
      if (target != null)
        Scrollable.ensureVisible(
          target,
          alignment: 0,
          duration:
              MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
    });
  }

  void draft(Advisor a, String asked, Advice result) {
    const address = String.fromEnvironment(
      'ADVISOR_HANDOFF_EMAIL',
      defaultValue: 'Batch advisor · destination not configured',
    );
    final text = a.ticket(asked, result, address);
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

  Widget response(
    Advisor a,
    Advice reply,
    String question,
    bool expanded,
    bool last,
  ) {
    if (reply.choices.isNotEmpty) {
      final theme = Theme.of(context);
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border.all(color: theme.colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(reply.text, style: theme.textTheme.titleMedium),
            if (last && current.flow.active) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final option in reply.choices)
                    ActionChip(
                      label: Text(option),
                      onPressed: busy ? null : () => send(a, option),
                    ),
                ],
              ),
              Text(
                'Or type your reply below',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      );
    }
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome, size: 19, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Genie',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: colors.primary,
                  fontSize: 16,
                ),
              ),
            ),
            if (!reply.review)
              IconButton(
                tooltip: 'Draft advisor request',
                onPressed: () => draft(a, question, reply),
                icon: const Icon(Icons.forward_to_inbox_outlined, size: 20),
                color: colors.onSurfaceVariant,
              ),
          ],
        ),
        if (reply.review) const SizedBox(height: 10),
        Semantics(
          liveRegion: true,
          child: SelectableText(
            reply.text,
            style: const TextStyle(fontSize: 16, height: 1.5),
          ),
        ),
        const SizedBox(height: 8),
        for (final key in reply.sources)
          if (a.policy['sources'][key] != null)
            ExpansionTile(
              initiallyExpanded: expanded,
              tilePadding: EdgeInsets.zero,
              title: Text(a.policy['sources'][key]['label']),
              children: [
                SelectableText(a.policy['sources'][key]['url']),
                const SizedBox(height: 12),
              ],
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Icon(
                    Icons.source_outlined,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      key == 'Sample BSCS roadmap + student fixture v1'
                          ? 'Sample BSCS plan and record'
                          : readableSource(key),
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        if (reply.review) ...[const SizedBox(height: 12), Text(reply.reason)],
        if (reply.review &&
            reply != advisorFallback('outside_records') &&
            reply != advisorFallback('connection'))
          TextButton.icon(
            onPressed: () => draft(a, question, reply),
            icon: const Icon(Icons.forward_to_inbox_outlined),
            label: const Text('Draft advisor request'),
          ),
      ],
    );
  }

  Future<void> sheet(WidgetBuilder body) async {
    FocusScope.of(context).unfocus();
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder:
          (c) => Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(c).height * .8,
                ),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: body(c),
                ),
              ),
            ),
          ),
    );
  }

  void tools(Advisor a) => sheet(
    (c) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading('Advisor tools'),
        ListTile(
          leading: const Icon(Icons.compare_arrows_rounded),
          title: const Text('Transfer'),
          subtitle: const Text('Screen sample transcript rows'),
          onTap: () {
            Navigator.pop(c);
            sheet(
              (modal) => StatefulBuilder(
                builder: (ctx, update) => transfer(a, modal, update),
              ),
            );
          },
        ),
        ListTile(
          leading: const Icon(Icons.menu_book_outlined),
          title: const Text('Guides'),
          subtitle: const Text('Search and verify a document'),
          onTap: () {
            Navigator.pop(c);
            sheet((_) => const Guide());
          },
        ),
        ListTile(
          leading: const Icon(Icons.format_list_bulleted),
          title: const Text('Browse questions'),
          onTap: () {
            Navigator.pop(c);
            sheet((ctx) => topics(a, ctx));
          },
        ),
        const Divider(),
        Text(a.label, style: Theme.of(context).textTheme.titleSmall),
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
                  onSelected: (_) {
                    Navigator.pop(c);
                    if (intake != t) reset(intakeValue: t);
                  },
                ),
            ],
          ),
        ],
        if (!demo && !api.localOnly) ...[
          if (preview || a.record == null)
            TextButton(
              onPressed: () {
                Navigator.pop(c);
                preview = !preview;
                reset();
              },
              child: Text(
                preview ? 'Exit sample workspace' : 'Explore sample BSCS data',
              ),
            ),
          if (!preview)
            TextButton(
              onPressed: () {
                Navigator.pop(c);
                reset();
              },
              child: const Text('Refresh student record'),
            ),
        ],
        Text(a.policy['scope']),
        if (turns.isNotEmpty)
          TextButton(
            onPressed: () {
              Navigator.pop(c);
              chats.remove(current);
              save();
              openChat(Conversation());
            },
            child: const Text('Clear conversation'),
          ),
      ],
    ),
  );
  void reset({String? intakeValue}) => setState(() {
    intake = intakeValue ?? intake;
    current = Conversation();
    restore();
    field.clear();
    rows.clear();
    hours.text = '0';
    prior.text = '0';
    recognized = false;
    data = load();
  });

  Widget topics(Advisor a, BuildContext modal) {
    final colors = Theme.of(context).colorScheme;
    Widget section(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: colors.primaryContainer,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(14),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: colors.onPrimaryContainer,
            ),
          ),
          children: [
            ColoredBox(
              color: colors.surface,
              child: Column(children: children),
            ),
          ],
        ),
      ),
    );
    Widget option(String title, String prompt, {String? detail}) => Column(
      children: [
        Divider(height: 1, color: colors.outlineVariant),
        ListTile(
          contentPadding: const EdgeInsets.fromLTRB(24, 4, 10, 4),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 15,
              height: 1.4,
              color: colors.onSurface,
            ),
          ),
          subtitle: detail == null ? null : Text(detail),
          trailing: Icon(
            Icons.north_west_rounded,
            size: 18,
            color: colors.primary,
          ),
          onTap: () {
            Navigator.pop(modal);
            send(a, prompt);
          },
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading('Browse questions'),
        for (final group in (a.copy['prompts'] as Json).entries)
          section(group.key, [for (final q in group.value) option(q, q)]),
        if (a.matched)
          section('Eight-semester sample plan', [
            for (int i = 1; i <= 8; i++)
              ExpansionTile(
                title: Text(
                  'Semester $i',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                children: [
                  for (final c in a.courses.where((c) => c['semester'] == i))
                    option(
                      "${c['code']} · ${c['title']}",
                      "Prerequisites for ${c['code']}?",
                      detail: "${c['credits']} credits · ${c['category']}",
                    ),
                ],
              ),
          ]),
      ],
    );
  }

  Widget transfer(Advisor a, BuildContext modal, StateSetter update) => Column(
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
            (v) => update(() {
              internal = v;

              recognized = false;
            }),
      ),
      if (!internal)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Institution recognition verified'),
          value: recognized,
          onChanged:
              (v) => update(() {
                recognized = v!;
              }),
        ),
      TextButton(
        onPressed:
            () => update(() {
              rows.text =
                  internal ? 'INT101,B,4' : a.map['transfer']['example'];
            }),
        child: const Text('Load sample transcript'),
      ),
      TextField(
        controller: rows,
        maxLines: 5,
        maxLength: 1200,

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
          final asked =
              internal
                  ? 'Review my department transfer'
                  : 'Review my inbound transfer';
          final reply = a.screen(
            rows.text,
            internal: internal,
            recognized: recognized,
            prior: int.tryParse(prior.text) ?? -1,
            priorCredits: int.tryParse(hours.text) ?? -1,
          );

          Navigator.pop(modal);
          send(a, asked, screening: reply);
        },
        child: const Text('Check courses'),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Advisor>(
    future: data,
    builder: (context, s) {
      if (s.hasError)
        return const Center(
          child: Text(
            'Reference data unavailable. Contact your batch advisor.',
          ),
        );
      if (s.connectionState != ConnectionState.done)
        return const Center(child: CircularProgressIndicator());
      final a = s.requireData;
      final colors = Theme.of(context).colorScheme;
      final hour = DateTime.now().hour;
      final greeting =
          hour < 12
              ? 'morning'
              : hour < 18
              ? 'afternoon'
              : 'evening';
      void voice() => dictate(context, field);
      return LayoutBuilder(
        builder: (context, size) {
          final small = size.maxHeight < 305;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!small)
                RoundHeader(
                  history,
                  voice,
                  'Voice input',
                  Icons.graphic_eq_rounded,
                ),
              if (turns.isEmpty)
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 30),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 380),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              a.copy['greeting'].replaceAll(
                                '{period}',
                                greeting,
                              ),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              a.copy[a.sample ? 'demoIntro' : 'intro'],
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            Divider(
                              height: 56,
                              color: colors.onSurface.withValues(alpha: .1),
                            ),
                            for (final (icon, label, prompt)
                                in (a.copy['starters'] as List).map(
                                  (e) => (
                                    e[0] as String,
                                    e[1] as String,
                                    e[2] as String,
                                  ),
                                ))
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => send(a, prompt),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  child: Row(
                                    children: [
                                      ExcludeSemantics(
                                        child: Text(
                                          icon,
                                          style: const TextStyle(fontSize: 15),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          label,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            letterSpacing: -.15,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: SingleChildScrollView(
                    controller: thread,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextButton(
                          onPressed: () => tools(a),
                          child: Text(a.label),
                        ),
                        for (var i = 0; i < turns.length; i++)
                          Column(
                            key: i == turns.length - 1 ? latest : null,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerRight,
                                child: Container(
                                  constraints: BoxConstraints(
                                    maxWidth: size.maxWidth * .82,
                                  ),
                                  margin: const EdgeInsets.only(
                                    top: 12,
                                    bottom: 20,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer,
                                    borderRadius: const BorderRadius.only(
                                      topLeft: Radius.circular(20),
                                      topRight: Radius.circular(20),
                                      bottomLeft: Radius.circular(20),
                                      bottomRight: Radius.circular(5),
                                    ),
                                  ),
                                  child: Text(
                                    turns[i].question,
                                    style: TextStyle(
                                      color: colors.onPrimaryContainer,
                                      fontSize: 16,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ),
                              if (turns[i].attachment != null)
                                attachment(turns[i].attachment!),
                              response(
                                a,
                                turns[i].reply,
                                turns[i].question,
                                turns[i].expanded,
                                i == turns.length - 1,
                              ),
                              const SizedBox(height: 12),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              if (current.pending != null && !small)
                attachment(current.pending!, removable: true),
              ListenableBuilder(
                listenable: Listenable.merge([field, input]),
                builder: (c, _) {
                  final ready = field.text.trim().isNotEmpty;
                  final expanded =
                      !small && (input.hasFocus || field.text.isNotEmpty);
                  return Container(
                    margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                    decoration: frame(context),
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Padding(
                          padding:
                              expanded
                                  ? const EdgeInsets.fromLTRB(18, 0, 18, 48)
                                  : const EdgeInsets.symmetric(horizontal: 48),
                          child: TextField(
                            controller: field,
                            focusNode: input,
                            maxLength: 350,
                            minLines: 1,
                            maxLines: expanded ? 3 : 1,
                            textAlign:
                                expanded ? TextAlign.start : TextAlign.center,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (q) => send(a, q),
                            decoration: bare.copyWith(
                              hintText: 'Ask anything',
                              counterText: '',
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 14,
                              ),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Add',
                              onPressed: () => actions(a),
                              icon: const Icon(Icons.add),
                            ),
                            if (expanded)
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    onPressed:
                                        () => sheet(
                                          (modal) => Column(
                                            children: [
                                              for (final detailed in [
                                                false,
                                                true,
                                              ])
                                                ListTile(
                                                  title: Text(
                                                    detailed
                                                        ? 'Genie Sources'
                                                        : 'Genie Instant',
                                                  ),
                                                  subtitle: Text(
                                                    detailed
                                                        ? 'Expand policy links with each answer'
                                                        : 'Keep policy links folded',
                                                  ),
                                                  selected: sources == detailed,
                                                  onTap: () {
                                                    Navigator.pop(modal);
                                                    setState(
                                                      () => sources = detailed,
                                                    );
                                                    input.requestFocus();
                                                  },
                                                ),
                                            ],
                                          ),
                                        ),
                                    child: Text.rich(
                                      TextSpan(
                                        text: 'Genie ',
                                        style: TextStyle(
                                          fontSize: 16,
                                          color: colors.onSurface,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        children: [
                                          TextSpan(
                                            text:
                                                sources ? 'Sources' : 'Instant',
                                            style: TextStyle(
                                              color: colors.onSurfaceVariant,
                                              fontWeight: FontWeight.normal,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (!expanded) const Spacer(),

                            if (busy)
                              const SizedBox.square(
                                dimension: 48,
                                child: Padding(
                                  padding: EdgeInsets.all(13),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            else if (ready)
                              IconButton.filled(
                                tooltip: 'Send question',
                                onPressed: () => send(a, field.text),
                                icon: const Icon(Icons.arrow_upward_rounded),
                              )
                            else
                              IconButton(
                                tooltip: 'Dictate question',
                                onPressed: voice,
                                icon: const Icon(
                                  Icons.mic_none_rounded,
                                  size: 22,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          );
        },
      );
    },
  );
}
