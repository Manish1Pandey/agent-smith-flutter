import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../parts/basics.dart';
import '../stores/app.dart';
import '../stores/lesson.dart';
import '../stores/review.dart';

/// Today's review, and when the other questions come back.
class ReviewView extends StatelessWidget {
  const ReviewView(this.store, {super.key});
  final ReviewStore store;

  @override
  Widget build(BuildContext context) => Watch((context) {
        final app = context.of<AppStore>(), total = store.due.length, at = store.state, narrow = windowWidth(context) <= 900, next = app.course.state.next;
        final count = !store.over
            ? 'Question ${at + 1} of $total, from “${store.due[at].title}”'
            : total > 0
                ? 'That was everything for today.'
                : 'Go on learning. When something is due, the number appears at the top of every page.';
        final left = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Heading(total > 0 ? 'What do you still know?' : 'Nothing to review today', size: fluid(context, 32, .044, 52), level: 1, weight: 750, spacing: -.035, focusNode: app.heading),
          const SizedBox(height: 14),
          Semantics(liveRegion: true, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: ch(56)), child: Words(count, style: bodyStyle(color: soft)))),
          const SizedBox(height: 34),
          if (store.over)
            next != null ? Btn('Go on: ${next.title}', () => app.to(next.id), kind: BtnKind.main, link: true) : Btn('Course map', () => app.to(''), kind: BtnKind.main, link: true)
          else ...[
            RecallCard(store.cards[at], key: ValueKey(at)),
            if (store.answered.value) Padding(padding: const EdgeInsets.only(top: 28), child: Btn(at + 1 < total ? 'Next question' : 'Finish', store.next, kind: BtnKind.main, focusNode: store.nextFocus)),
          ],
        ]);
        final plan = _Plan(store.plan.value);
        final pad = fluid(context, 22, .03, 40);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Padding(
              padding: EdgeInsets.fromLTRB(fluid(context, 16, .04, 48), tall(context, 36, .08, 90), fluid(context, 16, .04, 48), 100),
              child: narrow
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      left,
                      const SizedBox(height: 48),
                      Container(padding: const EdgeInsets.only(top: 30), decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))), child: plan),
                    ])
                  : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(flex: 3, child: left),
                      SizedBox(width: fluid(context, 36, .06, 96)),
                      Expanded(flex: 2, child: Container(padding: EdgeInsets.only(left: pad), decoration: const BoxDecoration(border: Border(left: BorderSide(color: line))), child: plan)),
                    ]),
            ),
          ),
        );
      });
}

class _Plan extends StatelessWidget {
  const _Plan(this.all);
  final List<Planned> all;

  @override
  Widget build(BuildContext context) {
    final later = [for (final q in all) if (q.days > 0) q];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Heading('How a memory gets strong', size: 21),
      const SizedBox(height: 10),
      const Soft('A question you miss waits here. Each time you know it, it waits longer. After the last stop it is yours.'),
      const SizedBox(height: 26),
      Row(children: [
        for (final (step, days) in const [1, 3, 7, 21].indexed)
          Expanded(
            child: Builder(builder: (context) {
              final n = all.where((q) => q.step == step).length;
              return MergeSemantics(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                  Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: deck, shape: BoxShape.circle, border: Border.all(color: n > 0 ? wait : edge, width: 2)),
                      child: Text('$n', style: titleStyle(17, spacing: 0, color: n > 0 ? wait : dim)),
                    ),
                    if (step < 3) Expanded(child: Container(height: 2, color: edge)),
                  ]),
                  Soft(days == 1 ? '1 day' : '$days days', size: 14),
                ]),
              );
            }),
          ),
      ]),
      const SizedBox(height: 28),
      if (later.isEmpty) Soft(all.isNotEmpty ? 'Nothing else is waiting.' : 'No questions are waiting. They come from the Remember step at the end of each lesson.'),
      for (final q in later.take(6)) _row([Expanded(child: Words(q.title, style: bodyStyle(size: 15.5))), Soft(q.days == 1 ? 'tomorrow' : 'in ${q.days} days')]),
      if (later.length > 6) _row([Soft('and ${later.length - 6} more')]),
    ]);
  }

  static Widget _row(List<Widget> children) => Container(
      padding: const EdgeInsets.symmetric(vertical: 9), decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))), child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: children));
}

/// A question to answer aloud, and then its answer.
class RecallCard extends StatelessWidget {
  const RecallCard(this.card, {super.key});
  final RecallStore card;

  @override
  Widget build(BuildContext context) => Watch((context) {
        final at = card.state, pad = fluid(context, 22, .03, 36), trouble = card.trouble.value;
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Dots(
            radius: 16,
            border: true,
            padding: EdgeInsets.all(pad),
            child: SizedBox(
              width: double.infinity,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Heading(card.q, size: 21, level: 3, height: 1.35),
                const SizedBox(height: 18),
                if (at != Recall.asked)
                  Padding(padding: const EdgeInsets.only(bottom: 18), child: Semantics(liveRegion: true, child: Rise(time: 350, child: Note(color: go, child: Words(card.a))))),
                switch (at) {
                  Recall.asked => Btn('Show the answer', card.showAnswer),
                  Recall.shown || Recall.saving => Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Btn('I knew it', at == Recall.saving ? null : () => card.save(remembered: true), focusNode: card.knewFocus),
                      Btn('I missed it', at == Recall.saving ? null : () => card.save(remembered: false)),
                    ]),
                  Recall.knew => Semantics(liveRegion: true, child: const Soft('Good.')),
                  Recall.missed => Semantics(liveRegion: true, child: const Soft('Saved. It comes back tomorrow.')),
                },
                if (trouble != null) Padding(padding: const EdgeInsets.only(top: 10), child: Semantics(liveRegion: true, child: Soft(trouble))),
              ]),
            ),
          ),
        );
      });
}
