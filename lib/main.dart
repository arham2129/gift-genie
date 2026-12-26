import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'tools.dart';

void main() => runApp(const Genie());
const ink = Color(0xff102c32),
    accent = Color(0xff006557),
    paper = Color(0xfff6f7f2),
    muted = Color(0xff445d61),
    mint = Color(0xffd0f2df);
const labels = [
  'Dashboard',
  'AI assistant',
  'Timetable',
  'Announcements',
  'Documents',
  'GPA planner',
];
const icons = [
  Icons.space_dashboard_outlined,
  Icons.auto_awesome_outlined,
  Icons.calendar_month_outlined,
  Icons.campaign_outlined,
  Icons.folder_open_outlined,
  Icons.calculate_outlined,
];
const notices = [
  (
    'Registration window',
    'Course registration opens Monday at 9 AM. Check your credit load with your advisor before selecting courses.',
    'Academic office',
  ),
  (
    'Library hours',
    'The library opens at 8 AM on weekdays. Bring your student card to borrow books.',
    'Library',
  ),
  (
    'Room change',
    'Software Engineering moves to Lab 04 this week.',
    'Computer Science',
  ),
];
const classes = [
  ('09:00', 'Data Structures', 'Room 204'),
  ('11:30', 'Software Engineering', 'Lab 04'),
  ('14:00', 'Database Systems', 'Room 112'),
];

class Genie extends StatelessWidget {
  const Genie({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'GIFT Genie',
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: paper,
      colorScheme: ColorScheme.fromSeed(seedColor: accent).copyWith(
        primary: accent,
        onPrimary: Colors.white,
        onSurface: ink,
        surface: paper,
      ),
      focusColor: const Color(0xffb5dadd),
      dividerColor: const Color(0xffc6d1ca),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      ),
    ),
    home: const Desk(),
  );
}

class Desk extends StatefulWidget {
  const Desk({super.key});
  @override
  State<Desk> createState() => _DeskState();
}

class _DeskState extends State<Desk> {
  int page = 0;
  final rootFocus = FocusNode();
  final scroll = ScrollController();
  final visited = <int>{0};
  void go(int i) {
    rootFocus.requestFocus();
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      page = i;
      visited.add(i);
    });
  }

  @override
  void dispose() {
    rootFocus.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final nav = ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
      children: [
        const ListTile(
          leading: Icon(Icons.school_outlined, color: accent),
          title: Text(
            'GIFT Genie',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 35),
        for (int i = 0; i < labels.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              selected: i == page,
              selectedTileColor: ink,
              selectedColor: Colors.white,
              leading: Icon(icons[i]),
              title: Text(labels[i]),
              onTap: () {
                if (!wide) Navigator.pop(context);
                go(i);
              },
            ),
          ),
      ],
    );
    final panes = [
      Dashboard(go),
      const Assistant(),
      const Schedule(),
      const News(),
      const Documents(),
      const Planner(),
    ];
    return CallbackShortcuts(
      bindings: {
        for (int i = 0; i < 6; i++)
          SingleActivator(
                [
                  LogicalKeyboardKey.digit1,
                  LogicalKeyboardKey.digit2,
                  LogicalKeyboardKey.digit3,
                  LogicalKeyboardKey.digit4,
                  LogicalKeyboardKey.digit5,
                  LogicalKeyboardKey.digit6,
                ][i],
                alt: true,
              ):
              () => go(i),
      },
      child: Focus(
        focusNode: rootFocus,
        autofocus: true,
        child: Scaffold(
          appBar:
              wide
                  ? null
                  : AppBar(
                    title: const Text('GIFT Genie'),
                    actions: [
                      if (page != 0)
                        IconButton(
                          tooltip: 'Dashboard',
                          onPressed: () => go(0),
                          icon: const Icon(Icons.home_outlined),
                        ),
                    ],
                  ),
          drawer: wide ? null : Drawer(child: nav),
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  SizedBox(
                    width: 242,
                    child: Material(color: Colors.white, child: nav),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    controller: scroll,
                    child: Center(
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 1160),
                        padding: EdgeInsets.all(wide ? 40 : 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  labels[page],
                                  semanticsLabel: labels[page],
                                  style: const TextStyle(
                                    fontSize: 32,
                                    height: 1.25,
                                    fontWeight: FontWeight.w800,
                                    color: ink,
                                  ),
                                ),
                                const Text(
                                  'GIFT University   /   Demo semester',
                                  style: TextStyle(color: muted),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            for (int i = 0; i < panes.length; i++)
                              if (visited.contains(i))
                                Offstage(
                                  key: ValueKey(i),
                                  offstage: page != i,
                                  child: TickerMode(
                                    enabled: page == i,
                                    child: TweenAnimationBuilder<double>(
                                      key: ValueKey(page == i),
                                      duration: Duration(
                                        milliseconds: reduced ? 0 : 180,
                                      ),
                                      tween: Tween(
                                        begin: reduced ? 1 : .84,
                                        end: 1,
                                      ),
                                      builder:
                                          (context, v, child) =>
                                              Opacity(opacity: v, child: child),
                                      child: panes[i],
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Dashboard extends StatelessWidget {
  final ValueChanged<int> go;
  const Dashboard(this.go, {super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                'campus.jpg',
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xff0c3135),
                      Color(0xed0c3135),
                      Color(0x900c3135),
                    ],
                    stops: [0, .47, 1],
                  ),
                ),
              ),
            ),
            Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.all(26),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'NEXT CLASS    /    MONDAY',
                    style: TextStyle(
                      color: mint,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    classes.first.$2,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Text(
                    '09:00   ·   Room 204',
                    style: TextStyle(color: Colors.white, fontSize: 17),
                  ),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: mint,
                      foregroundColor: ink,
                    ),
                    onPressed: () => go(2),
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('View timetable'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      LayoutBuilder(
        builder: (context, c) {
          final n = (c.maxWidth / 165).floor().clamp(1, 5);
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (int i = 1; i < 6; i++)
                SizedBox(
                  width: (c.maxWidth - 10 * (n - 1)) / n,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        vertical: 18,
                        horizontal: 6,
                      ),
                    ),
                    onPressed: () => go(i),
                    child: Column(
                      children: [
                        Icon(icons[i], size: 26, color: accent),
                        const SizedBox(height: 8),
                        Text(labels[i]),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 28),
      const Heading('Campus notices'),
      const News(compact: true),
    ],
  );
}

class Heading extends StatelessWidget {
  final String text;
  const Heading(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Text(
        text,
        style: const TextStyle(
          color: ink,
          fontWeight: FontWeight.bold,
          fontSize: 22,
        ),
      ),
    ),
  );
}

class News extends StatelessWidget {
  final bool compact;
  const News({this.compact = false, super.key});
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final item in notices)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(
            item.$1,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(item.$3),
          initiallyExpanded: !compact,
          children: [
            Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.only(bottom: 20),
              child: Text(
                item.$2,
                style: const TextStyle(fontSize: 16, height: 1.55),
              ),
            ),
          ],
        ),
    ],
  );
}

class Schedule extends StatefulWidget {
  const Schedule({super.key});
  @override
  State<Schedule> createState() => _ScheduleState();
}

class _ScheduleState extends State<Schedule> {
  int day = 0;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Heading('Weekly classes'),
      Wrap(
        spacing: 8,
        children: [
          for (int i = 0; i < 5; i++)
            ChoiceChip(
              label: Text(['Mon', 'Tue', 'Wed', 'Thu', 'Fri'][i]),
              selected: i == day,
              onSelected: (_) => setState(() => day = i),
            ),
        ],
      ),
      const SizedBox(height: 18),
      if (day == 4) const Text('No Friday classes this semester.'),
      if (day != 4)
        for (final item in day.isEven ? classes : classes.skip(1))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Text(
              item.$1,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: accent,
                fontSize: 18,
              ),
            ),
            title: Text(item.$2),
            subtitle: Text(item.$3),
          ),
    ],
  );
}

const api = CampusApi(
  String.fromEnvironment('GIFT_API_URL', defaultValue: '/api'),
);
