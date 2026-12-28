import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../look.dart';
import '../stores/graph.dart';
import '../stores/player.dart';
import 'basics.dart';

/// Draws a graph and plays back what really happened in it.
class GraphPlayer extends StatelessWidget {
  const GraphPlayer(this.player, {super.key});
  final PlayerStore player;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final picture = player.picture, moves = player.list.isNotEmpty, narrow = box.maxWidth <= 560, below = picture.big || narrow;
        final side = moves && !below;
        final canvas = Dots(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 18),
          child: Center(heightFactor: side ? null : 1, child: moves ? Watch((_) => _Moving(player: player, beat: player.beat.value, scene: player.scene)) : _still(picture)),
        );
        final legend = picture.sometimes
            ? Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: const Wrap(spacing: 18, runSpacing: 6, children: [_Key('always', edge, false), _Key('only sometimes', Color(0xFF8478D6), true)]),
              )
            : null;
        final limit = BoxConstraints(maxHeight: picture.big ? 720 : narrow ? 420 : 430);
        final drawing = ConstrainedBox(constraints: BoxConstraints(maxHeight: limit.maxHeight + 36), child: canvas);
        Widget state(BoxConstraints size, Border border) => Container(
              width: double.infinity,
              constraints: size,
              decoration: BoxDecoration(border: border),
              child: Watch((_) => Semantics(container: true, label: 'State at this step', child: ScrollArea(reach: true, radius: 6, padding: const EdgeInsets.fromLTRB(4, 16, 18, 16), child: _State(player.now, key: ValueKey(player.state))))),
            );
        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: deck, borderRadius: BorderRadius.circular(16)),
          foregroundDecoration: BoxDecoration(border: Border.all(color: line), borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (moves) _Controls(player, room: box.maxWidth),
            if (!moves || below) ...[
              drawing,
              ?legend,
              if (moves) state(const BoxConstraints(minHeight: 210, maxHeight: 360), const Border(top: BorderSide(color: line))),
            ] else ...[
              // As high as the drawing, or as the state beside it when that needs more.
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: _high(picture, box.maxWidth / 2 - 20, limit.maxHeight) + 36),
                child: Stack(children: [
                  Positioned(left: 0, top: 0, bottom: 0, width: box.maxWidth / 2, child: DecoratedBox(position: DecorationPosition.foreground, decoration: const BoxDecoration(border: Border(right: BorderSide(color: line))), child: canvas)),
                  Padding(padding: EdgeInsets.only(left: box.maxWidth / 2), child: state(const BoxConstraints(minHeight: 270, maxHeight: 460), const Border())),
                ]),
              ),
              ?legend,
            ],
          ]),
        );
      });

  static double _high(GraphPicture p, double width, double limit) => min(limit, min(width, p.frame.width * 1.12) * p.frame.height / p.frame.width);
  static Widget _still(GraphPicture picture) => _Picture(picture, scene: null, time: 9999);
}

class _Key extends StatelessWidget {
  const _Key(this.text, this.color, this.dashes);
  final String text;
  final Color color;
  final bool dashes;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
        CustomPaint(size: const Size(20, 2), painter: Dashes(color, dash: dashes ? 4 : 20, gap: dashes ? 4 : 0)),
        Text(text, style: softStyle(size: 14)),
      ]);
}

class _Controls extends StatelessWidget {
  const _Controls(this.player, {required this.room});
  final PlayerStore player;
  final double room;

  Widget _button(String label, List<List<Offset>> shape, VoidCallback? press, {bool main = false}) => Tap(
        onTap: press,
        label: label,
        radius: 8,
        builder: (context, hover) => Opacity(
          opacity: press == null ? .35 : 1,
          child: Container(
            width: 44,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: main || hover ? raise : null, border: Border.all(color: main ? edge : Colors.transparent), borderRadius: BorderRadius.circular(8)),
            child: Drawing(shape, fill: true),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Watch((_) {
        final at = player.state, last = player.list.length - 1, on = player.playing.value;
        final slider = SliderTheme(
          data: SliderThemeData(
            trackHeight: 4,
            activeTrackColor: edge,
            inactiveTrackColor: edge,
            thumbColor: go,
            overlayColor: go.withAlpha(30),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7, elevation: 0, pressedElevation: 0),
            tickMarkShape: SliderTickMarkShape.noTickMark,
            showValueIndicator: ShowValueIndicator.never,
          ),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.home): () => player.jump(0),
              const SingleActivator(LogicalKeyboardKey.end): () => player.jump(last),
              const SingleActivator(LogicalKeyboardKey.pageUp): () => player.jump(at + max(1, last ~/ 10)),
              const SingleActivator(LogicalKeyboardKey.pageDown): () => player.jump(at - max(1, last ~/ 10)),
            },
            child: MergeSemantics(
              child: Semantics(
                label: 'Step',
                child: Slider(
                  value: at.toDouble(),
                  max: max(1, last).toDouble(),
                  divisions: max(1, last),
                  onChanged: last == 0 ? null : (v) => player.jump(v.round()),
                  semanticFormatterCallback: (_) => player.spoken,
                ),
              ),
            ),
          ),
        );
        final place = Text(player.place, style: codeStyle(size: 14, color: soft));
        final buttons = [
          _button('One step back', Drawing.back, at == 0 ? null : player.back),
          _button(on ? 'Pause' : 'Play', on ? Drawing.pause : Drawing.play, player.toggle, main: true),
          _button('One step on', Drawing.ahead, at == last ? null : player.ahead),
        ];
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: line))),
          child: 26 + 44 * 3 + 8 * 4 + 52 + player.place.length * 8.4 > room
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(spacing: 8, children: [...buttons, Expanded(child: slider)]), place])
              : Row(spacing: 8, children: [...buttons, Expanded(child: slider), place]),
        );
      });
}

/// Plays the change from the moment before to this one: the light runs along the lines, then the boxes answer.
class _Moving extends StatelessWidget {
  const _Moving({required this.player, required this.beat, required this.scene});
  final PlayerStore player;
  final int beat;
  final Scene scene;
  @override
  Widget build(BuildContext context) => !player.moving
      ? _Picture(player.picture, scene: scene, time: 9999)
      : TweenAnimationBuilder<double>(
          key: ValueKey(beat),
          tween: Tween(begin: 0, end: 1100),
          duration: const Duration(milliseconds: 1100),
          builder: (context, ms, _) => _Picture(player.picture, scene: scene, time: ms),
        );
}

class _Picture extends StatelessWidget {
  const _Picture(this.graph, {required this.scene, required this.time});
  final GraphPicture graph;
  final Scene? scene;
  final double time;
  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: graph.label,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: graph.frame.width * 1.12),
          child: AspectRatio(aspectRatio: graph.frame.width / graph.frame.height, child: CustomPaint(painter: _GraphPainter(graph, scene, time))),
        ),
      );
}

class _GraphPainter extends CustomPainter {
  const _GraphPainter(this.graph, this.scene, this.time);
  final GraphPicture graph;
  final Scene? scene;
  final double time;

  static ({Color fill, Color rim, Color ink}) _look(NodeLook look, bool end) => switch (look) {
        NodeLook.idle => (fill: end ? ink : raise, rim: edge, ink: end ? soft : textColor),
        NodeLook.been => (fill: end ? ink : raise, rim: go, ink: end ? soft : textColor),
        NodeLook.live => (fill: go, rim: go, ink: onGo),
        NodeLook.waiting => (fill: wait, rim: wait, ink: const Color(0xFF231700)),
        NodeLook.failed => (fill: wrong, rim: wrong, ink: const Color(0xFF2B0905)),
      };

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / graph.frame.width)
      ..translate(-graph.frame.left, -graph.frame.top);
    Paint stroke(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = c;
    for (final e in graph.lines.values) {
      final color = e.edge.conditional ? maybe : edge, lit = scene?.lit[e.edge.key];
      canvas.drawPath(e.edge.conditional ? dashed(e.line, 5, 5) : e.line, stroke(color, 1.8));
      if (lit != null) {
        final part = lit ? ease.transform((time / 450).clamp(0, 1)) : 1.0;
        for (final m in e.line.computeMetrics()) {
          canvas.drawPath(m.extractPath(0, m.length * part), stroke(go, 2.6));
        }
      }
      canvas.drawPath(e.tip, Paint()..color = lit != null ? go : color);
    }
    final turn = ((time - 260) / 250).clamp(0.0, 1.0);
    for (final n in graph.nodes) {
      final p = graph.place[n]!, end = n == startNode || n == endNode;
      final a = _look(scene?.before[n] ?? NodeLook.idle, end), after = scene?.after[n] ?? NodeLook.idle, b = _look(after, end);
      final box = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(p.x, p.y), width: p.w, height: high), Radius.circular(end ? high / 2 : 11));
      if (after == NodeLook.live && time > 260 && time < 1060) {
        final h = ease.transform((time - 260) / 800);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: box.center, width: p.w * (1 + .22 * h), height: high * (1 + .6 * h)), Radius.circular(end ? high : 14)), stroke(go.withValues(alpha: .9 * (1 - h)), 2));
      }
      canvas
        ..drawRRect(box, Paint()..color = Color.lerp(a.fill, b.fill, turn)!)
        ..drawRRect(box, stroke(Color.lerp(a.rim, b.rim, turn)!, 1.8));
      final names = nodeLines(n), color = Color.lerp(a.ink, b.ink, turn)!;
      for (final (i, t) in names.indexed) {
        _write(canvas, t, Offset(p.x, p.y + (names.length > 1 ? i * 16 - 8 : 0)), codeStyle(size: end || names.length > 1 ? 12.5 : 14, weight: 600, height: 1.2, color: color));
      }
      final times = scene?.visits[n] ?? 0;
      if (times > 1 && turn > 0) _write(canvas, '×$times', Offset(p.x - p.w / 2 - 5, p.y - 16), codeStyle(size: 12, weight: 600, height: 1.2, color: soft), end: true);
    }
  }

  static void _write(Canvas canvas, String text, Offset at, TextStyle style, {bool end = false}) {
    final words = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout();
    words
      ..paint(canvas, at - Offset(end ? words.width : words.width / 2, words.height / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(_GraphPainter old) => old.time != time || old.scene != scene || old.graph != graph;
}

/// What the state was at this moment.
class _State extends StatelessWidget {
  const _State(this.now, {super.key});
  final Moment now;

  // A new value has its green line in the margin, so all words stand in one line.
  static Widget _title(String text) => Padding(padding: const EdgeInsets.only(left: 14, bottom: 4), child: Heading(text, size: 17, level: 3, spacing: -.01));
  static Widget _about(String text) => Padding(padding: const EdgeInsets.only(left: 14, bottom: 14), child: Soft(text));
  static Widget _value(String text) => Padding(padding: const EdgeInsets.only(top: 3, bottom: 11), child: Text(text, style: codeStyle(size: 14, height: 1.55)));

  static Widget _table(Json fields, {bool fresh = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final e in fields.entries)
            _row(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(e.key, style: codeStyle(size: 14, weight: 600, height: 1.32, color: fresh ? go : soft)), _value('${e.value}')]), fresh: fresh),
        ]),
      );

  static Widget _row(Widget child, {required bool fresh}) => fresh
      ? Rise(
          from: const Offset(-10, 0),
          time: 500,
          child: Container(padding: const EdgeInsets.only(left: 12), decoration: const BoxDecoration(border: Border(left: BorderSide(color: go, width: 2))), child: child))
      : Padding(padding: const EdgeInsets.only(left: 14), child: child);

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: _parts());

  List<Widget> _parts() {
    if (now.pause case final pause?) {
      return [_title('Paused ${pause['when']} ${now.pausedAt.map(nodeTitle).join(' and ')}'), _about('The run waits here until it is continued. The state so far'), _table(now.finished)];
    }
    if (now.steps.isEmpty) return [_title('Finished'), _about('The state at the end'), _table(now.finished)];
    final many = now.steps.length, same = {for (final s in now.steps) s['node']}.length == 1;
    return [
      if (many > 1) _about(same && now.steps.any((s) => s['error'] != null) ? 'It was tried $many times.' : '$many steps ran in the same round.'),
      for (final s in now.steps) ..._step(s),
    ];
  }

  List<Widget> _step(Json s) {
    final wrote = Json.from(s['wrote'] ?? const {}), goto = List<String>.from(s['goto'] ?? const []), returned = s['returned'];
    final paused = s['paused'] == true, error = s['error'], received = s['received'];
    return [
      _title(nodeTitle(s['node'])),
      _about(paused || error != null ? 'What happened' : 'It returned'),
      if (paused)
        _about('It paused here and waits for an answer.')
      else if (error != null)
        _about('It stopped here with $error.')
      else if (wrote.isEmpty && returned != null && returned != '' && returned != 'None' && goto.isEmpty)
        Padding(padding: const EdgeInsets.only(bottom: 16), child: _row(_value('$returned'), fresh: true))
      else if (wrote.isEmpty)
        _about(goto.isEmpty ? 'Nothing' : 'Nothing new')
      else
        _table(wrote, fresh: true),
      if (goto.isNotEmpty) _about('and chose: ${goto.map(nodeTitle).join(', ')}'),
      _about('It received'),
      if (received is Map) _table(Json.from(received)) else Padding(padding: const EdgeInsets.only(bottom: 16), child: _row(_value('${s['before']}'), fresh: false)),
    ];
  }
}
