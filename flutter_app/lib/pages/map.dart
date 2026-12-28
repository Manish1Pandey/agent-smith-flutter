import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../look.dart';
import '../parts/basics.dart';
import '../stores/app.dart';

const promises = [
  'Read, write and repair small programs. No experience needed.',
  'Send messages to a model, shape its answers and check them.',
  'Give a model tools, memory and your own pages to read.',
  'Draw a process as steps, with choices, loops, pauses and people.',
  'Test, secure, serve and repair agents that others depend on.',
  'Search your own documents by meaning, pick the right model for a job, and connect outside tools.',
  'Build one app with login, memory and limits, test it from outside, and know the steps to put it online.',
  'Judge designs, read the library itself, and build three complete systems.',
  'Train a tiny language model from zero, teach a ready one a new job, and give it the right pages to answer from.',
  'Check that a model is fair, serve many people, add a voice, and give a long job to an agent with limits.',
];

/// Which stages the learner has folded open or shut by hand.
class FoldStore extends Store<Map<int, bool>> {
  FoldStore() : super(const {});
  void toggle(int stage, bool now) => set({...state, stage: !now});
}

/// The course map: every stage is a stop on one line.
class CourseMap extends StatelessWidget {
  const CourseMap({super.key});

  @override
  Widget build(BuildContext context) => Scope.watch(FoldStore.new, (folds) => Builder(builder: (context) => _build(context, folds)));

  Widget _build(BuildContext context, FoldStore folds) => Watch((context) {
        final app = context.of<AppStore>(), course = app.course.state, next = course.next, width = windowWidth(context);
        final passed = course.lessons.where((l) => l.passed).length, fresh = passed == 0, narrow = width <= 760;
        final title = fresh
            ? 'Your first line of code leads to agents people rely on.'
            : next != null
                ? '$passed of ${course.lessons.length} passed. Keep going.'
                : 'You have built every project.';
        final lead = fresh
            ? 'Learn LangChain and LangGraph by building with them, and then train small models of your own. Your code really runs, on this computer, from the first minute.'
            : next != null
                ? 'Every stage ends with a project. Pass it, and the next one opens.'
                : course.lessons.any((l) => l.real != null && !l.real!.done)
                    ? 'Some lessons marked “Real model” still wait for you. After them, build something of your own that somebody needs.'
                    : 'Now build something of your own that somebody needs.';
        final intro = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Heading(title, size: fluid(context, 36, .052, 64), level: 1, weight: 750, spacing: -.04, height: 1.03, focusNode: app.heading),
          const SizedBox(height: 20),
          ConstrainedBox(constraints: BoxConstraints(maxWidth: ch(44, 19)), child: Words(lead, style: bodyStyle(size: 19, color: soft))),
        ]);
        final start = next == null
            ? null
            : Container(
                padding: const EdgeInsets.fromLTRB(22, 4, 0, 4),
                decoration: const BoxDecoration(border: Border(left: BorderSide(color: go, width: 2))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Words(fresh ? 'Start here' : 'Next on your route', style: bodyStyle(color: soft)),
                  const SizedBox(height: 4),
                  Heading(next.title, size: 23),
                  const SizedBox(height: 18),
                  Btn(fresh ? 'Start the first lesson' : next.gate ? 'Open the project' : 'Continue', () => app.to(next.id), kind: BtnKind.main, link: true),
                  if (fresh) Padding(padding: const EdgeInsets.only(top: 14), child: TextLink('Or first see what you can do already', () => app.to('check'), color: soft, size: 15)),
                ]),
              );
        final gap = fluid(context, 32, .06, 88);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Padding(
              padding: EdgeInsets.fromLTRB(fluid(context, 16, .04, 48), tall(context, 36, .07, 84), fluid(context, 16, .04, 48), 120),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (!narrow && start == null) Row(children: [Expanded(flex: 3, child: intro), SizedBox(width: gap), const Spacer(flex: 2)]) else if (narrow || start == null) ...[intro, if (start != null) Padding(padding: const EdgeInsets.only(top: 32), child: start)] else
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(flex: 3, child: intro), SizedBox(width: gap), Expanded(flex: 2, child: start)]),
                SizedBox(height: tall(context, 44, .08, 88)),
                for (var s = 0; s < course.stages.length; s++) _Stop(s, folds),
              ]),
            ),
          ),
        );
      });
}

class _Stop extends StatelessWidget {
  const _Stop(this.stage, this.folds);
  final int stage;
  final FoldStore folds;

  @override
  Widget build(BuildContext context) => Watch((context) {
        final app = context.of<AppStore>(), course = app.course.state, next = course.next, list = course.of(stage), narrow = windowWidth(context) <= 760;
        final here = next?.stage ?? -1, count = list.where((l) => l.passed).length, closed = list.any((l) => !l.open);
        final before = stage > 0 ? course.of(stage - 1).where((l) => l.gate).firstOrNull : null;
        final full = count == list.length, through = course.proved(stage), now = stage == here && !full && !through, pale = closed && !now;
        final open = folds.state[stage] ?? stage == here, box = narrow ? 40.0 : 56.0, name = course.stages[stage];
        final tally = full
            ? 'All passed'
            : through
                ? 'Project passed, $count of ${list.length} done'
                : count > 0
                    ? '$count of ${list.length} passed'
                    : '${list.length} lessons';
        final fold = Tap(
          onTap: () => folds.toggle(stage, open),
          expanded: open,
          radius: 6,
          builder: (context, hover) => Padding(
            padding: const EdgeInsets.fromLTRB(0, 2, 8, 2),
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
              Flexible(child: Heading(name, size: now ? (narrow ? 28 : 34) : narrow ? 22 : 24, color: pale ? soft : textColor)),
              AnimatedRotation(turns: open ? .5 : 0, duration: calm(context) ? Duration.zero : const Duration(milliseconds: 200), curve: ease, child: Drawing(Drawing.down, size: 15, color: hover ? go : dim)),
            ]),
          ),
        );
        final count_ = Text(tally, style: bodyStyle(size: 15, color: dim).copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
        final chain = LessonChain(list, now: next?.id);
        return Stack(children: [
          if (stage < course.stages.length - 1)
            Positioned(left: box / 2 - 1, top: 0, bottom: 0, width: 2, child: through ? const ColoredBox(color: go) : const CustomPaint(painter: Dashes(edge))),
          Padding(
            padding: const EdgeInsets.only(bottom: 44),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ExcludeSemantics(
                child: Container(
                  width: box,
                  height: box,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: full ? go : now ? goDeep : deck,
                    border: Border.all(color: full || through || now ? go : edge, width: 2),
                    borderRadius: BorderRadius.circular(narrow ? 12 : 16),
                    boxShadow: now ? const [BoxShadow(color: Color(0x1F2FE3C8), spreadRadius: 7)] : null,
                  ),
                  child: full ? const Drawing(Drawing.tick, size: 24, color: onGo, width: 2.2) : Text('$stage', style: titleStyle(narrow ? 17 : 22, spacing: 0, color: through || now ? go : soft)),
                ),
              ),
              SizedBox(width: fluid(context, 14, .03, 32)),
              Expanded(
                child: Stack(children: [
                  if (!full && !narrow) Positioned(right: 0, top: now ? 40 : 44, child: ExcludeSemantics(child: Motif(stage, here: now, lit: now || through))),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (narrow) ...[fold, count_] else Row(crossAxisAlignment: CrossAxisAlignment.center, children: [Expanded(child: Align(alignment: Alignment.centerLeft, child: fold)), const SizedBox(width: 20), count_]),
                    if (!full) Padding(padding: EdgeInsets.fromLTRB(0, 4, narrow ? 0 : 190, 0), child: ConstrainedBox(constraints: BoxConstraints(maxWidth: ch(60)), child: Words(promises[stage], style: bodyStyle(color: soft)))),
                    Padding(padding: EdgeInsets.fromLTRB(0, full ? 12 : 18, narrow ? 0 : 190, 0), child: chain),
                    if (closed && before != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Soft(stage == here + 1 ? 'Opens when you pass “${before.title}”. Know this already? Go straight to the project.' : 'Opens after “${before.title}”.', size: 15, color: dim),
                      ),
                    if (open) Padding(padding: const EdgeInsets.only(top: 14), child: _Titles(list, now: next?.id, two: !narrow)),
                  ]),
                ]),
              ),
            ]),
          ),
        ]);
      });
}

/// The lessons of a stage as small stops with numbers.
class LessonChain extends StatelessWidget {
  const LessonChain(this.list, {super.key, this.now});
  final List<Entry> list;
  final String? now;

  @override
  Widget build(BuildContext context) => Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final (i, l) in list.indexed)
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (i > 0) Container(width: 10, height: 2, color: list[i - 1].passed ? go : edge),
            Tap(
              onTap: l.open ? () => context.of<AppStore>().to(l.id) : null,
              label: '${l.name}${l.passed ? ', passed' : l.open ? '' : ', locked'}',
              radius: 13,
              builder: (context, hover) => Tooltip(
                message: l.title,
                excludeFromSemantics: true,
                child: AnimatedScale(scale: hover ? 1.18 : 1, duration: calm(context) ? Duration.zero : const Duration(milliseconds: 200), curve: ease, child: Dot(l, i, now: l.id == now, hover: hover)),
              ),
            ),
          ]),
      ]);
}

class Dot extends StatelessWidget {
  const Dot(this.lesson, this.index, {super.key, this.now = false, this.hover = false, this.onward = false, this.size = 26, this.short = false});
  final Entry lesson;
  final int index;
  final bool now, hover, onward, short;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l = lesson, rim = hover || now || onward ? go : l.gate ? branch : l.passed ? go : edge;
    final words = l.gate
        ? Text(short ? 'Project' : l.title, style: bodyStyle(size: 13, weight: 600, height: 1.2, color: l.passed ? const Color(0xFF0D0A21) : l.open ? (now ? go : branchText) : dim))
        : Text('${index + 1}', style: codeStyle(size: 11, weight: 600, height: 1.2, color: l.passed ? onGo : now ? go : !l.open ? dim : hover ? textColor : soft));
    final radius = l.gate ? 9.0 : size;
    return CustomPaint(
      foregroundPainter: l.open ? null : DashedFrame(rim, radius, width: 2, dash: 3),
      child: Container(
        width: l.gate ? null : size,
        height: l.gate ? size + (short ? 2 : 4) : size,
        padding: l.gate ? const EdgeInsets.symmetric(horizontal: 12) : null,
        alignment: l.gate ? null : Alignment.center,
        decoration: BoxDecoration(
          color: l.gate ? (l.passed ? branch : branchDeep) : l.passed ? go : deck,
          border: l.open ? Border.all(color: rim, width: 2) : null,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: now ? const [BoxShadow(color: Color(0x262FE3C8), spreadRadius: 5)] : null,
        ),
        child: l.gate ? Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: words)]) : words,
      ),
    );
  }
}

class _Titles extends StatelessWidget {
  const _Titles(this.list, {required this.now, required this.two});
  final List<Entry> list;
  final String? now;
  final bool two;

  @override
  Widget build(BuildContext context) {
    final half = two ? (list.length / 2).ceil() : list.length;
    Widget column(Iterable<Entry> part) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final l in part) LessonRow(l, now: l.id == now)]);
    return Dots(
      radius: 14,
      border: true,
      padding: const EdgeInsets.all(12),
      child: two
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 20, children: [Expanded(child: column(list.take(half))), Expanded(child: column(list.skip(half)))])
          : column(list),
    );
  }
}

/// One lesson in a list, with its mark.
class LessonRow extends StatelessWidget {
  const LessonRow(this.lesson, {super.key, this.now = false, this.open = false});
  final Entry lesson;

  /// The next lesson on the route, and the lesson that is open.
  final bool now, open;

  @override
  Widget build(BuildContext context) {
    final l = lesson;
    return Tap(
      onTap: l.open ? () => context.of<AppStore>().to(l.id) : null,
      label: '${l.name}${l.real == null ? '' : l.real!.done ? ', real model practice done' : ', with a real model'}${l.passed ? ', passed' : l.open ? '' : ', locked'}',
      selected: open ? true : null,
      radius: 8,
      builder: (context, hover) => Container(
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(color: hover || open ? raise : null, borderRadius: BorderRadius.circular(8)),
        child: Row(spacing: 12, children: [
          SizedBox(width: 22, child: Center(child: Mark(done: l.passed, now: now, project: l.gate))),
          Expanded(
            child: Text.rich(
              TextSpan(text: l.name, children: [if (l.real != null) WidgetSpan(alignment: PlaceholderAlignment.middle, child: _RealTag(done: l.real!.done))]),
              style: bodyStyle(size: 15.5, height: 1.35, weight: open ? 600 : 400, color: l.open ? textColor : dim),
            ),
          ),
        ]),
      ),
    );
  }
}

class _RealTag extends StatelessWidget {
  const _RealTag({required this.done});
  final bool done;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(left: 8),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(border: Border.all(color: done ? go : edge), borderRadius: BorderRadius.circular(6)),
        child: Text('Real model', style: bodyStyle(size: 12, weight: 600, height: 1.35, color: done ? go : soft)),
      );
}

typedef _Shape = ({List<(double, double)> n, List<(int, int, bool)> e, List<double>? loop, int? broken});

/// One small drawing for each stage: what a program looks like once you can do this.
class Motif extends StatelessWidget {
  const Motif(this.stage, {super.key, required this.here, required this.lit});
  final int stage;
  final bool here, lit;

  static const List<_Shape> _shapes = [
    (n: [(20, 40), (80, 40), (140, 40)], e: [(0, 1, false), (1, 2, false)], loop: null, broken: null),
    (n: [(14, 40), (52, 40), (90, 40), (140, 16), (140, 40), (140, 64)], e: [(0, 1, false), (1, 2, false), (2, 3, true), (2, 4, false), (2, 5, true)], loop: null, broken: null),
    (n: [(80, 40), (24, 14), (24, 66), (136, 14), (136, 66)], e: [(0, 1, false), (0, 2, false), (0, 3, false), (0, 4, false)], loop: null, broken: null),
    (n: [(14, 40), (60, 40), (108, 14), (108, 66), (148, 40)], e: [(0, 1, false), (1, 2, true), (1, 3, true), (2, 4, false), (3, 4, false)], loop: [108, 6, 100, -8, 62, -6, 60, 30], broken: null),
    (n: [(14, 40), (60, 40), (104, 40), (148, 40), (104, 70)], e: [(0, 1, false), (2, 3, false), (1, 4, false), (4, 3, false)], loop: null, broken: 2),
    (n: [(16, 40), (58, 14), (58, 40), (58, 66), (104, 40), (146, 40)], e: [(0, 1, true), (0, 2, false), (0, 3, true), (1, 4, true), (2, 4, false), (3, 4, true), (4, 5, false)], loop: null, broken: null),
    (n: [(20, 20), (20, 60), (66, 40), (110, 40), (148, 16), (148, 64)], e: [(0, 2, false), (1, 2, false), (2, 3, false), (3, 4, false), (3, 5, false)], loop: null, broken: null),
    (
      n: [(16, 20), (16, 60), (52, 40), (84, 14), (84, 66), (116, 40), (150, 20), (150, 60)],
      e: [(0, 2, false), (1, 2, false), (2, 3, false), (2, 4, false), (3, 5, false), (4, 5, false), (5, 6, true), (5, 7, true), (3, 4, false)],
      loop: null,
      broken: null
    ),
    (
      n: [(20, 24), (20, 56), (80, 8), (80, 40), (80, 72), (144, 40)],
      e: [(0, 2, false), (0, 3, false), (0, 4, false), (1, 2, false), (1, 3, false), (1, 4, false), (2, 5, false), (3, 5, false), (4, 5, false)],
      loop: null,
      broken: null
    ),
    (n: [(16, 40), (58, 40), (96, 10), (96, 70), (146, 40)], e: [(0, 1, false), (1, 2, true), (1, 3, true), (1, 4, false)], loop: [103, 10, 130, 10, 142, 20, 145, 32], broken: null),
  ];

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(here ? 150 : 132, (here ? 150 : 132) * 88 / 164), painter: _MotifPainter(_shapes[stage.clamp(0, 9)], here, lit));
}

class _MotifPainter extends CustomPainter {
  const _MotifPainter(this.shape, this.here, this.lit);
  final _Shape shape;
  final bool here, lit;
  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 164)
      ..translate(0, 6);
    Paint pen(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = c;
    final color = lit ? go : edge, n = shape.n;
    void draw(Path p, bool sometimes) => canvas.drawPath(sometimes ? dashed(p, 4, 4) : p, pen(sometimes ? maybe : color));
    for (final (a, b, sometimes) in shape.e) {
      draw(Path()..moveTo(n[a].$1, n[a].$2)..lineTo(n[b].$1, n[b].$2), sometimes);
    }
    if (shape.loop case final l?) draw(Path()..moveTo(l[0], l[1])..cubicTo(l[2], l[3], l[4], l[5], l[6], l[7]), true);
    for (final (i, (x, y)) in n.indexed) {
      final circle = Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: 7)), bad = i == shape.broken;
      canvas
        ..drawPath(circle, Paint()..color = here ? goDeep : ink)
        ..drawPath(bad ? dashed(circle, 4, 3) : circle, pen(bad ? wrong : color));
    }
  }

  @override
  bool shouldRepaint(_MotifPainter old) => old.lit != lit || old.here != here;
}
