import 'dart:ui' show ImageFilter, FragmentProgram, FragmentShader;
import 'package:flutter/physics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'main.dart' show labels, palette;

Future<void> dictate(BuildContext context, TextEditingController field) async {
  try {
    final result = await const MethodChannel(
      'gift_genie/speech',
    ).invokeMethod<String>('listen');
    if (context.mounted && result != null) {
      final text = result.characters.take(350).toString();
      field.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  } on PlatformException catch (_) {
    if (context.mounted) voiceUnavailable(context);
  } on MissingPluginException {
    if (context.mounted) voiceUnavailable(context);
  }
}

void voiceUnavailable(BuildContext c) => ScaffoldMessenger.of(c).showSnackBar(
  const SnackBar(
    content: Text('Voice input unavailable. Try your keyboard microphone.'),
  ),
);

BoxDecoration frame(BuildContext c, [double radius = 26]) => BoxDecoration(
  color: palette(c).surface,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: palette(c).onSurface.withValues(alpha: .11)),
  boxShadow: const [
    BoxShadow(color: Color(0x090b2040), blurRadius: 20, offset: Offset(0, 4)),
  ],
);
const bare = InputDecoration(
  isCollapsed: true,
  filled: false,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
);

class RoundHeader extends StatelessWidget {
  final VoidCallback left, right;
  final String action;
  final IconData icon;
  final bool settings;
  const RoundHeader(
    this.left,
    this.right,
    this.action,
    this.icon, {
    this.settings = false,
    super.key,
  });
  @override
  Widget build(BuildContext context) {
    Widget button(String name, IconData glyph, VoidCallback tap) =>
        IconButton.outlined(
          tooltip: name,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(46),
            side: BorderSide(
              color: palette(context).onSurface.withValues(alpha: .11),
            ),
            foregroundColor: palette(context).onSurface,
          ),
          onPressed: tap,
          icon: Icon(glyph, size: 22),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          button(
            settings ? 'Close' : 'Menu',
            settings ? Icons.close : Icons.short_text_rounded,
            left,
          ),
          if (settings)
            const Flexible(
              child: Text(
                'Settings',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
            ),
          button(action, icon, right),
        ],
      ),
    );
  }
}

class StudentTabs extends StatefulWidget {
  final int page;
  final ValueChanged<int> go;
  const StudentTabs(this.page, this.go, {super.key});
  int get active => page < 2 ? page : 2;
  @override
  State<StudentTabs> createState() => _StudentTabsState();
}

class _StudentTabsState extends State<StudentTabs>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController.unbounded(
    vsync: this,
    value: widget.active.toDouble(),
  );
  FragmentShader? shader;
  bool reduced = false;
  @override
  void initState() {
    super.initState();
    if (ImageFilter.isShaderFilterSupported) loadLens();
  }

  Future<void> loadLens() async {
    try {
      final program = await FragmentProgram.fromAsset('shaders/liquid.frag');
      if (mounted) setState(() => shader = program.fragmentShader());
    } catch (error) {
      debugPrint('Using layered glass fallback: $error');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) motion.value = widget.active.toDouble();
  }

  @override
  void didUpdateWidget(StudentTabs old) {
    super.didUpdateWidget(old);
    if (widget.active == old.active) return;
    final target = widget.active.toDouble();
    if (reduced) {
      motion.value = target;
      return;
    }
    motion.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 340, damping: 28),
        motion.value,
        target,
        motion.velocity,
      ),
    );
  }

  @override
  void dispose() {
    motion.dispose();
    shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    final dark = c.brightness == Brightness.dark;
    final active = widget.active;
    final inset = MediaQuery.paddingOf(context).bottom;
    final rim = BorderRadius.circular(36);
    final buttons = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < 3; i++)
          Expanded(
            child: Semantics(
              selected: active == i,
              child: IconButton(
                tooltip: i == 2 ? 'Campus hub' : labels[i],
                onPressed: () => widget.go(i == 2 ? 11 : i),
                color: i == active ? c.primary : c.onSurfaceVariant,
                icon: Icon(
                  (i == active
                      ? const [
                        Icons.home_rounded,
                        Icons.school_rounded,
                        Icons.grid_view_rounded,
                      ]
                      : const [
                        Icons.home_outlined,
                        Icons.school_outlined,
                        Icons.grid_view_outlined,
                      ])[i],
                  size: 22,
                ),
              ),
            ),
          ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SafeArea(
          top: false,
          bottom: false,
          child: Container(
            width: 292,
            height: 60,
            margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: rim,
              boxShadow: [
                BoxShadow(
                  color: c.shadow.withValues(alpha: .13),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: c.primary.withValues(alpha: .09),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: rim,
              child: LayoutBuilder(
                builder: (context, box) {
                  final width = box.maxWidth;
                  final step = (width - 12) / 3;
                  return AnimatedBuilder(
                    animation: motion,
                    child: buttons,
                    builder: (context, child) {
                      final velocity = (motion.velocity / 10).clamp(-1.0, 1.0);
                      final stretch = velocity.abs();
                      final w = step * (1 + stretch * .19);
                      final h = 48 - stretch * 5;
                      final x = (6 + (motion.value + .5) * step).clamp(
                        w / 2 + 2,
                        width - w / 2 - 2,
                      );
                      final fx = shader;
                      // Flutter supplies the first vec2 and the input texture for backdrop shaders.
                      fx
                        ?..setFloat(2, x / width)
                        ..setFloat(3, .5)
                        ..setFloat(4, w / (2 * width))
                        ..setFloat(5, h / 120)
                        ..setFloat(6, velocity)
                        ..setFloat(7, dark ? 1 : 0);
                      final shine = Alignment(
                        -.85 + 1.7 * x / width + velocity * .48,
                        -1,
                      );
                      final white = Colors.white.withValues(
                        alpha: dark ? .41 : .95,
                      );
                      return BackdropFilter(
                        filter:
                            fx == null
                                ? ImageFilter.blur(sigmaX: 7, sigmaY: 7)
                                : ImageFilter.shader(fx),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: rim,
                            border: Border.all(color: white, width: 1.25),
                            gradient: LinearGradient(
                              begin: shine,
                              end: -shine,
                              colors: [
                                c.surface.withValues(alpha: .82),
                                c.surface.withValues(alpha: .54),
                                c.surface.withValues(alpha: .72),
                              ],
                            ),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Positioned(
                                left: x - w / 2,
                                top: (60 - h) / 2,
                                width: w,
                                height: h,
                                child: DecoratedBox(
                                  key: const ValueKey('active-lens'),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(32),
                                    border: Border.all(
                                      color: white,
                                      width: 1.1,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: c.primary.withValues(alpha: .16),
                                        blurRadius: 5,
                                        offset: Offset(-velocity * 2, 2),
                                      ),
                                    ],
                                    gradient: LinearGradient(
                                      begin: shine,
                                      end: -shine,
                                      colors: [
                                        white,
                                        c.primary.withValues(
                                          alpha: dark ? .31 : .13,
                                        ),
                                        c.primary.withValues(alpha: .06),
                                        white.withValues(
                                          alpha: dark ? .14 : .52,
                                        ),
                                      ],
                                      stops: const [0, .23, .78, 1],
                                    ),
                                  ),
                                ),
                              ),
                              IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: rim,
                                    gradient: RadialGradient(
                                      center: Alignment(
                                        x / width * 2 - 1 - velocity * .25,
                                        -1,
                                      ),
                                      radius: 1.15,
                                      colors: [
                                        white,
                                        Colors.white.withValues(alpha: 0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(6),
                                child: child,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
        ColoredBox(
          color: c.surface,
          child: SizedBox(height: inset, width: double.infinity),
        ),
      ],
    );
  }
}

class CampusHub extends StatelessWidget {
  final VoidCallback menu, settings;
  final ValueChanged<int> go;
  const CampusHub(this.menu, this.settings, this.go, {super.key});
  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16);
    const tiles = [
      (2, Icons.calendar_month_rounded, 0xffeda713),
      (4, Icons.folder_rounded, 0xff26b9ed),
      (6, Icons.assignment_rounded, 0xff388eff),
      (5, Icons.calculate_rounded, 0xff8545da),
      (7, Icons.fact_check_rounded, 0xff1666df),
      (9, Icons.notifications_rounded, 0xff0fb29e),
      (8, Icons.location_on, 0xff86ac11),
      (10, Icons.account_circle, 0xffdf4571),
      (0, Icons.space_dashboard_rounded, 0xff2358bf),
      (3, Icons.campaign_rounded, 0xffef842c),
    ];
    return Column(
      children: [
        RoundHeader(menu, settings, 'Settings', Icons.settings_outlined),
        Expanded(
          child: GridView(
            padding: EdgeInsets.fromLTRB(
              19,
              12,
              19,
              MediaQuery.paddingOf(context).bottom + 16,
            ),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: scale > 21 ? 1 : 2,
              mainAxisExtent: scale * 4 + 50,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
            ),
            children: [
              for (final (i, glyph, tint) in tiles)
                Container(
                  decoration: frame(context, 21),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(21),
                      onTap: () => go(i),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                labels[i],
                                style: const TextStyle(
                                  fontSize: 16,
                                  height: 1.18,
                                  letterSpacing: -.2,
                                ),
                              ),
                            ),
                            Icon(glyph, color: Color(tint), size: 26),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class Preferences extends StatefulWidget {
  final ThemeMode mode;
  final ValueChanged<ThemeMode>? change;
  const Preferences(this.mode, this.change, {super.key});
  @override
  State<Preferences> createState() => _PreferencesState();
}

class _PreferencesState extends State<Preferences> {
  late ThemeMode mode = widget.mode;
  void change(ThemeMode v) {
    setState(() => mode = v);
    widget.change?.call(v);
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final dark = colors.brightness == Brightness.dark;
    Widget setting(
      String title,
      IconData icon,
      bool value,
      ValueChanged<bool> toggle,
      String detail,
    ) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: frame(context, 30),
            child: SwitchListTile(
              secondary: Icon(icon, size: 21),
              title: Text(title),
              value: value,
              onChanged: toggle,
              shape: const StadiumBorder(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              detail,
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              children: [
                RoundHeader(
                  () => Navigator.pop(context),
                  () => showAboutDialog(
                    context: context,
                    applicationName: 'GIFT Genie',
                    children: const [
                      Text(
                        'Academic planning for GIFT University. Confirm decisions with your batch advisor.',
                      ),
                    ],
                  ),
                  'About Gift Genie',
                  Icons.info_outline,
                  settings: true,
                ),
                setting(
                  'Follow system',
                  Icons.brightness_auto_outlined,
                  mode == ThemeMode.system,
                  (v) => change(
                    v
                        ? ThemeMode.system
                        : dark
                        ? ThemeMode.dark
                        : ThemeMode.light,
                  ),
                  'Match the appearance of your device.',
                ),
                setting(
                  'Dark mode',
                  Icons.dark_mode_outlined,
                  dark,
                  (v) => change(v ? ThemeMode.dark : ThemeMode.light),
                  'Choosing a theme turns off Follow system.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
