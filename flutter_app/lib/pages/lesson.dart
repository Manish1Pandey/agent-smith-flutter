import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../look.dart';
import '../parts/basics.dart';
import '../parts/editor.dart';
import '../parts/sticky.dart';
import '../platform.dart';
import '../stores/code.dart';
import '../stores/lesson.dart';
import '../stores/move.dart';
import 'result.dart';
import 'review.dart';

/// One lesson, one step at a time.
class LessonView extends StatelessWidget {
  const LessonView(this.store, {super.key});
  final LessonStore store;

  @override
  Widget build(BuildContext context) {
    final l = store.lesson, app = store.app;
    final notes = [
      if (l.needs == 'scripted') 'The model in this lesson replies from a script, so your results are the same every time.${l.real != null ? ' In the step Real, the live model answers.' : ''}',
      if (l.needs == 'training')
        'The example trains or opens a small model on this computer, without Ollama. It can take up to two minutes, and up to five on a slower computer. Close other large programs first.',
      if (l.needs == 'model')
        '${l.models != null ? 'This lesson uses ${l.models!.join(' and ')} on this computer.' : 'This lesson talks to the real model on this computer.'} Ollama must be running, and the first answer can take a while.',
    ];
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1520),
        child: Padding(
          padding: EdgeInsets.fromLTRB(fluid(context, 16, .035, 52), tall(context, 24, .04, 44), fluid(context, 16, .035, 52), windowHeight(context) <= 480 ? 30 : 130),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Heading(l.title, size: (19.2 + windowWidth(context) * .022).clamp(26, 44), level: 1, weight: 750, spacing: -.035, focusNode: app.heading),
            for (final n in notes) Padding(padding: const EdgeInsets.only(top: 10), child: Soft(n)),
            if (l.models != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [const Soft('To get a model that you do not have, see the page '), TextLink('Models', () => app.to('models'), color: soft), const Soft('.')]),
              ),
            SizedBox(key: app.stepsKey, height: 26),
            _Steps(store),
            SizedBox(height: tall(context, 28, .05, 46)),
            Watch((_) {
              final step = store.state;
              return Rise(key: ValueKey(step), child: _panel(step));
            }),
          ]),
        ),
      ),
    );
  }

  Widget _panel(String step) => switch (step) {
        'guess' => _Guess(store),
        'run' => _Bench(store.run, label: 'Example code', guide: [
            _StepTitle(store, 'Run it, then change it'),
            const Words('First run it as it is. Then try this:'),
            Prose(store.lesson.change),
            Soft('In the code, Tab adds spaces. To leave it with the keyboard, press Esc and then Tab.', size: 14, color: dim),
          ]),
        'break' => _Bench(store.broken, label: 'Broken code', guide: [_StepTitle(store, 'Break it on purpose'), const Words('Something here is wrong. Read it, say what you expect, and run it. Then repair it.')]),
        'build' => _Bench(store.build, label: 'Your answer', guide: [_StepTitle(store, store.lesson.gate ? 'Build the project' : 'Your turn'), Prose(store.lesson.task), _BuildHelp(store)]),
        'real' => _Real(store),
        'remember' => _Remember(store),
        _ => _Read(store),
      };
}

/// The title of a step. The keyboard begins here after a change of step.
class _StepTitle extends StatelessWidget {
  const _StepTitle(this.store, this.text, {this.size = 23});
  final LessonStore store;
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Heading(text, size: size, focusNode: store.app.stepHeading);
}

class _Steps extends StatelessWidget {
  const _Steps(this.store);
  final LessonStore store;

  @override
  Widget build(BuildContext context) => Watch((context) {
        final now = store.state, width = windowWidth(context), small = width <= 760, steps = store.steps, tiny = width <= 380;
        Widget step(String s) {
          final done = store.ready.contains(s), current = s == now;
          return Tap(
            onTap: () => store.app.to('${store.lesson.id}/$s'),
            label: '${stepName(s)}${done ? ', done' : ''}',
            selected: current,
            radius: 11,
            builder: (context, hover) => Container(
              height: small ? 40 : 44,
              width: small && !current ? (tiny ? 28 : 32) : null,
              alignment: small && !current ? Alignment.center : null,
              padding: small ? (current ? EdgeInsets.fromLTRB(tiny ? 7 : 9, 0, tiny ? 7 : 11, 0) : null) : const EdgeInsets.fromLTRB(10, 6, 14, 6),
              decoration: BoxDecoration(
                color: current ? goDeep : deck,
                borderRadius: BorderRadius.circular(small ? 10 : 11),
                border: Border.all(width: 1.5, color: current || hover ? go : done ? goEdge : edge),
              ),
              child: small && !current
                  ? Mark(done: done, size: 16)
                  : Row(mainAxisSize: MainAxisSize.min, spacing: small ? 7 : 9, children: [
                      if (!tiny) Mark(done: done, now: current, size: 16),
                      Text(stepName(s), style: bodyStyle(size: 15, weight: 600, height: 1.4, color: current || done || hover ? textColor : soft)),
                    ]),
            ),
          );
        }

        final joint = width <= 860 && steps.length == 7 ? 8.0 : fluid(context, 10, .024, 38);
        final row = [
          for (final (i, s) in steps.indexed) ...[
            if (i > 0)
              small ? Expanded(child: Container(height: 2, color: store.ready.contains(steps[i - 1]) ? go : edge)) : Container(width: joint, height: 2, color: store.ready.contains(steps[i - 1]) ? go : edge),
            step(s),
          ],
        ];
        return Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Steps of this lesson',
          child: small ? Row(children: row) : SingleChildScrollView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, primary: false, child: Row(children: row)),
        );
      });
}

class _Read extends StatelessWidget {
  const _Read(this.store);
  final LessonStore store;

  @override
  Widget build(BuildContext context) {
    final l = store.lesson;
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Prose(l.problem, style: titleStyle(21, weight: 500, height: 1.5, spacing: -.01)),
      const SizedBox(height: 34),
      _StepTitle(store, 'How it works', size: 21),
      const SizedBox(height: 12),
      Prose(l.explain),
      if (l.videos != null) _Watch(store),
    ]);
    final picture = _Picture(l.picture, plain: l.plainPicture);
    return LayoutBuilder(builder: (context, box) {
      final gap = fluid(context, 36, .07, 140);
      if (windowWidth(context) <= 1000 || box.maxWidth < 640) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 40, children: [
          ConstrainedBox(constraints: BoxConstraints(maxWidth: ch(68)), child: text),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: picture),
        ]);
      }
      final right = (box.maxWidth - gap - ch(68)).clamp(250.0, 420.0), left = (box.maxWidth - gap - right).clamp(0.0, ch(68));
      return StickyColumns(
          widths: [left, right], gap: box.maxWidth - left - right, children: [StickyPart(column: 0, child: text), StickyPart(column: 1, pin: 24, child: picture)]);
    });
  }
}

/// The idea of the lesson as boxes that follow each other.
class _Picture extends StatelessWidget {
  const _Picture(this.entries, {required this.plain});
  final List<String> entries;
  final bool plain;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: 'In short',
        child: Dots(
          radius: 16,
          border: true,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, text) in entries.indexed) Rise(delay: i * 110, time: 500, child: _entry(i, text)),
          ]),
        ),
      );

  Widget _entry(int i, String text) {
    final ways = text.split(' | '), last = i == entries.length - 1;
    Widget box(String words, {Color? rim, Color fill = raise}) => Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: fill, border: Border.all(color: rim ?? edge, width: 1.5), borderRadius: BorderRadius.circular(11)),
          child: Text(words, textAlign: TextAlign.center, style: bodyStyle(size: 15.5, weight: 550, height: 1.4)),
        );
    if (ways.length > 1) {
      return Column(children: [
        SizedBox(height: 44, width: double.infinity, child: CustomPaint(painter: _ForkLines(from: i > 0))),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [for (final w in ways) Expanded(child: box(w, rim: branch, fill: branchDeep))]),
        ),
      ]);
    }
    return Column(children: [
      if (i > 0) plain ? const SizedBox(height: 10) : const SizedBox(height: 30, width: 12, child: CustomPaint(painter: _Arrow())),
      box(text, rim: last && !plain ? go : null),
    ]);
  }
}

class _Arrow extends CustomPainter {
  const _Arrow();
  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    canvas
      ..drawLine(
          Offset(x, 1),
          Offset(x, 21),
          Paint()
            ..color = go
            ..strokeWidth = 2)
      ..drawPath(Path()..addPolygon([Offset(x - 5, 19), Offset(x + 5, 19), Offset(x, 26)], true), Paint()..color = go);
  }

  @override
  bool shouldRepaint(_Arrow old) => false;
}

class _ForkLines extends CustomPainter {
  const _ForkLines({required this.from});
  final bool from;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..color = go
      ..strokeWidth = 2;
    final mid = size.width / 2, half = (size.width - 12) / 4, y = size.height - 15, end = size.height;
    canvas
      ..drawLine(Offset(mid, from ? 1 : y - 14), Offset(mid, y), pen)
      ..drawPath(
          Path()
            ..moveTo(half, end)
            ..lineTo(half, y + 7)
            ..quadraticBezierTo(half, y, half + 7, y)
            ..lineTo(size.width - half - 7, y)
            ..quadraticBezierTo(size.width - half, y, size.width - half, y + 7)
            ..lineTo(size.width - half, end),
          pen);
  }

  @override
  bool shouldRepaint(_ForkLines old) => false;
}

/// Videos by other people. They play here in the page. Nothing is loaded from YouTube before a click, and only one plays at a time.
class _Watch extends StatelessWidget {
  const _Watch(this.store);
  final LessonStore store;

  @override
  Widget build(BuildContext context) {
    final videos = store.lesson.videos!;
    return Container(
      margin: const EdgeInsets.only(top: 48),
      padding: const EdgeInsets.only(top: 26),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Heading('Watch someone explain it', size: 21),
        const SizedBox(height: 16),
        if (videos.isEmpty) const Soft('We looked and found no video that really teaches this. The lesson has everything you need.', size: 15),
        for (final v in videos) Padding(padding: const EdgeInsets.only(bottom: 30), child: _card(v)),
        if (videos.isNotEmpty)
          Soft(
              'Made by other people, and not needed for the lesson. When you press play, the video comes from YouTube. We chose them by title, description and chapters in ${store.lesson.videosChecked}, and did not watch them to the end. If a video and this lesson disagree, trust what your own code does.',
              size: 15),
      ]),
    );
  }

  Widget _card(Video v) => Watch((_) => Column(key: store.videoCard(v.id).place, crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
        if (store.playing.value == v.id) ...[
          AspectRatio(aspectRatio: 16 / 9, child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Browser.video(id: v.id, title: v.title, start: v.start))),
          Btn('Close the video', store.stopVideo, kind: BtnKind.quiet),
        ] else
          Tap(
            onTap: () => store.play(v),
            focusNode: store.videoCard(v.id).button,
            label: 'Play the video ${v.title}, ${v.about}',
            radius: 12,
            builder: (context, hover) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(color: deck, border: Border.all(color: hover ? go : line), borderRadius: BorderRadius.circular(12)),
              child: Row(spacing: 16, children: [
                Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: hover ? go : goDeep, shape: BoxShape.circle),
                    child: Drawing(Drawing.ahead, size: 22, fill: true, color: hover ? ink : go)),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(v.title, style: bodyStyle(weight: 600, height: 1.4)), Soft(v.about, size: 15)])),
              ]),
            ),
          ),
        if (store.offline.value == v.id) Semantics(liveRegion: true, child: const Soft('A video needs the internet, and this computer is offline. The lesson works without it.', size: 15)),
        Prose(v.why),
        if (v.warning.isNotEmpty)
          Note(color: wait, gap: 12, child: Prose(v.warning, style: bodyStyle(size: 15, color: soft), lead: TextSpan(text: 'Differs from this lesson: ', style: bodyStyle(size: 15, weight: 700, color: wait)))),
      ]));
}

class _Guess extends StatelessWidget {
  const _Guess(this.store);
  final LessonStore store;

  @override
  Widget build(BuildContext context) {
    final l = store.lesson;
    final guide = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _StepTitle(store, 'What will happen?', size: 26),
      const SizedBox(height: 18),
      Prose(l.question),
      const SizedBox(height: 17),
      Watch((_) {
        final chosen = store.chosen.value, right = chosen == l.answer;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
          for (final (i, text) in l.options.indexed)
            Tap(
              onTap: chosen == null ? () => store.guess(i) : null,
              label: '$text${chosen == null ? '' : i == l.answer ? ', right' : i == chosen ? ', your choice' : ''}',
              radius: 12,
              builder: (context, hover) {
                final good = chosen != null && i == l.answer, missed = chosen == i && !good;
                return Container(
                  constraints: const BoxConstraints(minHeight: 56),
                  padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
                  decoration: BoxDecoration(
                      color: good ? goDeep : missed ? wrongDeep : deck, border: Border.all(width: 1.5, color: good || hover ? go : missed ? wrongEdge : edge), borderRadius: BorderRadius.circular(12)),
                  child: Row(spacing: 12, children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: good ? go : null, shape: BoxShape.circle, border: Border.all(width: 1.5, color: good ? go : edge)),
                      child: Text('ABCDEF'[i], style: codeStyle(size: 14, weight: 600, height: 1.2, color: good ? onGo : soft)),
                    ),
                    Expanded(child: Text(text, style: bodyStyle(height: 1.4))),
                  ]),
                );
              },
            ),
          if (chosen != null) Padding(padding: const EdgeInsets.only(top: 8), child: Msg(kind: right ? MsgKind.good : MsgKind.plain, live: true, children: [Say(right ? 'Yes.' : 'Not this time.'), Prose(l.why)])),
        ]);
      }),
    ]);
    return CodeBeside(guide: guide, work: CodeEditor(store.example, label: 'Example code, for reading', readOnly: true));
  }
}

/// Code on the left and the text beside it. On a narrow page the text comes first.
class CodeBeside extends StatelessWidget {
  const CodeBeside({super.key, required this.guide, required this.work});
  final Widget guide, work;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (windowWidth(context) < 1000) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 22, children: [guide, work]);
        final gap = fluid(context, 24, .026, 44), half = (box.maxWidth - gap) / 2;
        return StickyColumns(widths: [half, half], gap: gap, children: [
          StickyPart(column: 0, child: work),
          StickyPart(column: 1, pin: 8, child: ConstrainedBox(constraints: BoxConstraints(maxHeight: windowHeight(context) - barHeight - 90), child: ScrollArea(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: guide))),
        ]);
      });
}

/// Code on the left. Beside it, what to do and the result take turns, so code and result are seen together.
class _Bench extends StatelessWidget {
  const _Bench(this.bench, {super.key, required this.label, required this.guide});
  final BenchStore bench;
  final String label;
  final List<Widget> guide;

  @override
  Widget build(BuildContext context) {
    final tools = Watch((_) {
      final busy = bench.busy.value, main = bench.check || bench.real;
      VoidCallback? press(String action) => busy != null && busy != action ? null : () => bench.go(action);
      return Container(
        color: ink,
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 14),
        child: Wrap(spacing: 10, runSpacing: 10, children: [
          if (bench.check) Btn('Check my answer', press('check'), kind: BtnKind.main, busy: busy == 'check', keys: runKeys),
          if (bench.real) Btn('Try the real model', press('real'), kind: BtnKind.main, busy: busy == 'real', keys: runKeys),
          if (!bench.real) Btn('Run', press('run'), kind: main ? BtnKind.usual : BtnKind.main, busy: busy == 'run', keys: main ? null : runKeys),
          if (bench.changed) Btn('Start over', bench.startOver, kind: BtnKind.quiet),
        ]),
      );
    });
    final editor = CodeEditor(bench.code, label: label, onRun: bench.press);
    final task = Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 17, children: guide);
    final result = Column(key: bench.box, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Watch((_) => Semantics(liveRegion: true, label: bench.spoken.value, child: const SizedBox(height: 1))),
      Watch((_) => OutcomeView(bench.state, lesson: bench.home)),
    ]);
    return LayoutBuilder(
        key: bench.bench,
        builder: (context, box) {
          final low = windowHeight(context) <= 480;
          if (windowWidth(context) < 1000) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              task,
              const SizedBox(height: 14),
              StickyColumns(widths: [box.maxWidth], gap: 0, children: [StickyPart(column: 0, pin: low ? null : 0, child: tools), StickyPart(column: 0, child: editor)]),
              const SizedBox(height: 22),
              result,
            ]);
          }
          final gap = fluid(context, 24, .026, 44), half = (box.maxWidth - gap) / 2;
          final limit = BoxConstraints(maxHeight: (windowHeight(context) - barHeight - 124).clamp(160, double.infinity));
          Widget side(Side which, Widget child) => Watch((_) => Offstage(
                offstage: bench.show.value != which,
                child: ConstrainedBox(constraints: limit, child: ScrollArea(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8), child: child)),
              ));
          return Stops(child: StickyColumns(widths: [half, half], gap: gap, children: [
            StickyPart(column: 0, pin: low ? null : 0, lift: 8, child: Stop(1, child: tools)),
            StickyPart(column: 0, child: Stop(2, child: editor)),
            StickyPart(column: 1, pin: 8, child: Stop(3, child: _Tabs(bench))),
            StickyPart(column: 1, pin: 52, child: Stop(4, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [side(Side.task, task), side(Side.result, result)]))),
          ]));
        });
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs(this.bench);
  final BenchStore bench;
  @override
  Widget build(BuildContext context) => Watch((_) => Container(
        height: 44,
        decoration: const BoxDecoration(color: ink, border: Border(bottom: BorderSide(color: line))),
        child: Row(children: [
          for (final (side, text) in const [(Side.task, 'What to do'), (Side.result, 'Result')])
            Tap(
              onTap: () => bench.show.value = side,
              selected: bench.show.value == side,
              radius: 6,
              builder: (context, hover) => Container(
                height: 44,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: bench.show.value == side ? go : Colors.transparent))),
                child: Text(text, style: bodyStyle(size: 16, weight: 600, height: 1.4, color: hover || bench.show.value == side ? textColor : soft)),
              ),
            ),
        ]),
      ));
}

/// Hints, the answer, and the way back to code that passed.
class _BuildHelp extends StatelessWidget {
  const _BuildHelp(this.store);
  final LessonStore store;
  @override
  Widget build(BuildContext context) => Watch((_) {
        final help = store.help, passed = store.passedCode.value, code = store.build.code;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: [
          Wrap(spacing: 10, runSpacing: 10, children: [
            if (help.hints < 3) Btn('Give me a hint', help.asking.value ? null : help.hint),
            if (!help.answered) Btn('Show the answer', help.answer, kind: BtnKind.quiet),
            if (passed != null && code.state.trim() != passed.trim()) Btn('Bring back my passed code', () => code.replace('${passed.trim()}\n'), kind: BtnKind.quiet),
          ]),
          if (help.state.isNotEmpty) _HelpList(help),
        ]);
      });
}

class _HelpList extends StatelessWidget {
  const _HelpList(this.help);
  final HelpStore help;
  @override
  Widget build(BuildContext context) => Watch((_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        for (final h in help.state)
          Semantics(
            liveRegion: true,
            container: true,
            child: switch (h) {
              Hint(:final number, :final text) => Note(title: 'Hint $number of 3', child: Prose(text)),
              Answer(:final text, :final why) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SmallLabel('One good answer'),
                  FixedCode(text, label: 'One good answer'),
                  if (why != null) Padding(padding: const EdgeInsets.only(top: 12), child: Note(title: 'What this shows', child: Prose(why))),
                ]),
              HelpTrouble(:final text, :final bad) => Fault(text, bad: bad),
            },
          ),
      ]));
}

/// Code that is only for reading.
class FixedCode extends StatelessWidget {
  const FixedCode(this.text, {super.key, required this.label});
  final String text, label;
  @override
  Widget build(BuildContext context) => Scope.watch(() => CodeStore(text), (code) => CodeEditor(code, label: label, readOnly: true));
}

class _Real extends StatelessWidget {
  const _Real(this.store);
  final LessonStore store;
  @override
  Widget build(BuildContext context) => Watch((_) {
        final practice = store.practice.value, trouble = store.practiceTrouble.value, title = _StepTitle(store, 'Now with the real model');
        if (store.practiceLocked.value) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 17, children: [
            title,
            const Words('Here your code works with the live model on this computer, which nobody can script. Pass Build first.'),
            Btn('Go to Build', () => store.app.to('${store.lesson.id}/build'), kind: BtnKind.main),
          ]);
        }
        if (trouble != null) return Fault(trouble);
        if (practice == null) return const SizedBox(height: 200);
        final bench = store.real, help = store.realHelp;
        return _Bench(bench, key: ObjectKey(bench), label: 'Code for the real model', guide: [
          title,
          Prose(practice.task),
          Watch((_) {
            final r = store.score.value!;
            return Soft('Goal: ${r.goal} of ${r.cases} good${r.best == null ? '' : ', and your best is ${r.best}'}. '
                'Then ${r.hiddenCases} hidden questions follow, with a goal of ${r.hiddenGoal}${r.hidden == null ? '' : ', and your best is ${r.hidden}'}.');
          }),
          const Soft('A run takes about a minute. The model always takes its likeliest words, so the same code gives nearly the same result each time. This practice is not needed to open the next stage.'),
          Watch((_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: [
                Wrap(spacing: 10, runSpacing: 10, children: [
                  if (practice.hasOwn) Btn('Use my Build code', () {
                      bench.code.replace('${practice.own!.trim()}\n');
                      bringNear(bench.code.place);
                    }, kind: BtnKind.quiet),
                  if (!help.answered) Btn('Show the answer', () => help.answer(real: true), kind: BtnKind.quiet),
                ]),
                if (help.state.isNotEmpty) _HelpList(help),
              ])),
        ]);
      });
}

class _Remember extends StatelessWidget {
  const _Remember(this.store);
  final LessonStore store;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _StepTitle(store, 'Say it in your own words', size: 26),
        const SizedBox(height: 12),
        const Soft('Answer aloud before you look. What you miss comes back after 1, 3, 7 and 21 days.'),
        const SizedBox(height: 16),
        for (final c in store.cards) Padding(padding: const EdgeInsets.only(bottom: 16), child: RecallCard(c)),
      ]);
}

/// Back, the tutor, and the way on.
class LessonFoot extends StatelessWidget {
  const LessonFoot(this.store, {super.key});
  final LessonStore store;

  @override
  Widget build(BuildContext context) => Watch((context) {
        final app = store.app, all = app.course.state.lessons, id = store.lesson.id, steps = store.steps, now = store.state, i = steps.indexOf(now);
        final at = all.indexWhere((l) => l.id == id), after = at + 1 < all.length ? all[at + 1] : null, small = windowWidth(context) <= 560;
        final Widget on;
        if (i < steps.length - 1) {
          on = Btn('Next: ${stepName(steps[i + 1])}', () => app.to('$id/${steps[i + 1]}'), kind: now == 'read' || store.ready.contains(now) ? BtnKind.main : BtnKind.usual, small: small);
        } else if (!all[at].passed) {
          on = Btn('Finish the exercise', () => app.to('$id/build'), kind: BtnKind.main, small: small);
        } else if (after != null && after.open) {
          on = Btn('${after.gate ? 'Next project: ' : 'Next lesson: '}${after.title}', () => app.to(after.id), kind: BtnKind.main, link: true, small: small);
        } else {
          on = Btn('Back to the course map', () => app.to(''), kind: BtnKind.main, link: true, small: small);
        }
        final open = app.tutor.open.value;
        return Container(
          padding: EdgeInsets.symmetric(horizontal: small ? 10 : fluid(context, 16, .035, 52), vertical: 12),
          decoration: const BoxDecoration(color: ink, border: Border(top: BorderSide(color: line))),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, spacing: small ? 6 : 12, children: [
            Transform.translate(
              offset: Offset(small ? 0 : -18, 0), // its words stand in line with the text above
              child: i > 0 ? Btn('Back', () => app.to('$id/${steps[i - 1]}'), kind: BtnKind.quiet, small: small) : Btn('Course map', () => app.to(''), kind: BtnKind.quiet, link: true, small: small),
            ),
            Btn('Ask the tutor', app.tutor.toggle, kind: BtnKind.tutor, focusNode: app.tutor.opener, expanded: open, light: open, small: small),
            Flexible(child: on),
          ]),
        );
      });
}
