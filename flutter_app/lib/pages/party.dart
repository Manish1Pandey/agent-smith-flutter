import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../parts/basics.dart';
import '../stores/app.dart';
import 'frame.dart';
import 'map.dart';

/// A whole stage is proved: the one moment that takes over the screen.
class Party extends StatelessWidget {
  const Party(this.stage, {super.key});
  final int stage;

  @override
  Widget build(BuildContext context) => Watch((context) {
        final app = context.of<AppStore>(), course = app.course.state, last = stage == course.stages.length - 1;
        final onward = last ? null : course.of(stage + 1).where((l) => l.open && !l.passed).firstOrNull;
        void close() => app.party.value = null;
        final box = fluid(context, 38, .08, 72), title = last ? 'You finished the last stage.' : 'You passed ${course.stages[stage]}.';
        Widget station(int s) {
          final won = s == stage, opens = s == stage + 1, done = course.proved(s), lit = !opens && (done || won);
          final face = Container(
            width: box,
            height: box,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: opens ? goDeep : lit ? go : deck,
              border: Border.all(color: lit || opens ? go : edge, width: 2),
              borderRadius: BorderRadius.circular(box * .28),
              boxShadow: opens ? const [BoxShadow(color: Color(0x1F2FE3C8), spreadRadius: 9)] : null,
            ),
            child: done ? Drawing(Drawing.tick, size: box * .46, color: opens ? go : onGo, width: 2.2) : Text('$s', style: titleStyle(fluid(context, 17, .024, 28), spacing: 0, color: opens ? go : soft)),
          );
          if (!won && !opens) return face;
          return Once(
            delay: won ? 250 : 1900,
            time: won ? 800 : 700,
            curve: won ? Curves.easeOutBack : ease,
            builder: (context, t) => Transform.scale(scale: won ? .4 + .6 * t : .8 + .2 * t, child: Opacity(opacity: won ? 1 : (.35 + .65 * t).clamp(0, 1), child: face)),
          );
        }

        Widget joint(int s) => s == stage + 1
            ? Once(delay: 900, time: 1100, builder: (context, t) => LinearProgressIndicator(value: t, minHeight: 3, color: go, backgroundColor: edge))
            : Container(height: 3, color: s <= stage && course.proved(s - 1) || s == stage ? go : edge);
        final stations = [for (var s = 0; s < course.stages.length; s++) station(s)];
        final small = windowWidth(context) < 760;
        return Dialogue(
          label: title,
          onClose: close,
          child: Dots(
            color: ink,
            child: Center(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: fluid(context, 20, .05, 56), vertical: 40),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ExcludeSemantics(
                        child: small
                            ? Wrap(spacing: 8, runSpacing: 8, children: stations)
                            : Row(children: [for (final (s, face) in stations.indexed) ...[if (s > 0) Expanded(child: joint(s)), face]]),
                      ),
                      SizedBox(height: tall(context, 44, .09, 92)),
                      Rise(delay: 500, time: 600, child: Heading(title, size: fluid(context, 36, .06, 68), weight: 750, spacing: -.04, height: 1.03)),
                      const SizedBox(height: 22),
                      Rise(
                        delay: 650,
                        time: 600,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: ch(52, 19)),
                          child: Words(
                              last
                                  ? 'You can build agents, train a small model, and give a long job to an agent with limits. Now build something of your own that somebody needs.'
                                  : 'Your code did this, under test. This is what you can do now:',
                              style: bodyStyle(size: 19, color: soft)),
                        ),
                      ),
                      if (!last)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Rise(
                            delay: 800,
                            time: 600,
                            child: ConstrainedBox(constraints: BoxConstraints(maxWidth: ch(34, 23)), child: Text(promises[stage].replaceFirst(' No experience needed.', ''), style: titleStyle(23, weight: 600, height: 1.4, spacing: 0))),
                          ),
                        ),
                      const SizedBox(height: 36),
                      Rise(
                        delay: 950,
                        time: 600,
                        child: Wrap(spacing: 10, runSpacing: 10, children: [
                          Btn(onward != null ? 'Start ${course.stages[stage + 1]}' : 'See your whole route', () {
                            close();
                            app.to(onward?.id ?? '');
                          }, kind: BtnKind.main),
                          Btn('Stay here', close, kind: BtnKind.quiet),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
      });
}
