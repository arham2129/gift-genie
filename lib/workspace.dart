import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'offline.dart';
import 'main.dart' show api, Heading, palette;

typedef RowData = Map<String, dynamic>;
final desk = Workspace();
const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String pad(int n) => n.toString().padLeft(2, '0');
String clock(int n) => '${pad(n ~/ 60)}:${pad(n % 60)}';
DateTime campus() => DateTime.now().toUtc().add(const Duration(hours: 5));
String date(DateTime d) => d.toIso8601String().substring(0, 10);
String stamp(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(
    ms,
    isUtc: true,
  ).add(const Duration(hours: 5));
  return '${days[d.weekday - 1]} ${date(d)} · ${clock(d.hour * 60 + d.minute)}';
}

String uid() => DateTime.now().microsecondsSinceEpoch.toString();

class Workspace extends ChangeNotifier {
  SharedPreferences? prefs;
  String user = '', token = '', operation = '', status = '';
  int rev = 0;
  bool busy = false, conflict = false;
  List<RowData> rows = [], alerts = [], places = [];
  List<RowData> of(String kind) =>
      rows.where((e) => e['kind'] == kind).toList();
  RowData get profile => of('profile').firstOrNull ?? {};
  int generation = 0;
  String get cacheKey =>
      demo
          ? 'genie:demo:v1'
          : user.isEmpty
          ? 'genie:v1:'
          : 'genie:v1:${api.base}:$user';
  Future<dynamic> call(String path, [RowData? payload]) async {
    try {
      return await api.request(path, payload, token);
    } on FormatException catch (e) {
      if (path == '/workspace' && e.message.contains('another device'))
        conflict = true;
      rethrow;
    }
  }

  void seed({bool reset = false}) {
    if (!demo ||
        user.isNotEmpty ||
        (!reset && (prefs?.containsKey(cacheKey) == true || rows.isNotEmpty)))
      return;
    rows = fixtures(DateTime.now());
    alerts = [];
    operation = '';
    generation++;
    persist();
  }

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    if (!demo) api.setServer(prefs!.getString('server') ?? api.base);
    restore();
    seed();
    places = List<RowData>.from(jsonDecode(prefs!.getString('places') ?? '[]'));
    unawaited(refreshPlaces());
    Timer.periodic(const Duration(minutes: 1), (_) {
      notifyListeners();
      unawaited(sync());
    });
  }

  Future<void> refreshPlaces() async {
    try {
      final results = List<RowData>.from(await call('/places'));
      if (!api.local || places.isEmpty) places = results;
      if (!api.local) await prefs?.setString('places', jsonEncode(places));
      notifyListeners();
    } catch (_) {
      notifyListeners();
    }
  }

  void restore() {
    final data = jsonDecode(prefs?.getString(cacheKey) ?? '{}');
    rev = data['revision'] ?? 0;
    operation = data['operation'] ?? '';
    rows = List<RowData>.from(data['entries'] ?? []);
    alerts = List<RowData>.from(data['alerts'] ?? []);
    status = '';
    conflict = false;
  }

  void persist() {
    prefs?.setString(
      cacheKey,
      jsonEncode({
        'revision': rev,
        'operation': operation,
        'entries': rows,
        'alerts': alerts,
      }),
    );
    notifyListeners();
  }

  void save(RowData e, {bool remove = false}) {
    rows.removeWhere((r) => r['id'] == e['id']);
    if (!remove) rows.add(e);
    operation = uid();
    persist();
    unawaited(sync());
  }

  Future<void> login(String action, String name, String password) async {
    final result = await call('/account/$action', {
      'handle': name,
      'password': password,
    });
    token = result['token'];
    user = name;
    restore();
    notifyListeners();
    await sync();
  }

  Future<void> logout() async {
    try {
      await call('/logout', {});
    } catch (_) {}
    if (operation.isEmpty) await prefs?.remove(cacheKey);
    token = '';
    user = '';
    restore();
    notifyListeners();
  }

  Future<void> sync({bool discard = false}) async {
    if (user.isEmpty || busy || conflict && !discard) return;
    busy = true;
    final original = user;
    try {
      final op = operation;
      if (op.isNotEmpty && !discard) {
        final result = await call('/workspace', {
          'revision': rev,
          'operation': op,
          'entries': rows,
        });
        if (user != original) return;
        rev = result['revision'];
        if (operation == op) operation = '';
      }
      final snapshot = await call('/workspace');
      if (user != original) return;
      if (operation.isEmpty || discard && operation == op) {
        rev = snapshot['revision'];
        rows = List<RowData>.from(snapshot['entries']);
        operation = '';
        conflict = false;
      }
      alerts = List<RowData>.from(snapshot['alerts']);
      status = operation.isEmpty ? 'Synced' : 'Pending edits';
    } on FormatException catch (e) {
      status = e.message;
    } catch (_) {
      status = 'Offline · Retry sync';
    } finally {
      busy = false;
      persist();
    }
  }

  List<RowData> get tasks =>
      of('task')..sort((a, b) => (a['due'] as int).compareTo(b['due']));
  List<RowData> get events =>
      of('class')..sort((a, b) => (a['start'] as int).compareTo(b['start']));
  List<RowData> get upcoming {
    final now = campus();
    final list = <RowData>[];
    for (final e in events.where((e) => e['done'] != true)) {
      final minutes =
          (e['day'] - now.weekday + 1) * 1440 +
          e['start'] -
          now.hour * 60 -
          now.minute;
      list.add({...e, 'minutes': minutes % 10080});
    }
    return list..sort((a, b) => a['minutes'].compareTo(b['minutes']));
  }

  List<RowData> get inbox {
    final now = campus();
    final list = <RowData>[];
    final lead = profile['value'] ?? 30;
    if (lead > 0) {
      for (final e in tasks.where(
        (e) =>
            e['done'] != true &&
            e['due'] - DateTime.now().millisecondsSinceEpoch <= lead * 60000,
      )) {
        list.add({
          'id': e['id'],
          'title': e['title'],
          'type': 'Assignment',
          'at': DateTime.fromMillisecondsSinceEpoch(
            e['due'],
            isUtc: true,
          ).add(const Duration(hours: 5)),
        });
      }
      for (final e in upcoming.where((e) => e['minutes'] <= lead)) {
        final at = now.add(Duration(minutes: e['minutes']));
        list.add({
          'id': '${e['id']}${date(at)}',
          'title': e['title'],
          'type': 'Class',
          'at': at,
        });
      }
    }
    list.sort((a, b) => b['at'].compareTo(a['at']));
    for (final e in alerts) {
      // Older server reminders have no structured date. Keep their original timestamp.
      final parts = (e['title'] as String).split(' · ');
      final suffix = parts.last;
      final title =
          parts.length == 1 ? suffix : parts.take(parts.length - 1).join(' · ');
      if (list.any((r) {
        final DateTime d = r['at'];
        final month =
            const [
              'Jan',
              'Feb',
              'Mar',
              'Apr',
              'May',
              'Jun',
              'Jul',
              'Aug',
              'Sep',
              'Oct',
              'Nov',
              'Dec',
            ][d.month - 1];
        return r['title'] == title &&
            suffix ==
                '${days[d.weekday - 1]} ${pad(d.day)} $month, ${clock(d.hour * 60 + d.minute)}';
      }))
        continue;
      list.add({
        ...e,
        'title': title,
        'when': parts.length == 1 ? 'Synced reminder' : suffix,
      });
    }
    return list;
  }

  void markRead(Iterable<RowData> items) {
    final fresh = items.where(unread).toList();
    if (fresh.isEmpty) return;
    for (final e in fresh) {
      rows.add({'kind': 'read', 'id': 'read:${e['id']}', 'title': e['title']});
    }
    operation = uid();
    persist();
    unawaited(sync());
  }

  bool unread(RowData e) =>
      !of('read').any((r) => r['id'] == 'read:${e['id']}');
}

class NotificationCenter extends StatelessWidget {
  const NotificationCenter({super.key});
  @override
  Widget build(BuildContext context) {
    final items = desk.inbox;
    final unread = items.where(desk.unread).length;
    final colors = palette(context);
    final now = campus();
    String group(RowData e) {
      final DateTime? d = e['at'];
      if (d == null) return 'From sync';
      if (date(d) == date(now)) return 'Today';
      return d.isAfter(now) ? 'Upcoming' : 'Earlier';
    }

    Widget tile(RowData e) {
      final active = desk.unread(e);
      final DateTime? d = e['at'];
      final isClass = e['type'] == 'Class';
      final stamp =
          d == null
              ? e['when']
              : '${e['type']} · ${date(d) == date(now) ? '' : date(d) + ' · '}${clock(d.hour * 60 + d.minute)}';
      return Semantics(
        button: active,
        label: active ? 'Unread' : 'Read',
        child: InkWell(
          onTap: active ? () => desk.markRead([e]) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor:
                      active
                          ? colors.primaryContainer
                          : Theme.of(context).scaffoldBackgroundColor,
                  foregroundColor:
                      active ? colors.primary : colors.onSurfaceVariant,
                  child: Icon(
                    d == null
                        ? Icons.notifications_none_rounded
                        : isClass
                        ? Icons.school_outlined
                        : Icons.assignment_outlined,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e['title'],
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.35,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w500,
                          color:
                              active
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        stamp,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (active)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.primary,
                    ),
                    child: const SizedBox.square(dimension: 9),
                  )
                else
                  Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '$unread unread · Pakistan time',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            if (unread > 0)
              TextButton(
                onPressed: () {
                  desk.markRead(items);
                  feedback(context, 'All reminders marked read');
                },
                child: const Text('Mark all read'),
              ),
          ],
        ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36),
            child: Column(
              children: [
                Icon(
                  Icons.notifications_none_rounded,
                  color: colors.primary,
                  size: 36,
                ),
                const SizedBox(height: 14),
                const Heading('You’re caught up'),
                const Text(
                  'Class and assignment reminders will appear here.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        for (final name in ['Today', 'Upcoming', 'Earlier', 'From sync'])
          if (items.any((e) => group(e) == name)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 10),
              child: Text(
                name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Material(
              color: colors.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                side: BorderSide(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  for (final (i, e)
                      in items.where((e) => group(e) == name).indexed) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 68,
                        color: colors.outlineVariant,
                      ),
                    tile(e),
                  ],
                ],
              ),
            ),
          ],
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.tune_rounded, size: 20),
            onPressed: () => edit(context, 'profile', desk.profile),
            label: const Text('Reminder preferences'),
          ),
        ),
      ],
    );
  }
}

Future<void> edit(BuildContext context, String kind, [RowData? old]) async {
  final now = campus().add(const Duration(days: 1));
  final title = TextEditingController(text: old?['title'] ?? '');
  final detail = TextEditingController(text: old?['detail'] ?? '');
  final time = TextEditingController(
    text:
        kind == 'class'
            ? clock(old?['start'] ?? 540)
            : old == null
            ? '${date(now)} 17:00'
            : stamp(old['due'] ?? 0).substring(4).replaceAll(' · ', ' '),
  );
  final end = TextEditingController(text: clock(old?['end'] ?? 600));
  final credits = TextEditingController(text: '${old?['credits'] ?? 15}');
  final value = TextEditingController(
    text: '${old?['value'] ?? (kind == 'profile' ? 30 : 3.5)}',
  );
  int day = old?['day'] ?? 0;
  String error = '';
  const names = {
    'task': 'Assignment',
    'class': 'Weekly class',
    'grade': 'Semester result',
    'profile': 'Profile',
  };
  await showDialog<void>(
    context: context,
    builder:
        (c) => StatefulBuilder(
          builder: (c, update) {
            Widget input(String label, TextEditingController ctl) => Padding(
              padding: const EdgeInsets.only(top: 14),
              child: TextField(
                controller: ctl,
                maxLength: 100,
                decoration: InputDecoration(labelText: label, counterText: ''),
              ),
            );
            return AlertDialog(
              scrollable: true,
              title: Text(names[kind]!),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  input(
                    {
                      'task': 'Assignment or exam',
                      'class': 'Course',
                      'grade': 'Semester',
                      'profile': 'Display name',
                    }[kind]!,
                    title,
                  ),
                  if (kind != 'grade')
                    input(
                      {
                        'class': 'Room',
                        'task': 'Course',
                        'profile': 'Department · semester',
                      }[kind]!,
                      detail,
                    ),
                  if (kind == 'class') ...[
                    DropdownButton<int>(
                      value: day,
                      isExpanded: true,
                      items: [
                        for (int i = 0; i < 7; i++)
                          DropdownMenuItem(value: i, child: Text(days[i])),
                      ],
                      onChanged: (i) => update(() => day = i!),
                    ),
                    input('Start · HH:mm PKT', time),
                    input('End · HH:mm PKT', end),
                  ],
                  if (kind == 'task') input('Due · YYYY-MM-DD HH:mm PKT', time),
                  if (kind == 'grade') ...[
                    input('Credits', credits),
                    input('GPA · 0 to 4', value),
                  ],
                  if (kind == 'profile')
                    input('Reminder minutes · 0 to 100', value),
                  if (error.isNotEmpty)
                    Text(error, style: TextStyle(color: palette(c).error)),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    void fail(String s) => update(() => error = s);
                    if (title.text.trim().isEmpty)
                      return fail('A title is required.');
                    final RowData e = {
                      ...?old,
                      'id': old?['id'] ?? uid(),
                      'kind': kind,
                      'title': title.text.trim(),
                      'detail': detail.text.trim(),
                    };
                    if (kind == 'class') {
                      int parse(String s) =>
                          RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(s)
                              ? int.parse(s.substring(0, 2)) * 60 +
                                  int.parse(s.substring(3))
                              : -1;
                      final a = parse(time.text), b = parse(end.text);
                      if (a < 0 || b <= a)
                        return fail('Enter a valid start and later end.');
                      if (desk.events.any(
                        (r) =>
                            r['id'] != e['id'] &&
                            r['day'] == day &&
                            a < r['end'] &&
                            b > r['start'],
                      ))
                        return fail('This overlaps another class.');
                      e.addAll({'day': day, 'start': a, 'end': b});
                    }
                    if (kind == 'task') {
                      final d = DateTime.tryParse('${time.text}:00+05:00');
                      if (d == null ||
                          d.year < 1971 ||
                          d.year >= 2100 ||
                          stamp(
                                d.millisecondsSinceEpoch,
                              ).substring(4).replaceAll(' · ', ' ') !=
                              time.text)
                        return fail('Use YYYY-MM-DD HH:mm.');
                      e['due'] = d.millisecondsSinceEpoch;
                      e['done'] = old?['done'] ?? false;
                    }
                    if (kind == 'profile' || kind == 'grade') {
                      final v = double.tryParse(value.text),
                          cr = int.tryParse(credits.text);
                      if (v == null ||
                          !v.isFinite ||
                          v < 0 ||
                          v > (kind == 'grade' ? 4 : 100) ||
                          cr == null ||
                          cr < 1 ||
                          cr > 500)
                        return fail('Check the values.');
                      e['value'] = v;
                      if (kind == 'grade') e['credits'] = cr;
                    }
                    desk.save(e);
                    feedback(context, 'Saved');
                    Navigator.pop(c);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        ),
  );
}

class StudentPage extends StatefulWidget {
  final int page;
  const StudentPage(this.page, {super.key});
  @override
  State<StudentPage> createState() => _StudentState();
}

class _StudentState extends State<StudentPage> {
  final name = TextEditingController(), pass = TextEditingController();
  String error = '', query = '', filter = 'Pending', subject = '';
  bool working = false;
  @override
  void dispose() {
    name.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> authenticate(String action) async {
    if (action != 'logout' &&
        (!RegExp(
              r'^[a-z0-9_]{3,32}$',
            ).hasMatch(name.text.trim().toLowerCase()) ||
            pass.text.length < 10 ||
            pass.text.length > 128)) {
      setState(
        () =>
            error = 'Use a valid username and a password of 10–128 characters.',
      );
      return;
    }
    setState(() {
      working = true;
      error = '';
    });
    try {
      if (action == 'logout') {
        await desk.logout();
      } else {
        await desk.login(action, name.text.trim().toLowerCase(), pass.text);
      }
      pass.clear();
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Cannot reach the server. Try again.';
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final courses = {
      ...desk.events.map((e) => e['title'] as String),
      ...desk.of('mark').map((e) => e['title'] as String),
    };
    final selected = courses.contains(subject) ? subject : courses.firstOrNull;
    final marks = desk.of('mark').where((e) => e['title'] == selected).toList();
    final attended = marks.where((e) => e['detail'] == 'Present').length;
    final total = attended + marks.where((e) => e['detail'] == 'Absent').length;
    final threshold =
        desk.events
            .where((e) => e['title'] == selected)
            .firstOrNull?['value'] ??
        75;
    final goal = (threshold as num).round().clamp(1, 99);
    final balance = 100 * attended - total * goal;
    final allowed = balance >= 0 ? balance ~/ goal : 0;
    final tasks =
        desk.tasks
            .where(
              (e) =>
                  filter == 'Completed'
                      ? e['done'] == true
                      : e['done'] != true &&
                          (filter != 'Overdue' ||
                              e['due'] < DateTime.now().millisecondsSinceEpoch),
            )
            .toList();
    Widget add(String kind, String label) => FilledButton.icon(
      onPressed: () => edit(context, kind),
      icon: const Icon(Icons.add),
      label: Text(label),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (page == 6) ...[
          add('task', 'New assignment'),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            children: [
              for (final f in ['Pending', 'Overdue', 'Completed'])
                ChoiceChip(
                  selected: f == filter,
                  label: Text(f),
                  onSelected: (_) => setState(() => filter = f),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (tasks.isEmpty) const Text('No assignments in this view.'),
          for (final e in tasks)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Checkbox(
                value: e['done'] == true,
                onChanged: (v) {
                  desk.save({...e, 'done': v});
                  feedback(
                    context,
                    v == true ? 'Assignment completed' : 'Assignment reopened',
                  );
                },
              ),
              title: Text(e['title']),
              subtitle: Text("${e['detail'] ?? ''}\n${stamp(e['due'])} PKT"),
              onTap: () => edit(context, 'task', e),
              trailing: remove(context, e),
            ),
        ],
        if (page == 7) ...[
          if (selected == null) ...[
            const Text('Add a weekly class to start recording attendance.'),
            add('class', 'Add class'),
          ] else ...[
            DropdownButton<String>(
              isExpanded: true,
              value: selected,
              items: [
                for (final s in courses)
                  DropdownMenuItem(
                    value: s,
                    child: Text(s, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (s) => setState(() => subject = s!),
            ),
            const SizedBox(height: 16),
            Heading(
              total == 0
                  ? 'No counted sessions'
                  : '${(100 * attended / total).toStringAsFixed(1)}%  ·  $attended of $total',
            ),
            Text('Personal target · $goal%'),
            Slider(
              value: goal.toDouble().clamp(1, 99),
              min: 1,
              max: 99,
              divisions: 98,
              onChanged: (v) {
                final course =
                    desk.events
                        .where((e) => e['title'] == selected)
                        .firstOrNull;
                if (course != null) desk.save({...course, 'value': v.round()});
              },
            ),
            if (total > 0)
              Text(
                balance < 0
                    ? 'Attend ${(-balance / (100 - goal)).ceil()} consecutive sessions to recover.'
                    : "You can miss $allowed more ${allowed == 1 ? 'session' : 'sessions'} and meet your target.",
              ),
            const SizedBox(height: 18),
            const Text(
              'Self-reported · Excused and cancelled classes are excluded.',
            ),
            TextButton.icon(
              icon: const Icon(Icons.event_available),
              label: const Text('Record a session'),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: campus(),
                  firstDate: DateTime(2000),
                  lastDate: campus(),
                );
                if (!context.mounted || d == null) return;
                final mark = await showDialog<String>(
                  context: context,
                  builder:
                      (c) => SimpleDialog(
                        title: Text(date(d)),
                        children: [
                          for (final m in [
                            'Present',
                            'Absent',
                            'Excused',
                            'Cancelled',
                          ])
                            SimpleDialogOption(
                              onPressed: () => Navigator.pop(c, m),
                              child: Text(m),
                            ),
                        ],
                      ),
                );
                if (mark != null) {
                  final id =
                      marks
                          .where((e) => e['id'].endsWith(date(d)))
                          .firstOrNull?['id'] ??
                      '${uid()}:${date(d)}';
                  desk.save({
                    'id': id,
                    'kind': 'mark',
                    'title': selected,
                    'detail': mark,
                  });
                }
              },
            ),
            for (final e in marks.reversed)
              ListTile(
                title: Text(e['id'].split(':').last),
                subtitle: Text(e['detail']),
                trailing: remove(context, e),
              ),
          ],
        ],
        if (page == 8) ...[
          const Text(
            'Example locations · Confirm with the university before travelling.',
          ),
          const SizedBox(height: 18),
          TextField(
            onChanged: (s) => setState(() => query = s.toLowerCase()),
            decoration: const InputDecoration(
              labelText: 'Room, course or facility',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          if (desk.places.isEmpty)
            TextButton(
              onPressed: desk.refreshPlaces,
              child: const Text('Load campus directory'),
            ),
          for (final e in desk.places.where(
            (e) => e.values.join(' ').toLowerCase().contains(query),
          ))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place_outlined),
              title: Text(e['title']),
              subtitle: Text("${e['detail']}\n${e['info']}"),
            ),
        ],
        if (page == 9) NotificationCenter(),
        if (page == 10) ...[
          Heading(
            desk.profile['title'] ??
                (desk.user.isEmpty ? 'Guest workspace' : desk.user),
          ),
          Text(
            desk.profile['detail'] ??
                'Set your department, semester and reminder time.',
          ),
          TextButton.icon(
            onPressed: () => edit(context, 'profile', desk.profile),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit profile'),
          ),
          const Divider(height: 36),
          if (demo) ...[
            const Heading('Offline demo'),
            const Text(
              'This sample workspace stays on this device. Reset to regenerate the schedule and deadlines for today.',
            ),
            OutlinedButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder:
                      (c) => AlertDialog(
                        title: const Text('Reset demo data?'),
                        content: const Text(
                          'This replaces your changes with fresh sample data.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('Reset'),
                          ),
                        ],
                      ),
                );
                if (ok == true && context.mounted) {
                  feedback(context, 'Demo restored');
                  desk.seed(reset: true);
                }
              },
              child: const Text('Reset demo data'),
            ),
          ] else if (desk.user.isEmpty) ...[
            if (!kIsWeb)
              OutlinedButton(
                onPressed: working ? null : () => configure(context),
                child: Text(
                  api.localOnly ? 'Connect to a server' : 'Change API server',
                ),
              ),
            if (api.localOnly)
              const Text(
                'Local guides are available. Connect to enable account sync.',
              ),
            if (!api.localOnly || kIsWeb) ...[
              const Heading('Sync across devices'),
              const Text(
                'Guest work stays on this device. Sign in to open a separate workspace. Use a private device for cached data.',
              ),
              const SizedBox(height: 18),
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  helperText: '3–32 letters, numbers or underscores',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: pass,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  helperText: 'At least 10 characters',
                ),
              ),
              if (error.isNotEmpty)
                Text(error, style: TextStyle(color: palette(context).error)),
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: working ? null : () => authenticate('login'),
                    child: const Text('Sign in'),
                  ),
                  TextButton(
                    onPressed: working ? null : () => authenticate('register'),
                    child: const Text('Create account'),
                  ),
                ],
              ),
            ],
          ] else ...[
            Text('@${desk.user} · ${desk.status}'),
            if (desk.operation.isNotEmpty)
              const Text('Unsynced changes saved on this device.'),
            TextButton(
              onPressed: desk.busy ? null : () => desk.sync(),
              child: const Text('Sync now'),
            ),
            FutureBuilder(
              future: desk.call('/sessions'),
              builder:
                  (c, s) => TextButton(
                    onPressed:
                        !s.hasData
                            ? null
                            : () async {
                              try {
                                await desk.call('/sessions/revoke-others', {});
                                if (mounted) setState(() {});
                              } catch (_) {
                                if (c.mounted)
                                  ScaffoldMessenger.of(c).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not revoke sessions. Retry online.',
                                      ),
                                    ),
                                  );
                              }
                            },
                    child: Text(
                      s.hasData
                          ? "Sign out other devices · ${s.data['active']} active"
                          : "Session management",
                    ),
                  ),
            ),
            if (desk.conflict)
              TextButton(
                onPressed: () async {
                  final accept = await showDialog<bool>(
                    context: context,
                    builder:
                        (c) => AlertDialog(
                          title: const Text('Discard unsynced changes?'),
                          content: const Text(
                            'This replaces your local edits with the version on the server.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Discard'),
                            ),
                          ],
                        ),
                  );
                  if (accept == true) await desk.sync(discard: true);
                },
                child: const Text('Discard local edits and load server copy'),
              ),
            OutlinedButton(
              onPressed:
                  working || desk.busy ? null : () => authenticate('logout'),
              child: const Text('Sign out'),
            ),
          ],
        ],
      ],
    );
  }
}

Widget remove(BuildContext context, RowData e) => IconButton(
  tooltip: 'Remove ${e['title']}',
  onPressed: () {
    final key = desk.cacheKey;
    final generation = desk.generation;
    desk.save(e, remove: true);
    feedback(
      context,
      'Removed ${e['title']}',
      undo: () {
        if (key == desk.cacheKey &&
            generation == desk.generation &&
            !desk.rows.any((r) => r['id'] == e['id']))
          desk.save(e);
      },
    );
  },
  icon: const Icon(Icons.delete_outline),
);

class GradeHistory extends StatelessWidget {
  const GradeHistory({super.key});
  @override
  Widget build(BuildContext context) {
    final grades = desk.of('grade');
    final credits = grades.fold<int>(0, (s, e) => s + (e['credits'] as int));
    final points = grades.fold<double>(
      0,
      (s, e) => s + e['value'] * e['credits'],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 40),
        const Heading('Semester history'),
        if (credits > 0)
          Text(
            'Weighted CGPA  ${(points / credits).toStringAsFixed(2)}  ·  $credits credits',
          ),
        for (final e in grades)
          ListTile(
            title: Text(e['title']),
            subtitle: Text("${e['credits']} credits · GPA ${e['value']}"),
            onTap: () => edit(context, 'grade', e),
            trailing: remove(context, e),
          ),
        TextButton.icon(
          onPressed: () => edit(context, 'grade'),
          icon: const Icon(Icons.add),
          label: const Text('Add semester result'),
        ),
        Text(
          desk.user.isEmpty
              ? 'Saved on this device.'
              : 'Saved results sync to your account.',
        ),
      ],
    );
  }
}

void feedback(BuildContext c, String message, {VoidCallback? undo}) {
  HapticFeedback.selectionClick();
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
        action:
            undo == null
                ? null
                : SnackBarAction(label: 'Undo', onPressed: undo),
      ),
    );
}

Future<void> configure(BuildContext context) async {
  String url = api.base;
  String error = '';
  final server = await showDialog<String>(
    context: context,
    builder:
        (c) => StatefulBuilder(
          builder:
              (c, set) => AlertDialog(
                scrollable: true,
                title: const Text('API server'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Only use an HTTPS server you trust. Include the API path. Leave blank for local guides.',
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      initialValue: url,
                      keyboardType: TextInputType.url,
                      onChanged: (v) => url = v.trim(),
                      decoration: InputDecoration(
                        labelText: 'https://host/api',
                        errorText: error.isEmpty ? null : error,
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () {
                      final uri = Uri.tryParse(url);
                      if (url.isNotEmpty &&
                          (uri == null ||
                              uri.scheme != 'https' ||
                              uri.host.isEmpty ||
                              uri.userInfo.isNotEmpty ||
                              uri.hasQuery ||
                              uri.hasFragment)) {
                        set(() => error = 'Use an HTTPS API URL.');
                        return;
                      }
                      Navigator.pop(c, url.replaceFirst(RegExp(r'/+$'), ''));
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
        ),
  );
  if (server == null || !context.mounted) return;
  api.setServer(server);
  desk.generation++;
  desk.places = [];
  desk.persist();
  await desk.prefs?.setString('server', server);
  await desk.refreshPlaces();
}
