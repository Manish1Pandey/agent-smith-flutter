import 'dart:async';

import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../look.dart';
import '../parts/basics.dart';
import '../platform.dart';
import '../stores/app.dart';

/// A model for each kind of job, what is on this computer and what fits it.
class ModelsView extends StatelessWidget {
  const ModelsView(this.data, {super.key});
  final Json data;

  @override
  Widget build(BuildContext context) {
    final memory = data['memory'], jobs = List<Json>.from(data['jobs']), cloud = data['cloud'] as Json, app = context.of<AppStore>();
    return WidePage(children: [
      Heading('A model for each job', size: fluid(context, 36, .05, 60), level: 1, spacing: -.04, focusNode: app.heading),
      WideLead('No single model is best at everything. This computer has $memory GB of memory, and the list says what fits. The lessons use qwen3:8b unless they say another name.'),
      if (data['running'] != true)
        const Padding(
            padding: EdgeInsets.only(bottom: 40), child: Msg(children: [Words('Ollama does not answer, so the page cannot see which models you have. Open the Ollama app and reload.')])),
      LayoutBuilder(builder: (context, box) {
        final gap = fluid(context, 32, .05, 72), two = box.maxWidth >= 860 + gap;
        final cards = [for (final j in jobs) _Job(j, memory)];
        if (!two) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 44, children: cards);
        return Column(spacing: 44, children: [
          for (var i = 0; i < cards.length; i += 2)
            Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: gap, children: [Expanded(child: cards[i]), Expanded(child: i + 1 < cards.length ? cards[i + 1] : const SizedBox())]),
        ]);
      }),
      const WideTitle('To download a model'),
      const WideText('Copy the command, paste it into Terminal and press Enter. When it is done, reload this page.'),
      const WideTitle('Before you use a cloud model'),
      WideText('${cloud['warn']}'),
      const SizedBox(height: 17),
      WideText('${cloud['how']}'),
    ]);
  }
}

class _Job extends StatelessWidget {
  const _Job(this.job, this.memory);
  final Json job;
  final Object? memory;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Heading(job['name'], size: 20),
        Padding(padding: const EdgeInsets.fromLTRB(0, 6, 0, 10), child: Soft(job['what'])),
        for (final Json m in job['local']) _model(m),
        if ('${job['cloud'] ?? ''}'.isNotEmpty)
          _framed(Prose('Larger, in the cloud: `${job['cloud']}`', style: bodyStyle(size: 15, color: soft))),
      ]);

  static Widget _framed(Widget child) => Container(padding: const EdgeInsets.symmetric(vertical: 12), decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))), child: child);

  Widget _model(Json m) {
    final num gb = m['gb'];
    final fits = m['fits'] == true, tested = '${m['tested'] ?? ''}';
    return _framed(Row(spacing: 16, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
          Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [Prose('`${m['name']}`', style: bodyStyle(color: fits ? textColor : dim)), Soft(gb < 1 ? '${(gb * 1000).round()} MB' : '$gb GB')]),
          Soft(tested.isNotEmpty ? tested : fits ? 'Not tested by this course yet.' : 'Not tested by this course.', size: 15),
        ]),
      ),
      if (m['installed'] == true)
        Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [const Drawing(Drawing.tick, color: go, width: 2.4), Text('On this computer', style: bodyStyle(size: 15, color: go))])
      else if (fits)
        _Copy(m['name'])
      else
        Soft('Too big for $memory GB of memory'),
    ]));
  }
}

/// The words on a copy button.
class CopyStore extends Store<String> {
  CopyStore() : super('Copy command');
  Timer? _back;
  Future<void> copy(String text) async {
    set(await Browser.copy(text) ? 'Copied' : text);
    _back?.cancel();
    _back = Timer(const Duration(milliseconds: 2500), () => set('Copy command'));
  }

  @override
  void dispose() {
    _back?.cancel();
    super.dispose();
  }
}

class _Copy extends StatelessWidget {
  const _Copy(this.name);
  final String name;
  @override
  Widget build(BuildContext context) => Scope.watch(
      CopyStore.new,
      (words) => Tap(
            onTap: () => words.copy('ollama pull $name'),
            label: words.state == 'Copy command' ? 'Copy the command that downloads $name' : words.state,
            radius: 8,
            builder: (context, hover) => Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(border: Border.all(color: hover ? go : edge), borderRadius: BorderRadius.circular(8)),
              child: Text(words.state, style: bodyStyle(size: 15)),
            ),
          ));
}

/// The frame of the pages beside the lessons.
class WidePage extends StatelessWidget {
  const WidePage({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Padding(
            padding: EdgeInsets.fromLTRB(fluid(context, 16, .04, 48), tall(context, 36, .08, 84), fluid(context, 16, .04, 48), 110),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      );
}

class WideLead extends StatelessWidget {
  const WideLead(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 40), child: Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: ch(62, 19)), child: Words(text, style: bodyStyle(size: 19, color: soft)))));
}

class WideTitle extends StatelessWidget {
  const WideTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(0, 56, 0, 12), child: Heading(text, size: 24));
}

class WideText extends StatelessWidget {
  const WideText(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Align(alignment: Alignment.centerLeft, child: Prose(text, maxWidth: ch(68)));
}
