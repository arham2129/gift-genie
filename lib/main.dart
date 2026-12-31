import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'advisor_view.dart';
import 'offline.dart';
import 'tools.dart';
import 'navigation.dart';
import 'workspace.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await desk.init();
  runApp(const Genie());
}

const navy = Color(0xff102955),
    gold = Color(0xffffb535),
    blue = Color(0xff1b4389);
ColorScheme palette(BuildContext c) => Theme.of(c).colorScheme;
ThemeData university(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: blue, brightness: b).copyWith(
    primary: dark ? const Color(0xffafcbff) : blue,
    onPrimary: dark ? navy : Colors.white,
    surface: dark ? const Color(0xff152641) : Colors.white,
    onSurface: dark ? const Color(0xfff0f5ff) : const Color(0xff13294b),
    onSurfaceVariant: dark ? const Color(0xffc3cee2) : const Color(0xff485d79),
    primaryContainer: dark ? const Color(0xff233e68) : const Color(0xffe9f1ff),
    onPrimaryContainer: dark ? Colors.white : navy,
    outlineVariant: dark ? const Color(0xff354866) : const Color(0xffdae3ef),
  );
  return ThemeData(
    fontFamily: 'Inter',
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    colorScheme: scheme,
    scaffoldBackgroundColor:
        dark ? const Color(0xff091728) : const Color(0xfff3f6fb),
    dividerColor: scheme.outlineVariant,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}

const labels = [
  'Dashboard',
  'Batch advisor',
  'Timetable',
  'Announcements',
  'Documents',
  'GPA planner',
  'Assignments',
  'Attendance',
  'Campus finder',
  'Notifications',
  'Profile',
];
const icons = [
  Icons.space_dashboard_outlined,
  Icons.auto_awesome_outlined,
  Icons.calendar_month_outlined,
  Icons.campaign_outlined,
  Icons.folder_open_outlined,
  Icons.calculate_outlined,
  Icons.task_alt,
  Icons.fact_check_outlined,
  Icons.place_outlined,
  Icons.notifications_outlined,
  Icons.person_outline,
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

class Genie extends StatefulWidget {
  const Genie({super.key});
  @override
  State<Genie> createState() => _GenieState();
}

class _GenieState extends State<Genie> {
  ThemeMode mode = ThemeMode.values.firstWhere(
    (m) => m.name == desk.prefs?.getString('appearance'),
    orElse: () => ThemeMode.system,
  );
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'GIFT-genie',
    theme: university(Brightness.light),
    darkTheme: university(Brightness.dark),
    themeMode: mode,
    builder:
        (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: (Theme.of(context).brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Theme.of(context).colorScheme.surface,
                systemNavigationBarDividerColor: Colors.transparent,
                systemNavigationBarContrastEnforced: false,
                systemNavigationBarIconBrightness:
                    Theme.of(context).brightness == Brightness.dark
                        ? Brightness.light
                        : Brightness.dark,
              ),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: child,
          ),
        ),
    home: Desk(
      mode: mode,
      change: (v) {
        desk.prefs?.setString('appearance', v.name);
        setState(() => mode = v);
      },
    ),
  );
}

class Desk extends StatefulWidget {
  final ThemeMode mode;
  final ValueChanged<ThemeMode>? change;
  const Desk({super.key, this.mode = ThemeMode.system, this.change});
  @override
  State<Desk> createState() => _DeskState();
}

class _DeskState extends State<Desk> {
  bool collapsed = false;
  int page = 1;
  void settings() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Preferences(widget.mode, widget.change),
    ),
  );
  Future<void> menu() async {
    final target = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder:
          (c) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final i in [1, 0, 9, 11, 12])
                  ListTile(
                    leading: Icon(
                      i == 12
                          ? Icons.settings_outlined
                          : i == 11
                          ? Icons.widgets_outlined
                          : icons[i],
                    ),
                    title: Text(
                      i == 12
                          ? 'Settings'
                          : i == 11
                          ? 'Campus hub'
                          : labels[i],
                    ),
                    onTap: () => Navigator.pop(c, i),
                  ),
              ],
            ),
          ),
    );
    if (!mounted || target == null) return;
    if (target == 12) {
      settings();
    } else {
      go(target);
    }
  }

  final rootFocus = FocusNode();
  final scroll = ScrollController();
  final visited = <int>{1};
  final history = <int>[];
  GlobalKey<DocumentsState> docs = GlobalKey<DocumentsState>();
  String identity = '';
  void back() {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      FocusManager.instance.primaryFocus?.unfocus();
      return;
    }
    if (page != 1)
      go(history.isEmpty ? 1 : history.removeLast(), returning: true);
  }

  Future<void> reload() async {
    await Future.wait([
      desk.refreshPlaces(),
      desk.sync(),
      if (page == 4 && docs.currentState != null) docs.currentState!.reload(),
    ]);
    if (mounted)
      feedback(
        context,
        api.local
            ? 'Using offline guides'
            : desk.status.isEmpty
            ? 'Refreshed'
            : desk.status,
      );
  }

  void go(int i, {bool returning = false}) {
    if (page != i && !returning) {
      if (i == 1) {
        history.clear();
      } else {
        history.remove(i);
        history.add(page);
      }
      HapticFeedback.selectionClick();
    }
    rootFocus.requestFocus();
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      page = i;
      visited.add(i);
    });
  }

  @override
  void initState() {
    super.initState();
    desk.addListener(refresh);
    HardwareKeyboard.instance.addHandler(_navigate);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage('campus.jpg'), context, onError: (_, __) {});
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  // Text fields may release focus to the route after submission.
  bool _navigate(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        !keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        ModalRoute.of(context)?.isCurrent != true)
      return false;
    const keys = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
      LogicalKeyboardKey.digit0,
      LogicalKeyboardKey.keyP,
    ];
    final index = keys.indexOf(event.logicalKey);
    if (index < 0) return false;
    go(index);
    return true;
  }

  @override
  void dispose() {
    desk.removeListener(refresh);
    HardwareKeyboard.instance.removeHandler(_navigate);
    rootFocus.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide =
        MediaQuery.sizeOf(context).width >= 960 &&
        MediaQuery.textScalerOf(context).scale(14) < 20;
    final reduced = MediaQuery.disableAnimationsOf(context);

    final colors = palette(context);
    final nav = Material(
      color: navy,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 26),
        children: [
          if (!collapsed)
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 5, 0, 35),
              child: Row(
                children: [
                  Icon(Icons.school_rounded, color: gold, size: 30),
                  SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'GIFT-genie',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 21,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (int i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Tooltip(
                message: "${labels[i]}  Alt+${i == 10 ? 'P' : (i + 1) % 10}",
                child: Material(
                  color:
                      i == page ? const Color(0xff284c83) : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: () => go(i),
                    borderRadius: BorderRadius.circular(10),
                    focusColor: Colors.white24,
                    child: Semantics(
                      selected: i == page,
                      button: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 15,
                          horizontal: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              icons[i],
                              size: 22,
                              color: i == page ? gold : Colors.white,
                            ),
                            if (!collapsed) ...[
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  labels[i],
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const Divider(height: 42, color: Colors.white24),
          IconButton(
            tooltip: collapsed ? 'Expand sidebar' : 'Collapse sidebar',
            alignment: Alignment.centerLeft,
            color: Colors.white,
            onPressed: () => setState(() => collapsed = !collapsed),
            icon: Icon(collapsed ? Icons.last_page : Icons.first_page),
          ),
        ],
      ),
    );
    final dark = colors.brightness == Brightness.dark;
    final theme = IconButton(
      tooltip: dark ? 'Switch to light mode' : 'Switch to dark mode',
      onPressed:
          widget.change == null
              ? null
              : () => widget.change!(dark ? ThemeMode.light : ThemeMode.dark),
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
    );
    final current = '${desk.user}:${desk.generation}';
    if (current != identity) {
      docs = GlobalKey<DocumentsState>();
      identity = current;
    }
    final panes = [
      Dashboard(go),
      Assistant(key: ValueKey(current)),
      Schedule(key: ValueKey(current)),
      const News(),
      Documents(key: docs),
      Planner(key: ValueKey(current)),
      for (int i = 6; i < labels.length; i++)
        StudentPage(i, key: ValueKey('$current:$i')),
    ];
    return PopScope<Object?>(
      canPop: page == 1,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) back();
      },
      child: Focus(
        focusNode: rootFocus,
        autofocus: true,
        child: Scaffold(
          bottomNavigationBar:
              wide || MediaQuery.viewInsetsOf(context).bottom > 0
                  ? null
                  : StudentTabs(page, go),
          extendBody: page != 1,
          backgroundColor: page == 1 || page == 11 ? colors.surface : null,
          body: SafeArea(
            bottom: wide || MediaQuery.viewInsetsOf(context).bottom > 0,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide) SizedBox(width: collapsed ? 78 : 244, child: nav),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Offstage(
                        offstage: page == 1 || page == 11,
                        child: TickerMode(
                          enabled: page != 1 && page != 11,
                          child: RefreshIndicator(
                            onRefresh: reload,
                            notificationPredicate:
                                (n) =>
                                    n.depth == 0 && [0, 4, 8, 9].contains(page),
                            child: SingleChildScrollView(
                              padding: EdgeInsets.only(
                                bottom:
                                    wide
                                        ? 0
                                        : MediaQuery.viewPaddingOf(
                                              context,
                                            ).bottom +
                                            80,
                              ),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              physics: const AlwaysScrollableScrollPhysics(),
                              controller: scroll,
                              child: Center(
                                child: Container(
                                  constraints: const BoxConstraints(
                                    maxWidth: 1160,
                                  ),
                                  padding: EdgeInsets.all(wide ? 36 : 16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          if (page != 1)
                                            BackButton(onPressed: back),
                                          Expanded(
                                            child: ValueListenableBuilder<bool>(
                                              valueListenable: api.offline,
                                              builder:
                                                  (context, offline, _) => Text(
                                                    demo
                                                        ? 'GIFT-genie · Offline demo'
                                                        : offline
                                                        ? 'GIFT-genie · Local guides'
                                                        : desk.user.isEmpty
                                                        ? 'GIFT University · Guest'
                                                        : 'GIFT University · ${desk.user}',
                                                    style: TextStyle(
                                                      color:
                                                          colors
                                                              .onSurfaceVariant,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                  ),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Notifications',
                                            onPressed: () => go(9),
                                            icon: Badge(
                                              isLabelVisible: desk.inbox.any(
                                                desk.unread,
                                              ),
                                              child: const Icon(
                                                Icons.notifications_outlined,
                                              ),
                                            ),
                                          ),
                                          theme,
                                        ],
                                      ),
                                      Semantics(
                                        header: true,
                                        child: Text(
                                          page == 11
                                              ? 'Campus hub'
                                              : labels[page],
                                          style: const TextStyle(
                                            fontSize: 32,
                                            letterSpacing: -.9,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      if (desk.user.isNotEmpty &&
                                          (desk.operation.isNotEmpty ||
                                              desk.conflict ||
                                              desk.status.contains('expired')))
                                        TextButton.icon(
                                          onPressed: () => go(10),
                                          icon: const Icon(
                                            Icons.cloud_off_outlined,
                                          ),
                                          label: Text(
                                            desk.status.isEmpty
                                                ? 'Sync pending'
                                                : desk.status,
                                          ),
                                        ),
                                      const SizedBox(height: 24),
                                      for (int i = 0; i < panes.length; i++)
                                        if (i != 1 && visited.contains(i))
                                          Offstage(
                                            key: ValueKey(i),
                                            offstage: page != i,
                                            child: TickerMode(
                                              enabled: page == i,
                                              child: TweenAnimationBuilder<
                                                double
                                              >(
                                                duration: Duration(
                                                  milliseconds:
                                                      reduced ? 0 : 180,
                                                ),
                                                tween: Tween(
                                                  begin: reduced ? 1 : .84,
                                                  end: page == i ? 1 : .84,
                                                ),
                                                builder:
                                                    (context, v, child) =>
                                                        Transform.translate(
                                                          offset: Offset(
                                                            0,
                                                            reduced
                                                                ? 0
                                                                : (1 - v) * 40,
                                                          ),
                                                          child: Opacity(
                                                            opacity:
                                                                reduced ? 1 : v,
                                                            child: child,
                                                          ),
                                                        ),
                                                child: ExcludeFocus(
                                                  excluding: page != i,
                                                  child:
                                                      i == 0 || i == 9
                                                          ? panes[i]
                                                          : Panel(
                                                            child: panes[i],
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
                          ),
                        ),
                      ),
                      if (visited.contains(1))
                        Offstage(
                          offstage: page != 1,
                          child: TickerMode(
                            enabled: page == 1,
                            child: ExcludeFocus(
                              excluding: page != 1,
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 800,
                                  ),
                                  child: panes[1],
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (page == 11)
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: CampusHub(menu, settings, go),
                          ),
                        ),
                    ],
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

class Panel extends StatelessWidget {
  final Widget child;
  const Panel({required this.child, super.key});
  @override
  Widget build(BuildContext context) => Material(
    color: palette(context).surface,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: palette(context).outlineVariant),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 500 ? 16 : 26),
      child: child,
    ),
  );
}

class Dashboard extends StatelessWidget {
  final ValueChanged<int> go;
  const Dashboard(this.go, {super.key});
  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final next = desk.upcoming.firstOrNull;
    final schedule = Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (desk.events.isEmpty) ...[
            const Heading('Demo · Monday schedule'),
            for (final item in classes.skip(1)) classRow(context, item),
          ] else ...[
            const Heading('Coming up'),
            for (final e in desk.upcoming.skip(1).take(3))
              classRow(context, (
                '${days[e['day']]} ${clock(e['start'])}',
                e['title'] as String,
                (e['detail'] ?? '') as String,
              )),
            if (desk.upcoming.length < 2)
              const Text('No other classes scheduled.'),
          ],
          TextButton.icon(
            onPressed: () => go(2),
            label: const Text('Full week'),
            icon: const Icon(Icons.arrow_forward, size: 18),
          ),
        ],
      ),
    );
    const bulletin = Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Heading('Campus notices'), News(compact: true)],
      ),
    );
    return LayoutBuilder(
      builder: (context, c) {
        final small =
            c.maxWidth < 720 || MediaQuery.textScalerOf(context).scale(16) > 19;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                children: [
                  const Positioned.fill(
                    child: Image(
                      image: AssetImage('campus.jpg'),
                      fit: BoxFit.cover,
                      alignment: Alignment(.3, 0),
                      excludeFromSemantics: true,
                    ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            navy,
                            const Color(0xf0102955),
                            small
                                ? const Color(0xc4102955)
                                : const Color(0x10102955),
                          ],
                          stops: [0, small ? .54 : .44, small ? 1 : .76],
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(small ? 21 : 34),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          next == null
                              ? (desk.events.isEmpty
                                  ? 'DEMO CLASS   /   MONDAY'
                                  : 'WEEKLY TIMETABLE')
                              : 'NEXT CLASS   /   ${days[next['day']].toUpperCase()}  ·  PKT',
                          style: TextStyle(
                            color: gold,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.35,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          next?['title'] ??
                              (desk.events.isEmpty
                                  ? classes.first.$2
                                  : 'No upcoming classes'),
                          style: TextStyle(
                            fontSize: small ? 27 : 39,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: -.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          next == null
                              ? (desk.events.isEmpty
                                  ? '09:00    /    Room 204'
                                  : 'Update your timetable')
                              : '${clock(next['start'])} – ${clock(next['end'])}   /   ${next['detail'] ?? ""}',
                          style: TextStyle(color: Colors.white, fontSize: 17),
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: gold,
                            foregroundColor: navy,
                          ),
                          onPressed: () => go(2),
                          label: const Text('View timetable'),
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 19,
                          ),
                          iconAlignment: IconAlignment.end,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Material(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => go(1),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Icon(icons[1], color: colors.primary, size: 30),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ask your batch advisor',
                              style: TextStyle(
                                color: colors.onPrimaryContainer,
                                fontWeight: FontWeight.bold,
                                fontSize: 20,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Check credits, course rules, fees and appeals.',
                              style: TextStyle(
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.arrow_forward, color: colors.primary),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (desk.tasks.any(
              (e) =>
                  e['done'] != true &&
                  e['due'] >= DateTime.now().millisecondsSinceEpoch,
            )) ...[
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Heading('Upcoming deadlines'),
                    for (final e in desk.tasks
                        .where(
                          (e) =>
                              e['done'] != true &&
                              e['due'] >= DateTime.now().millisecondsSinceEpoch,
                        )
                        .take(2))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(e['title']),
                        subtitle: Text(stamp(e['due'])),
                        onTap: () => go(6),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],
            if (small) ...[
              schedule,
              const SizedBox(height: 20),
              bulletin,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: schedule),
                  const SizedBox(width: 20),
                  const Expanded(child: bulletin),
                ],
              ),
          ],
        );
      },
    );
  }
}

Widget classRow(BuildContext context, (String, String, String) item) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 14),
  child: Wrap(
    spacing: 18,
    runSpacing: 5,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        item.$1,
        style: TextStyle(
          color: palette(context).primary,
          fontSize: 17,
          fontWeight: FontWeight.bold,
        ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.$2,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          Text(
            item.$3,
            style: TextStyle(color: palette(context).onSurfaceVariant),
          ),
        ],
      ),
    ],
  ),
);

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
          letterSpacing: -.45,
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
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Material(
            color: palette(context).primaryContainer,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: palette(context).outlineVariant),
            ),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              collapsedShape: const Border(),
              leading:
                  compact
                      ? null
                      : Icon(
                        [
                          Icons.edit_calendar_outlined,
                          Icons.local_library_outlined,
                          Icons.meeting_room_outlined,
                        ][notices.indexOf(item)],
                        color: palette(context).primary,
                      ),
              shape: const Border(),
              title: Text(
                item.$1,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(item.$3),
              initiallyExpanded: !compact,
              children: [
                Container(
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: palette(context).surface,
                    border: Border(
                      top: BorderSide(color: palette(context).outlineVariant),
                    ),
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    item.$2,
                    style: const TextStyle(fontSize: 16, height: 1.55),
                  ),
                ),
              ],
            ),
          ),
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
  int day = desk.events.isEmpty ? 0 : desk.upcoming.firstOrNull?['day'] ?? 0;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Heading('Weekly classes'),
      Wrap(
        spacing: 8,
        children: [
          for (int i = 0; i < 7; i++)
            ChoiceChip(
              label: Text(days[i]),
              selected: i == day,
              onSelected: (_) => setState(() => day = i),
            ),
        ],
      ),
      const SizedBox(height: 18),
      Wrap(
        spacing: 8,
        children: [
          TextButton.icon(
            onPressed: () => edit(context, 'class'),
            icon: const Icon(Icons.add),
            label: const Text('Add weekly class'),
          ),
        ],
      ),
      if (desk.events.isEmpty) ...[
        const Text('Example week · Add your first class to replace it.'),
        if (day >= 4) const Text('No classes on this day.'),
        if (day < 4)
          for (final item in day.isEven ? classes : classes.skip(1))
            classRow(context, item),
      ] else ...[
        if (!desk.events.any((e) => e['day'] == day))
          const Text('No classes scheduled.'),
        for (final e in desk.events.where((e) => e['day'] == day))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(e['title']),
            subtitle: Text(
              "${clock(e['start'])} – ${clock(e['end'])} PKT\n${e['detail'] ?? ''}",
            ),
            onTap: () => edit(context, 'class', e),
            trailing: remove(context, e),
          ),
      ],
    ],
  );
}

final api = CampusApi();
