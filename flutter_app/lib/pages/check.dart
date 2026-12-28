import 'package:flutter/services.dart';
import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../parts/basics.dart';
import '../parts/editor.dart';
import '../platform.dart';
import '../stores/check.dart';
import 'lesson.dart';
import 'models.dart';
import 'result.dart';

const _names = {
  'before': ('Before the course', 'Shows where you start. If you have never programmed, skip what you do not know. That is quick, and it is a true answer.'),
  'after': ('After Stage 4', 'Other tasks, the same skills. They come from Stages 0 to 4, so take it when you have passed the project “Break and repair”.'),
  'later': ('Two weeks later', 'Your first tasks again. What you can still do now is really yours.'),
};

/// The skill check: its overview, or the check that is open.
class CheckView extends StatelessWidget {
  const CheckView(this.store, {super.key});
  final CheckStore store;
  @override
  Widget build(BuildContext context) => Watch((_) => store.state.tasks.isEmpty ? _Overview(store) : _Sitting(store));
}

class _Overview extends StatelessWidget {
  const _Overview(this.store);
  final CheckStore store;

  @override
  Widget build(BuildContext context) => Watch((context) {
        final checks = store.state.checks, finished = [for (final c in checks) if (c.finished != null) c], narrow = windowWidth(context) <= 760, trouble = store.trouble.value;
        final report = store.report.value, reportTrouble = store.reportTrouble.value;
        return WidePage(children: [
          Heading('What can you do without help?', size: fluid(context, 36, .05, 60), level: 1, spacing: -.04, focusNode: store.app.heading),
          const WideLead(
              'Ten small programs to write, in three checks. During a check the course gives no hints, answers or tutor. Please use no notes and no other AI either: only you would be misled.'),
          if (narrow) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final c in checks) _card(c, narrow: true)]) else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final c in checks) Expanded(child: _card(c, narrow: false))]),
          if (trouble != null) Padding(padding: const EdgeInsets.only(top: 20), child: Fault(trouble)),
          if (finished.isNotEmpty) ...[
            const WideTitle('Skill by skill'),
            _table(context, finished),
            const WideTitle('Share your results, if you want'),
            const WideText(
                'The course never sends anything. This saves a small file with what you see here, the minutes, and how sure you were. It has no name and none of your code. Open it and read it before you give it to someone.'),
            const SizedBox(height: 17),
            Align(alignment: Alignment.centerLeft, child: Btn('Save my results as a file', report == null ? store.saveReport : null)),
            if (reportTrouble != null) Padding(padding: const EdgeInsets.only(top: 16), child: Fault(reportTrouble)),
            if (report != null) Padding(padding: const EdgeInsets.only(top: 16), child: Printed(report)),
          ],
        ]);
      });

  static Widget _note(String text) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Soft(text));

  Widget _card(CheckInfo c, {required bool narrow}) {
    final (title, about) = _names[c.kind]!;
    final done = c.finished, ready = done == null && c.closed == null;
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Heading(title, size: 20),
      const SizedBox(height: 8),
      if (done != null)
        MergeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${c.solved} of ${c.skills.length}', style: titleStyle(40, weight: 750, height: 1.1, spacing: -.03)), const Words('tasks solved alone')]))
      else
        Words(about),
      const SizedBox(height: 12),
      if (done != null) _note(Browser.day(done)) else if (c.closed != null) _note(c.closed!) else Btn('Start', () => store.start(c.kind), kind: BtnKind.main),
      if (c.late > 0) _note('${c.late} ${c.late == 1 ? 'lesson was' : 'lessons were'} passed before it, so it does not show the very start.'),
    ]);
    final dot = Container(width: 20, height: 20, decoration: BoxDecoration(shape: BoxShape.circle, color: done != null ? go : ink, border: Border.all(width: 2, color: done != null || ready ? go : edge)));
    return Stack(clipBehavior: Clip.none, children: [
      if (narrow) const Positioned(left: 8, top: 0, bottom: 0, width: 2, child: ColoredBox(color: line)) else const Positioned(left: 0, right: 0, top: 7, height: 2, child: ColoredBox(color: line)),
      Positioned(left: narrow ? 1 : 0, top: narrow ? 6 : 0, child: dot),
      Padding(padding: narrow ? const EdgeInsets.fromLTRB(36, 0, 0, 32) : const EdgeInsets.fromLTRB(0, 38, 28, 0), child: text),
    ]);
  }

  Widget _table(BuildContext context, List<CheckInfo> finished) {
    final small = windowWidth(context) <= 560, course = store.app.course.state;
    Widget cell(Widget child) => Padding(padding: EdgeInsets.fromLTRB(0, 12, small ? 8 : 18, 12), child: child);
    return Table(
      columnWidths: {0: const FlexColumnWidth(), for (var i = 1; i <= finished.length; i++) i: small ? const FixedColumnWidth(76) : const IntrinsicColumnWidth(flex: .3)},
      border: const TableBorder(horizontalInside: BorderSide(color: line), bottom: BorderSide(color: line)),
      children: [
        TableRow(children: [cell(const Soft('Skill', size: 15)), for (final c in finished) cell(Soft(_names[c.kind]!.$1, size: 15))]),
        for (final (i, s) in finished.first.skills.indexed)
          TableRow(children: [
            cell(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Words(s.name),
              if (!finished.last.skills[i].passed)
                Wrap(spacing: 10, children: [const Soft('Learn it in:', size: 15), for (final id in s.lessons) TextLink(course.find(id)?.title ?? id, () => store.app.to(id), color: soft, size: 15)]),
            ])),
            for (final c in finished)
              cell(c.skills[i].passed
                  ? Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [if (!small) const Drawing(Drawing.tick, color: go, width: 2.4), Words('Solved', style: bodyStyle(color: go))])
                  : Words('Not yet', style: bodyStyle(color: soft))),
          ]),
      ],
    );
  }
}

class _Sitting extends StatelessWidget {
  const _Sitting(this.store);
  final CheckStore store;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(fluid(context, 16, .035, 52), 28, fluid(context, 16, .035, 52), 110),
        child: Watch((context) {
          final tasks = store.tasks.value, at = store.at.value, sheet = store.sheet.value, left = store.left, t = tasks[at];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Heading(_names[store.kind]!.$1, size: fluid(context, 28, .034, 40), level: 1, focusNode: store.app.heading),
            const SizedBox(height: 8),
            const Soft('No hints and no tutor now. You can close the page and go on later.'),
            const SizedBox(height: 18),
            Semantics(container: true, explicitChildNodes: true, label: 'Tasks', child: Wrap(spacing: 8, runSpacing: 8, children: [for (final (i, t) in tasks.indexed) _chip(i, t, at == i)])),
            const SizedBox(height: 30),
            if (left == 0)
              _end('All ten are handed in', 'Finish the check to see what was right.', [_finish('Finish and see my results')])
            else if (sheet == null)
              _end(t.name, 'You handed this in. You will see at the end if it was right.', [Btn('Next open task', store.nextOpen, kind: BtnKind.main)])
            else ...[
              _Task(sheet, key: ObjectKey(sheet)),
              Container(
                margin: const EdgeInsets.only(top: 44),
                padding: const EdgeInsets.only(top: 14),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: Align(alignment: Alignment.centerLeft, child: _finish('Finish the check now')),
              ),
            ],
          ]);
        }),
      );

  Widget _chip(int i, CheckTask t, bool now) => Tap(
        onTap: () => store.turnTo(i),
        label: 'Task ${i + 1}, ${t.name}${t.done ? ', handed in' : ''}',
        selected: now,
        radius: 11,
        builder: (context, hover) => CustomPaint(
          foregroundPainter: t.done ? DashedFrame(now ? go : edge, 11, width: 1) : null,
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: now ? goDeep : deck, borderRadius: BorderRadius.circular(11), border: t.done ? null : Border.all(color: now ? go : edge)),
            child: Text('${i + 1}', style: bodyStyle(weight: 600, height: 1.3, color: t.done ? dim : textColor)),
          ),
        ),
      );

  Widget _end(String title, String text, List<Widget> more) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Heading(title, size: 26, focusNode: store.app.stepHeading), const SizedBox(height: 10), Words(text), const SizedBox(height: 17), ...more]);

  Widget _finish(String text) => Watch((_) {
        final left = store.left, trouble = store.trouble.value;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
          // The words of a quiet button stand in line with the text above.
          Transform.translate(
            offset: Offset(left > 0 ? -18 : 0, 0),
            child: Btn(store.sure.value ? 'Yes, finish. $left open ${left == 1 ? 'task counts' : 'tasks count'} as not solved' : text, store.finish, kind: left > 0 ? BtnKind.quiet : BtnKind.main),
          ),
          if (trouble != null) Fault(trouble),
        ]);
      });
}

class _Task extends StatelessWidget {
  const _Task(this.sheet, {super.key});
  final TaskStore sheet;

  @override
  Widget build(BuildContext context) {
    final t = sheet.task;
    final guide = Watch((_) {
      final busy = sheet.handing.value, notice = sheet.notice.value;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Heading(t.name, size: 26, focusNode: sheet.check.app.stepHeading),
        const SizedBox(height: 18),
        Prose(t.task),
        const SizedBox(height: 22),
        ExcludeSemantics(child: Text('How sure are you that it is right?', style: bodyStyle(weight: 600))),
        const SizedBox(height: 8),
        CallbackShortcuts(
          bindings: {
            for (final key in const [LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowDown]) SingleActivator(key): () => sheet.step(1),
            for (final key in const [LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowUp]) SingleActivator(key): () => sheet.step(-1),
          },
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'How sure are you that it is right?',
            child: Wrap(spacing: 8, runSpacing: 8, children: [for (final (n, text) in const [(1, 'I am guessing'), (2, 'Fairly sure'), (3, 'Sure')]) _choice(n, text)]),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(spacing: 10, runSpacing: 10, children: [
          Btn('Hand in', busy ? null : () => sheet.handIn(skipped: false), kind: BtnKind.main),
          Btn('I cannot do this yet', busy ? null : () => sheet.handIn(skipped: true), kind: BtnKind.quiet),
        ]),
        const SizedBox(height: 12),
        const Soft('You can run your code as often as you like, and hand it in once.'),
        if (notice != null) Padding(padding: const EdgeInsets.only(top: 12), child: Fault(notice.text, bad: notice.bad)),
      ]);
    });
    final work = Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
      Watch((_) => Align(alignment: Alignment.centerLeft, child: Btn('Run', sheet.running.value ? null : sheet.run))),
      CodeEditor(sheet.code, label: 'Your answer', onRun: sheet.run),
      Watch((_) => sheet.state == null ? const SizedBox() : Semantics(liveRegion: true, child: OutcomeView(sheet.state!))),
    ]);
    return CodeBeside(guide: guide, work: work);
  }

  Widget _choice(int n, String text) {
    final on = sheet.sure.value == n;
    return Tap(
      onTap: () => sheet.choose(n),
      focusNode: sheet.choices[n - 1],
      checked: on,
      builder: (context, hover) => Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: on ? goDeep : null, border: Border.all(color: on ? go : edge), borderRadius: BorderRadius.circular(9)),
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 9, children: [
          Container(
            width: 17,
            height: 17,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 2, color: on ? go : dim)),
            child: on ? Container(width: 7, height: 7, decoration: const BoxDecoration(color: go, shape: BoxShape.circle)) : null,
          ),
          Text(text, style: bodyStyle(height: 1.4)),
        ]),
      ),
    );
  }
}
