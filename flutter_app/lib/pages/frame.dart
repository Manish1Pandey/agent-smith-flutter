import 'package:flutter/services.dart';
import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart' hide Page;

import '../data.dart';
import '../look.dart';
import '../parts/basics.dart';
import '../platform.dart';
import '../stores/app.dart';
import '../stores/lesson.dart';
import 'check.dart';
import 'lesson.dart';
import 'map.dart';
import 'models.dart';
import 'party.dart';
import 'review.dart';
import 'tutor.dart';

/// The bar at the top, the open page, and what stands around it.
class CourseFrame extends StatelessWidget {
  const CourseFrame({super.key});

  @override
  Widget build(BuildContext context) => Watch((context) {
        final app = context.of<AppStore>(), page = app.state, lesson = page is LessonPage ? page.store : null;
        final width = windowWidth(context), withSide = lesson != null && width >= 1640, low = windowHeight(context) <= 480;
        final tutoring = lesson != null && app.tutor.open.value;
        // A phone's keyboard takes half of the window. The question needs the rest, so the bar steps aside until it closes.
        final cramped = tutoring && width <= 760 && MediaQuery.viewInsetsOf(context).bottom > 0;
        final foot = lesson == null ? null : Stop(4, child: LessonFoot(lesson));
        return Scaffold(
          body: Actions(
            actions: {ScrollIntent: ScrollOn(app.scroll, free: () => !app.drawer.peek && app.party.peek == null)},
            child: Stops(child: Stack(children: [
            Column(children: [
              Stop(1, child: cramped ? const SizedBox() : _Bar(lesson)),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (withSide)
                    Container(
                      width: 268,
                      decoration: const BoxDecoration(color: deck, border: Border(right: BorderSide(color: line))),
                      child: Stop(2, child: ScrollArea(padding: const EdgeInsets.fromLTRB(14, 26, 14, 40), child: LessonsOfStage(lesson, centre: false))),
                    ),
                  Expanded(
                    child: Stack(children: [
                      Positioned.fill(
                        right: tutoring && width >= 1240 ? 400 : 0,
                        child: SelectionArea(
                          child: Scrollbar(
                            controller: app.scroll,
                            child: SingleChildScrollView(
                              controller: app.scroll,
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Stop(3, child: _page(page)), if (low) ?foot]),
                            ),
                          ),
                        ),
                      ),
                      if (tutoring) Positioned(top: 0, right: 0, bottom: low ? 0 : 69, width: width < 400 ? width : 400, child: Stop(5, child: TutorPanel(app.tutor, lesson, cramped: cramped))),
                      if (!low && foot != null) Positioned(left: 0, right: 0, bottom: 0, child: foot),
                    ]),
                  ),
                ]),
              ),
            ]),
            if (lesson != null && app.drawer.value) _Drawer(lesson),
            if (app.party.value case final stage?) Party(stage),
            if (!app.drawer.value && app.party.value == null) Positioned(left: 12, top: 10, child: Stop(0, child: _Skip(app))),
            ])),
          ),
        );
      });

  Widget _page(Page page) => switch (page) {
        Opening(:final quiet) => quiet ? const SizedBox() : const WaitLine(),
        MapPage() => const CourseMap(),
        LessonPage(:final store) => LessonView(store, key: ObjectKey(store)),
        ReviewPage(:final store) => ReviewView(store, key: ObjectKey(store)),
        CheckPage(:final store) => CheckView(store, key: ObjectKey(store)),
        ModelsPage(:final data) => ModelsView(data),
        TroublePage(:final text) => _TroubleView(text),
      };
}

/// The first stop of the keyboard, and only seen there: past the bar, to the lesson.
class _Skip extends StatelessWidget {
  const _Skip(this.app);
  final AppStore app;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.skip,
        // Above the window until the keyboard is on it, so it never lies over the bar.
        builder: (context, child) => Transform.translate(offset: Offset(0, app.skip.hasFocus ? 0 : -80), child: child),
        child: Tap(
          onTap: app.heading.requestFocus,
          focusNode: app.skip,
          link: true,
          radius: 8,
          builder: (context, _) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(color: go, borderRadius: BorderRadius.circular(8)),
            child: Text('Skip to the lesson', style: bodyStyle(weight: 600, color: onGo, height: 1.4)),
          ),
        ),
      );
}

class _Bar extends StatelessWidget {
  const _Bar(this.lesson);
  final LessonStore? lesson;

  @override
  Widget build(BuildContext context) => Watch((context) {
        final app = context.of<AppStore>(), course = app.course.state, due = app.course.due.value.length, width = windowWidth(context), place = app.place.value;
        final names = width > 760, l = lesson?.lesson, tight = l != null && width <= 480;
        final mates = l == null ? const <Entry>[] : course.of(l.stage), at = mates.indexWhere((m) => m.id == l?.id) + 1;
        Widget link(String text, String to, {Color? color}) => Semantics(
              selected: place == to,
              child: Tap(
                onTap: () => app.visit(to),
                link: true,
                radius: 8,
                builder: (context, hover) => Container(
                  padding: EdgeInsets.symmetric(horizontal: width > 620 || (to == 'review' && !tight && width >= 360) ? 12 : tight ? (due > 0 && width < 390 ? 3 : 5) : 7, vertical: 8),
                  decoration: BoxDecoration(color: hover && to == 'review' ? raise : null, borderRadius: BorderRadius.circular(8)),
                  child: Text(tight && to == 'review' && due > 0 ? 'Review $due' : text, semanticsLabel: text, style: bodyStyle(size: 15, color: (place == to ? null : color) ?? (hover ? textColor : place == to ? go : soft))),
                ),
              ),
            );
        return Container(
          height: barHeight,
          padding: EdgeInsets.symmetric(horizontal: fluid(context, 16, .03, 32)),
          decoration: const BoxDecoration(color: ink, border: Border(bottom: BorderSide(color: line))),
          child: Row(spacing: width > 760 ? 18 : tight ? 7 : 10, children: [
            Tap(
              onTap: () => app.visit(''),
              link: true,
              label: 'AgentMaster, course map',
              builder: (context, _) => SizedBox(
                height: 40,
                child: Row(mainAxisSize: MainAxisSize.min, spacing: 10, children: [
                  const CustomPaint(size: Size(30, 21), painter: Logo()),
                  if (names) Text('AgentMaster', style: titleStyle(17, spacing: -.01)),
                ]),
              ),
            ),
            if (l != null)
              Expanded(
                child: Align(alignment: Alignment.centerLeft, child: Tap(
                  onTap: width >= 1640 ? null : () => app.drawer.value = true,
                  label: '${course.stages[l.stage]}, lesson $at of ${mates.length}',
                  hint: width >= 1640 ? null : 'Lessons in this stage',
                  builder: (context, hover) {
                    return Container(
                      constraints: const BoxConstraints(minHeight: 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(color: deck, border: Border.all(color: hover ? go : line), borderRadius: BorderRadius.circular(9)),
                      child: Row(mainAxisSize: MainAxisSize.min, spacing: 9, children: [
                        Flexible(child: Text('${width > 760 ? '${course.stages[l.stage]}, ' : ''}${width > 480 ? 'lesson ' : ''}$at of ${mates.length}', maxLines: 1, overflow: TextOverflow.ellipsis, style: bodyStyle(size: 15))),
                        if (width < 1640) const Drawing(Drawing.down, size: 13, color: soft),
                      ]),
                    );
                  },
                )),
              )
            else
              const Spacer(),
            Row(mainAxisSize: MainAxisSize.min, spacing: width > 620 ? 6 : 0, children: [
              link('Models', 'models'),
              link('Skill check', 'check'),
              link(due > 0 ? 'Review $due due' : 'Review', 'review', color: due > 0 ? wait : null),
            ]),
          ]),
        );
      });
}

class Logo extends CustomPainter {
  const Logo();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 28);
    final pen = Paint()
      ..color = go
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas
      ..drawLine(const Offset(5, 10), const Offset(13, 10), pen)
      ..drawLine(const Offset(15, 9), const Offset(22, 4), pen)
      ..drawLine(const Offset(15, 11), const Offset(22, 16), pen);
    for (final (at, color) in const [(Offset(4, 10), go), (Offset(14, 10), go), (Offset(24, 4), branch), (Offset(24, 16), go)]) {
      canvas.drawCircle(at, 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(Logo old) => false;
}

/// The lessons of the open stage, as a line with stops.
class LessonsOfStage extends StatelessWidget {
  const LessonsOfStage(this.lesson, {super.key, required this.centre});
  final LessonStore lesson;

  /// Where the open lesson comes to stand: in the middle, or just in view.
  final bool centre;

  @override
  Widget build(BuildContext context) => Watch((context) {
        final app = context.of<AppStore>(), course = app.course.state, stage = lesson.lesson.stage, list = course.of(stage);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.fromLTRB(10, 4, 10, 14), child: TextLink('Course map', () => app.to(''), color: soft, size: centre ? 17 : 15, line: centre))),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Heading(course.stages[stage], size: 18)),
          const SizedBox(height: 16),
          for (final (i, l) in list.indexed)
            Stack(children: [
              if (i > 0) Positioned(left: 20, top: 0, height: 14, width: 2, child: ColoredBox(color: list[i - 1].passed ? go : edge)),
              if (i < list.length - 1) Positioned(left: 20, bottom: 0, height: 14, width: 2, child: ColoredBox(color: l.passed ? go : edge)),
              if (l.id == lesson.lesson.id) Reveal(key: ValueKey(l.id), centre: centre, child: LessonRow(l, now: true, open: true)) else LessonRow(l),
            ]),
        ]);
      });
}

class _Drawer extends StatelessWidget {
  const _Drawer(this.lesson);
  final LessonStore lesson;

  @override
  Widget build(BuildContext context) {
    final app = context.of<AppStore>();
    void close() => app.drawer.value = false;
    return Dialogue(
      label: 'Lessons in this stage',
      onClose: close,
      child: Stack(children: [
        Positioned.fill(child: GestureDetector(onTap: close, child: const ColoredBox(color: Color(0xCC03050A)))),
        Align(
          alignment: Alignment.centerLeft,
          child: Rise(
            from: const Offset(-340, 0),
            time: 280,
            child: Container(
              width: (windowWidth(context) * .88).clamp(0, 340),
              height: double.infinity,
              decoration: const BoxDecoration(color: deck, border: Border(right: BorderSide(color: line))),
              child: ScrollArea(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 40),
                child: Stack(children: [
                  LessonsOfStage(lesson, centre: true),
                  Positioned(right: 0, top: 0, child: Btn('Close', close, kind: BtnKind.quiet)),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Takes the keyboard when a dialogue opens, and gives it back when it closes.
class KeyboardStore extends Store<FocusNode?> {
  KeyboardStore() : super(FocusManager.instance.primaryFocus) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (inside.context != null) inside.nextFocus();
    });
  }
  final inside = FocusScopeNode(debugLabel: 'dialogue', traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);

  @override
  void dispose() {
    final before = peek;
    if (inside.hasFocus && before?.context != null) before!.requestFocus();
    inside.dispose();
    super.dispose();
  }
}

/// Holds the keyboard inside until it is closed. Esc closes it.
class Dialogue extends StatelessWidget {
  const Dialogue({super.key, required this.label, required this.onClose, required this.child});
  final String label;
  final VoidCallback onClose;
  final Widget child;
  @override
  Widget build(BuildContext context) => Positioned.fill(
        child: BlockSemantics(
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: label,
            child: CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
              child: Scope.watch(KeyboardStore.new, (keyboard) => FocusScope(node: keyboard.inside, child: child)),
            ),
          ),
        ),
      );
}

class WaitLine extends StatelessWidget {
  const WaitLine({super.key, this.space});
  final double? space;
  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        label: 'Opening the lesson',
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: space ?? windowHeight(context) * .18),
          child: Center(
            child: SizedBox(
              width: 280,
              height: 3,
              child: RepeatingAnimationBuilder<double>(
                animatable: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 1100),
                builder: (context, t, _) => CustomPaint(painter: _Slide(calm(context) ? .5 : t)),
              ),
            ),
          ),
        ),
      );
}

class _Slide extends CustomPainter {
  const _Slide(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final long = size.width * .4, r = Rect.fromLTWH(-long + t * (size.width + long), 0, long, size.height);
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(r, Paint()..shader = LinearGradient(colors: [go.withAlpha(0), go, go.withAlpha(0)]).createShader(r));
  }

  @override
  bool shouldRepaint(_Slide old) => old.t != t;
}

class _TroubleView extends StatelessWidget {
  const _TroubleView(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: windowHeight(context) * .14),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Heading('The course could not open', size: 32, level: 1),
              const SizedBox(height: 14),
              Words(text),
              const SizedBox(height: 17),
              const Btn('Reload', Browser.reload, kind: BtnKind.main),
            ]),
          ),
        ),
      );
}
