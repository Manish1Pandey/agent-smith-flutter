import 'package:flutter/services.dart';
import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../parts/basics.dart';
import '../platform.dart';
import '../stores/lesson.dart';
import '../stores/tutor.dart';

/// The tutor beside a lesson. It never blocks the lesson: the code stays usable while it is open.
class TutorPanel extends StatelessWidget {
  const TutorPanel(this.tutor, this.lesson, {super.key, this.cramped = false});

  /// The keyboard of a phone is open: only the talk and the question are shown.
  final bool cramped;
  final TutorStore tutor;
  final LessonStore lesson;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => tutor.show(false)},
        child: FocusTraversalGroup(
          child: Rise(
            from: const Offset(24, 0),
            time: 220,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: 'Tutor',
              child: Container(
                decoration: const BoxDecoration(color: deck, border: Border(left: BorderSide(color: line))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (cramped) const SizedBox() else Container(
                    padding: const EdgeInsets.fromLTRB(20, 12, 10, 12),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: line))),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Heading('Tutor', size: 20),
                      Tap(
                        onTap: () => tutor.show(false),
                        label: 'Close the tutor',
                        builder: (context, hover) => Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: hover ? raise : null, borderRadius: BorderRadius.circular(9)),
                            child: Drawing(Drawing.cross, size: 18, width: 1.8, color: hover ? textColor : soft)),
                      ),
                    ]),
                  ),
                  Expanded(child: SelectionArea(child: _Talk(tutor, lesson.lesson.id))),
                  _Ask(tutor, lesson, cramped: cramped),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _Talk extends StatelessWidget {
  const _Talk(this.tutor, this.id);
  final TutorStore tutor;
  final String id;

  @override
  Widget build(BuildContext context) => Watch((_) {
        final said = tutor.talk(id), waiting = tutor.waiting.value;
        return Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Your talk with the tutor',
          child: ScrollArea(
            reach: true,
            radius: 6,
            controller: tutor.log,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
              if (said.isEmpty)
                const Soft('I can see this lesson, your code and what happened when it ran. I explain and give hints. I do not write the finished answer, because you learn it by writing it.'),
              for (final m in said) KeyedSubtree(key: ObjectKey(m), child: _bubble(m)),
              if (waiting != null)
                Semantics(
                  liveRegion: true,
                  child: _framed(Words(
                      waiting.id != id
                          ? 'The tutor is still answering in the lesson “${waiting.title}”.'
                          : said.lastOrNull is Asked
                              ? 'Reading your code and thinking…'
                              : 'Still looking at your code…',
                      style: _style(soft))),
                ),
            ]),
          ),
        );
      });

  static TextStyle _style([Color color = textColor]) => bodyStyle(size: 16, height: 1.55, color: color);
  static Widget _framed(Widget child, [Color color = branch]) =>
      Container(padding: const EdgeInsets.only(left: 14), decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 2))), child: child);

  static Widget _bubble(Said m) => switch (m) {
        Asked(:final text) => Align(
            alignment: Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: .86,
              child: Align(
                alignment: Alignment.centerRight,
                child: Semantics(
                  label: 'You:',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: const BoxDecoration(
                        color: branchDeep, borderRadius: BorderRadius.only(topLeft: Radius.circular(14), topRight: Radius.circular(14), bottomLeft: Radius.circular(14), bottomRight: Radius.circular(4))),
                    child: Text(text, style: _style()),
                  ),
                ),
              ),
            ),
          ),
        Replied(:final text) => Semantics(liveRegion: true, label: 'Tutor:', child: _framed(Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 9, children: written(text)))),
        NoReply(:final text) => Semantics(liveRegion: true, label: 'Tutor:', child: _framed(Text(text, style: _style()), wrong)),
        final ForPeople m => _framed(_ForPeople(m)),
      };

  /// Text with code blocks.
  static List<Widget> written(String text) {
    final out = <Widget>[];
    void plain(String part) {
      for (final l in part.split('\n')) {
        if (l.trim().isNotEmpty) out.add(Prose(l.replaceAll('**', ''), style: _style()));
      }
    }

    var at = 0;
    for (final m in RegExp(r'```[\s\S]*?(?:```|$)').allMatches(text)) {
      plain(text.substring(at, m.start));
      out.add(Printed(m[0]!.replaceFirst(RegExp(r'^```\w*\n?'), '').replaceFirst(RegExp(r'\n?```$'), ''), size: 14, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)));
      at = m.end;
    }
    plain(text.substring(at));
    return out;
  }
}

OutlineInputBorder _frame(Color color) => OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: color));
InputDecoration _box(String? hint) => InputDecoration(
      isDense: true,
      filled: true,
      fillColor: ink,
      hintText: hint,
      hintStyle: bodyStyle(size: 16, height: 1.45, color: dim),
      hintMaxLines: 2,
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: _frame(edge),
      focusedBorder: _frame(branch),
    );

class _ForPeople extends StatelessWidget {
  const _ForPeople(this.m);
  final ForPeople m;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 9, children: [
        Text('Real people answer in the LangChain forum. Fill in the last two lines, copy the text and post it there. Take out anything private first.', style: bodyStyle(size: 16, height: 1.55)),
        Semantics(label: 'Your question for the forum', child: TextField(controller: m.field, focusNode: m.focus, minLines: 9, maxLines: 9, style: codeStyle(size: 14, height: 1.5), decoration: _box(null))),
        Wrap(spacing: 10, runSpacing: 10, children: [
          Watch((_) => Btn(m.copy.value, m.take)),
          Btn('Open the forum', () => Browser.open('https://forum.langchain.com/'), kind: BtnKind.quiet, link: true),
        ]),
      ]);
}

class _Ask extends StatelessWidget {
  const _Ask(this.tutor, this.lesson, {required this.cramped});
  final bool cramped;
  final TutorStore tutor;
  final LessonStore lesson;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
        child: Watch((_) {
          final busy = tutor.waiting.value != null;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
            if (cramped && tutor.talk(lesson.lesson.id).isNotEmpty) const SizedBox() else Wrap(spacing: 8, runSpacing: 8, children: [
              for (final q in quickQuestions[lesson.state] ?? const <String>[])
                Tap(
                  onTap: busy ? null : () => tutor.ask(q),
                  radius: 17,
                  builder: (context, hover) => Opacity(
                    opacity: busy ? .5 : 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                      decoration: BoxDecoration(border: Border.all(color: hover ? branch : edge), borderRadius: BorderRadius.circular(17)),
                      child: Text(q, style: bodyStyle(size: 15, height: 1.45, color: hover ? textColor : soft)),
                    ),
                  ),
                ),
            ]),
            Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 8, children: [
              Expanded(
                child: Semantics(
                  label: 'Your question',
                  child: Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onKeyEvent: (_, event) => tutor.onKey(event),
                    child: TextField(
                      controller: tutor.question.controller,
                      focusNode: tutor.question.focusNode,
                      minLines: 2,
                      maxLines: 2,
                      maxLength: 1500,
                      style: bodyStyle(size: 16, height: 1.45),
                      onChanged: (_) => tutor.prepare(),
                      decoration: _box('Ask about this lesson or your code'),
                    ),
                  ),
                ),
              ),
              Btn('Ask', busy ? null : () => tutor.ask(tutor.question.peek), kind: BtnKind.main),
            ]),
            Text.rich(
              TextSpan(text: 'It runs on this computer and can be wrong. Run the code to be sure. ', children: [
                WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: TextLink('Ask a person instead', tutor.toPerson, color: branchText, size: 14)),
              ]),
              style: softStyle(size: 14, height: 1.45),
            ),
          ]);
        }),
      );
}
