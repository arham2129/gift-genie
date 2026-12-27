import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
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
  String get cacheKey => 'genie:v1:$user';
  Future<dynamic> call(String path, [RowData? payload]) async {
    final uri = Uri.parse('${api.base}$path');
    final headers = {
      'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    final r = await (payload == null
            ? http.get(uri, headers: headers)
            : http.post(uri, headers: headers, body: jsonEncode(payload)))
        .timeout(const Duration(seconds: 12));
    if (r.statusCode == 409 && path == '/workspace') conflict = true;
    if (r.statusCode != 200) {
      final msg = jsonDecode(r.body)['detail'];
      throw FormatException(
        msg is String ? msg : 'Check your entries and try again.',
      );
    }
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    restore();
    places = List<RowData>.from(jsonDecode(prefs!.getString('places') ?? '[]'));
    unawaited(refreshPlaces());
    Timer.periodic(const Duration(minutes: 1), (_) {
      notifyListeners();
      unawaited(sync());
    });
  }

  Future<void> refreshPlaces() async {
    try {
      places = List<RowData>.from(await call('/places'));
      await prefs?.setString('places', jsonEncode(places));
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
    final list = [...alerts];
    final lead = profile['value'] ?? 30;
    if (lead > 0) {
      for (final e in tasks.where(
        (e) =>
            e['done'] != true &&
            e['due'] - DateTime.now().millisecondsSinceEpoch <= lead * 60000,
      )) {
        list.add({
          'id': e['id'],
          'title': '${e['title']} · ${stamp(e['due'])}',
        });
      }
      for (final e in upcoming.where((e) => e['minutes'] <= lead)) {
        list.add({
          'id': '${e['id']}${date(campus())}',
          'title':
              '${e['title']} · ${days[e['day']]} ${date(campus())} · ${clock(e['start'])}',
        });
      }
    }
    return {for (final e in list) e['title']: e}.values.toList();
  }

  bool unread(RowData e) =>
      !of('read').any((r) => r['id'] == 'read:${e['id']}');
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
    setState(() => working = true);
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
                onChanged: (v) => desk.save({...e, 'done': v}),
              ),
              title: Text(e['title']),
              subtitle: Text("${e['detail'] ?? ''}\n${stamp(e['due'])} PKT"),
              onTap: () => edit(context, 'task', e),
              trailing: remove(e),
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
                trailing: remove(e),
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
        if (page == 9) ...[
          const Text('Class and assignment reminders · Pakistan time'),
          if (desk.inbox.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'You’re caught up. Set your reminder time in Profile.',
              ),
            ),
          for (final e in desk.inbox)
            ListTile(
              leading: Icon(
                desk.unread(e)
                    ? Icons.notifications_active_outlined
                    : Icons.done,
              ),
              title: Text(e['title']),
              subtitle: Text(desk.unread(e) ? 'Tap to mark read' : 'Read'),
              onTap:
                  () => desk.save({
                    'kind': 'read',
                    'id': 'read:${e['id']}',
                    'title': e['title'],
                  }),
            ),
          TextButton(
            onPressed: () => edit(context, 'profile', desk.profile),
            child: const Text('Reminder preferences'),
          ),
        ],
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
          if (desk.user.isEmpty) ...[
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

Widget remove(RowData e) => IconButton(
  tooltip: 'Remove ${e['title']}',
  onPressed: () => desk.save(e, remove: true),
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
            trailing: remove(e),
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
