import 'dart:async';
import 'dart:math';

import 'package:flutter_lucia/flutter_lucia.dart';

import '../api.dart';
import '../platform.dart';
import 'graph.dart';

/// Plays back what really happened in a graph. Its state is the moment that is shown.
class PlayerStore extends Store<int> {
  PlayerStore(Json graph, List<dynamic> steps, List<dynamic> runs)
      : picture = GraphPicture(graph),
        super(0) {
    final all = moments(picture, steps, runs);
    list = all.list;
    this.runs = all.runs;
    if (!Browser.calm && list.length > 1) _begin(0);
  }

  final GraphPicture picture;
  late final List<Moment> list;
  late final int runs;
  Timer? _timer;

  late final playing = cell(false);

  /// Rises with every change, so that the drawing knows when to move.
  late final beat = cell(0);
  bool moving = false;

  Moment get now => list[state];
  Scene get scene => sceneAt(picture, list, state, moving: moving);

  void _show(int at, {bool moving = false}) {
    this.moving = moving && !Browser.calm;
    set(at.clamp(0, list.length - 1));
    beat.value++;
  }

  Duration get _pace => Duration(milliseconds: (26000 / list.length).clamp(450, 1500).round());

  void _begin(int from) {
    pause();
    _show(from, moving: true);
    if (from >= list.length - 1) return;
    playing.value = true;
    _timer = Timer.periodic(_pace, (_) {
      _show(peek + 1, moving: true);
      if (peek >= list.length - 1) pause();
    });
  }

  void pause() {
    _timer?.cancel();
    _timer = null;
    playing.value = false;
  }

  void toggle() => _timer != null ? pause() : _begin(peek >= list.length - 1 ? 0 : peek + 1);
  void back() => jump(peek - 1);
  void ahead() {
    pause();
    _show(min(peek + 1, list.length - 1), moving: true);
  }

  void jump(int at) {
    pause();
    _show(at);
  }

  String get place {
    final m = now;
    final run = runs > 1 ? 'run ${m.run + 1} of $runs${m.resumed ? ' (continued)' : ''}, ' : '';
    return run + (m.steps.isNotEmpty ? 'step ${m.round + 1} of ${m.total}' : m.pause != null ? 'paused' : 'end');
  }

  String get spoken => '$place: ${now.steps.isNotEmpty ? now.steps.map((s) => s['node']).join(' and ') : now.pause != null ? 'paused' : 'finished'}';

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
