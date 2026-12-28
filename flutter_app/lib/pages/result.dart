import 'dart:convert';

import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../look.dart';
import '../parts/basics.dart';
import '../parts/graph.dart';
import '../stores/app.dart';
import '../stores/lesson.dart';
import 'map.dart';

/// What a run or a check showed.
class OutcomeView extends StatelessWidget {
  const OutcomeView(this.outcome, {super.key, this.lesson});
  final Outcome outcome;
  final LessonStore? lesson;

  @override
  Widget build(BuildContext context) => switch (outcome) {
        Waiting(:final text) => CustomPaint(
            foregroundPainter: const DashedFrame(edge, 12),
            child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26), child: Words(text, style: bodyStyle(color: soft))),
          ),
        Failed(:final text) => Fault(text),
        final Ran ran => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: _parts(ran)),
      };

  List<Widget> _parts(Ran ran) {
    final r = ran.result, error = r['error'] as Json?, output = '${r['output'] ?? ''}', notes = '${r['notes'] ?? ''}', l = lesson?.lesson;
    return [
      for (final Json p in r['pictures'] ?? const []) _picture(p),
      if (r['cases'] != null && error == null) ..._cases(r),
      if (error != null)
        Msg(kind: MsgKind.bad, children: [
          Say(error['line'] == null ? 'The program stopped.' : 'Line ${error['line']} stopped the program.'),
          Words('${error['plain']}'),
          Text('${error['type']}: ${error['message']}', style: codeStyle(size: 14, height: 1.5, color: wrongText)),
        ])
      else if (r['passed'] == true)
        Msg(kind: MsgKind.good, children: [const Say('Correct.', 'Every check passed.'), if (ran.extra == Extra.strip && l != null) StageStrip(stage: l.stage, id: l.id)])
      else if (r['passed'] == false)
        Msg(kind: MsgKind.bad, children: [const Say('Not yet.'), Words('${r['failed']}')]),
      if (output.isNotEmpty) _labelled('Printed', Printed(output)),
      if (notes.isNotEmpty)
        _labelled('Warnings and other messages', Printed(notes))
      else if (output.isEmpty && error == null && !ran.checking)
        const Msg(children: [Words('It ran without errors and printed nothing.')]),
      if (ran.player case final player?) _labelled('Your graph', GraphPlayer(player)),
      if (l != null)
        ...switch (ran.extra) {
          Extra.change => [Note(title: 'Now change it', child: Prose(l.change))],
          Extra.whyItBroke => [
              Msg(children: [const Say('Why it broke'), Prose(l.breakWhy), const Soft('Now repair the code and run it again.')]),
            ],
          Extra.whatItShows => [Note(title: 'What this shows', child: Prose('${r['why']}'))],
          _ => const [],
        },
    ];
  }

  static Widget _labelled(String label, Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SmallLabel(label), child]);

  static Widget _picture(Json p) => Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
        Container(
          foregroundDecoration: BoxDecoration(border: Border.all(color: line), borderRadius: BorderRadius.circular(10)),
          child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(base64Decode('${p['data']}'), semanticLabel: 'The picture ${p['name']} that your program saved', gaplessPlayback: true)),
        ),
        Text('${p['name']}', style: codeStyle(size: 14, color: soft)),
      ]);

  /// What the live model answered, case by case.
  static List<Widget> _cases(Json r) {
    final cases = List<Json>.from(r['cases']), some = cases.isNotEmpty, hidden = r['hidden'] as Json?, reached = r['reached'] == true;
    final (strong, next) = caseWords(r);
    final about = List<String>.from(hidden?['about'] ?? const []), small = bodyStyle(size: 15);
    Widget framed(Widget child, {EdgeInsets? padding}) => Container(
          width: double.infinity,
          padding: padding,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: deck, border: Border.all(color: line), borderRadius: BorderRadius.circular(12)),
          child: child,
        );
    return [
      Msg(kind: reached ? MsgKind.good : some ? MsgKind.plain : MsgKind.bad, children: [Say(strong, next)]),
      if (hidden != null)
        framed(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
            Text.rich(TextSpan(children: [TextSpan(text: 'Hidden questions: ${hidden['good']} of ${hidden['cases']} good. ', style: bodyStyle(size: 15, weight: 700)), TextSpan(text: 'The goal is ${hidden['goal']}.')]), style: small),
            if (about.isNotEmpty) Text('Missed:\n${about.map((a) => '•  $a').join('\n')}', style: small),
            if (!reached) const Soft('They stay hidden, because code that is written for known questions can fail on every other one. Improve the general rule, not single cases.', size: 15),
          ]),
        ),
      if (some)
        framed(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, c) in cases.indexed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: i == 0 ? null : const BoxDecoration(border: Border(top: BorderSide(color: line))),
              child: Builder(builder: (context) {
                final good = c['good'] == true, narrow = windowWidth(context) <= 560;
                final mark = Text(good ? 'Good' : 'Not good', style: bodyStyle(size: 14, weight: 700, color: good ? go : wrong));
                final more = [
                  Text('${c['name']}', style: bodyStyle(weight: 600)),
                  if ('${c['got'] ?? ''}'.isNotEmpty) Text('${c['got']}', style: bodyStyle(size: 15, color: soft)),
                  if ('${c['why'] ?? ''}'.isNotEmpty) Text('${c['why']}', style: bodyStyle(size: 15, color: wrongText)),
                ];
                return narrow
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [mark, ...more])
                    : Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
                        SizedBox(width: 74, child: Padding(padding: const EdgeInsets.only(top: 2), child: mark)),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: more)),
                      ]);
              }),
            ),
        ])),
    ];
  }
}

/// The stage's route, with the line running on from the lesson that was just passed.
class StageStrip extends StatelessWidget {
  const StageStrip({super.key, required this.stage, required this.id});
  final int stage;
  final String id;

  @override
  Widget build(BuildContext context) => Watch((context) {
        final list = context.of<AppStore>().course.state.of(stage), at = list.indexWhere((l) => l.id == id), after = at + 1 < list.length ? list[at + 1] : null;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 6),
          ExcludeSemantics(
            child: Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final (i, l) in list.indexed)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  if (i > 0)
                    i == at + 1
                        ? Once(delay: 500, time: 700, builder: (context, t) => SizedBox(width: 10, height: 2, child: Row(children: [Container(width: 10 * t, color: go), Container(width: 10 * (1 - t), color: edge)])))
                        : Container(width: 10, height: 2, color: list[i - 1].passed ? go : edge),
                  if (i == at)
                    Once(delay: 100, time: 600, curve: Curves.easeOutBack, builder: (context, t) => Transform.scale(scale: .4 + .6 * t, child: Dot(l, i, size: 22, short: true)))
                  else if (i == at + 1)
                    Once(delay: 1100, time: 500, builder: (context, t) => Transform.scale(scale: .8 + .2 * t, child: Dot(l, i, size: 22, short: true, onward: t > 0)))
                  else
                    Dot(l, i, size: 22, short: true),
                ]),
            ]),
          ),
          const SizedBox(height: 12),
          Words('${list.where((l) => l.passed).length} of ${list.length} passed in this stage.${after == null ? '' : ' After this comes “${after.title}”.'}'),
        ]);
      });
}
