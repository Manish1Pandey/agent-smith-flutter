import 'dart:math';

import 'package:flutter/widgets.dart';

import '../api.dart';

const high = 42.0, _gap = 86.0, _space = 34.0;
const startNode = '__start__', endNode = '__end__', _handler = '__error_handler__';

String nodeTitle(String n) => switch (n) {
      startNode => 'START',
      endNode => 'END',
      _ => n.startsWith(_handler) ? 'if ${n.substring(_handler.length)} fails' : n,
    };

/// Ready-made guards have long names such as PIIMiddleware[email].before_model. Two short lines read better.
List<String> nodeLines(String n) {
  final m = RegExp(r'^(.+?)Middleware(.*)\.(\w+)$').firstMatch(nodeTitle(n));
  return m == null ? [nodeTitle(n)] : ['${m[1]}${m[2]}', m[3]!];
}

double _width(String n) => max(92, nodeLines(n).map((t) => t.length).reduce(max) * 8.6 + 34);

class GraphEdge {
  const GraphEdge(this.from, this.to, this.conditional);
  final String from, to;
  final bool conditional;
  String get key => '$from\n$to';
}

class GraphNode {
  GraphNode(this.x, this.y, this.w, this.row);
  final double x, y, w;
  final int row;
}

class DrawnEdge {
  DrawnEdge(this.edge, this.line, this.tip);
  final GraphEdge edge;
  final Path line, tip;
}

class _Side {
  _Side(this.e, this.a, this.b, this.side)
      : top = min(a.row, b.row),
        low = max(a.row, b.row);
  final GraphEdge e;
  final GraphNode a, b;
  final int side, top, low;
  double reach = 0;
}

/// A graph with a place for every box and every line.
class GraphPicture {
  factory GraphPicture(Json graph) {
    final nodes = List<String>.from(graph['nodes']);
    final edges = [for (final e in graph['edges']) GraphEdge(e['from'], e['to'], e['conditional'] == true)];
    // LangGraph draws an error handler without a line to its step, so add the line.
    for (final n in nodes.where((n) => n.startsWith(_handler) && !edges.any((e) => e.to == n)).toList()) {
      edges.add(GraphEdge(n.substring(_handler.length), n, true));
    }
    return GraphPicture._(nodes, edges, _arrange(nodes, edges));
  }

  GraphPicture._(this.nodes, this.edges, this.place) {
    _draw();
  }

  final List<String> nodes;
  final List<GraphEdge> edges;
  final Map<String, GraphNode> place;
  final Map<String, DrawnEdge> lines = {};
  late final Rect frame;

  bool get big => frame.width > 310 || frame.height > 600;
  bool get sometimes => edges.any((e) => e.conditional);
  String get label => 'Your graph: ${edges.map((e) => '${nodeTitle(e.from)} to ${nodeTitle(e.to)}${e.conditional ? ' sometimes' : ''}').join(', ')}';

  /// Rows from START downwards. Edges that lead back up do not count, so loops stay readable.
  static Map<String, GraphNode> _arrange(List<String> nodes, List<GraphEdge> edges) {
    final out = {for (final n in nodes) n: [for (final e in edges) if (e.from == n && e.to != n && nodes.contains(e.to)) e.to]};
    final back = <String>{}, seen = <String, int>{}, order = <String>[];
    void visit(String n) {
      seen[n] = 1;
      for (final m in out[n]!) {
        if (seen[m] == 1) {
          back.add('$n\n$m');
        } else if (seen[m] == null) {
          visit(m);
        }
      }
      seen[n] = 2;
      order.insert(0, n);
    }

    for (final n in [startNode, ...nodes]) {
      if (nodes.contains(n) && seen[n] == null) visit(n);
    }
    final row = {for (final n in nodes) n: 0};
    for (final n in order) {
      for (final m in out[n]!) {
        if (!back.contains('$n\n$m')) row[m] = max(row[m]!, row[n]! + 1);
      }
    }
    if (nodes.contains(endNode)) row[endNode] = [1, for (final n in nodes) if (n != endNode) row[n]! + 1].reduce(max);

    final rows = <int, List<String>>{};
    for (final n in nodes) {
      (rows[row[n]!] ??= []).add(n);
    }
    final place = <String, GraphNode>{};
    for (final y in rows.keys.toList()..sort()) {
      double pull(String n) {
        final from = [for (final e in edges) if (e.to == n && place[e.from] != null) place[e.from]!.x];
        return from.isEmpty ? 0 : from.reduce((a, b) => a + b) / from.length;
      }

      final names = rows[y]!, pulls = {for (final n in names) n: pull(n)}, first = {for (final (i, n) in names.indexed) n: i};
      names.sort((a, b) {
        final by = pulls[a]!.compareTo(pulls[b]!);
        return by != 0 ? by : first[a]! - first[b]!;
      });
      var x = -(names.fold(0.0, (sum, n) => sum + _width(n)) + _space * (names.length - 1)) / 2;
      for (final n in names) {
        place[n] = GraphNode(x + _width(n) / 2, y * _gap, _width(n), y);
        x += _width(n) + _space;
      }
    }
    return place;
  }

  void _draw() {
    final all = place.values.toList(), sides = <_Side>[];
    var left = all.map((p) => p.x - p.w / 2).reduce(min), right = all.map((p) => p.x + p.w / 2).reduce(max);
    Path tip(List<(double, double)> at) => Path()..addPolygon([for (final (x, y) in at) Offset(x, y)], true);
    void add(GraphEdge e, Path line, Path head) => lines[e.key] = DrawnEdge(e, line, head);

    for (final e in edges) {
      final a = place[e.from], b = place[e.to];
      if (a == null || b == null) continue;
      if (e.from == e.to) {
        final x = a.x + a.w / 2;
        add(e, Path()..moveTo(x, a.y - 10)..relativeCubicTo(34, -14, 34, 34, 8, 20), tip([(x + 9, a.y + 5), (x + 9, a.y + 15), (x, a.y + 11)]));
        right = max(right, x + 34);
      } else if (b.row == a.row + 1) {
        final shift = edges.any((o) => o.from == e.to && o.to == e.from) ? -14.0 : 0.0, y1 = a.y + high / 2, y2 = b.y - high / 2 - 8;
        final x1 = a.x + shift, x2 = b.x + shift;
        add(e, Path()..moveTo(x1, y1)..cubicTo(x1, y1 + 22, x2, y2 - 22, x2, y2), tip([(x2 - 5, y2), (x2 + 5, y2), (x2, y2 + 8)]));
      } else {
        final beside = all.where((p) => p.row == a.row && p != a);
        final side = beside.any((p) => p.x > a.x) && !beside.any((p) => p.x < a.x)
            ? -1
            : beside.isNotEmpty
                ? 1
                : b.row > a.row
                    ? -1
                    : 1;
        sides.add(_Side(e, a, b, side));
      }
    }
    // Short lines run inside, longer ones outside them, so two lines never share a lane.
    final given = {for (final (i, s) in sides.indexed) s: i};
    sides.sort((p, q) => (p.low - p.top) != (q.low - q.top) ? (p.low - p.top) - (q.low - q.top) : given[p]! - given[q]!);
    for (final (i, s) in sides.indexed) {
      s.reach = [
            for (final p in all) if (p.row >= s.top && p.row <= s.low) s.side * p.x + p.w / 2 + 8,
            for (final o in sides.take(i)) if (o.side == s.side && o.top <= s.low && o.low >= s.top) o.reach,
          ].reduce(max) +
          17;
    }
    // At one box, lines going up sit above lines going down. That order keeps them from crossing.
    double port(GraphNode box, _Side s) {
      bool up(_Side o) => (o.a == box ? o.b : o.a).row < box.row;
      final here = sides.where((o) => o.side == s.side && (o.a == box || o.b == box)).toList();
      here.sort((p, q) {
        final by = (up(q) ? 1 : 0) - (up(p) ? 1 : 0);
        return by != 0 ? by : (up(p) ? p.reach.compareTo(q.reach) : q.reach.compareTo(p.reach));
      });
      return box.y + (here.indexOf(s) - (here.length - 1) / 2) * min(11, 30 / here.length);
    }

    for (final s in sides) {
      final a = s.a, b = s.b, side = s.side, far = side * s.reach;
      final x1 = a.x + side * a.w / 2, x2 = b.x + side * (b.w / 2 + 8), y1 = port(a, s), y2 = port(b, s);
      final v = y2 < y1 ? -1 : 1, r = min(12.0, (y2 - y1).abs() / 2);
      add(
          s.e,
          Path()
            ..moveTo(x1, y1)
            ..lineTo(far - side * r, y1)
            ..quadraticBezierTo(far, y1, far, y1 + v * r)
            ..lineTo(far, y2 - v * r)
            ..quadraticBezierTo(far, y2, far - side * r, y2)
            ..lineTo(x2, y2),
          tip([(x2, y2 - 5), (x2, y2 + 5), (x2 - side * 8, y2)]));
      left = min(left, far);
      right = max(right, far);
    }
    left -= 26;
    right += 26;
    final wide = max(right - left, 300.0);
    frame = Rect.fromLTWH((left + right - wide) / 2, -high / 2 - 8, wide, all.map((p) => p.y).reduce(max) + high + 16);
  }
}

/// What a box shows at one moment.
enum NodeLook { idle, been, live, waiting, failed }

/// One moment of the replay: a round of steps, a pause, or the end of a run.
class Moment {
  Moment({required this.run, required this.round, required this.total, required this.resumed, this.steps = const [], this.pause, this.finished = const {}});
  final int run, round, total;
  final bool resumed;
  final List<Json> steps;
  final Json? pause;
  final Json finished;
  List<String> get pausedAt => List<String>.from(pause!['nodes']);
}

/// Turns recorded steps into moments: one for each round, and one where a run ends.
({List<Moment> list, int runs}) moments(GraphPicture graph, List<dynamic> steps, List<dynamic> runs) {
  final mine = <int, List<Json>>{};
  for (final Json s in steps) {
    if (s['node'] != startNode) (mine[s['run']] ??= []).add(s); // a choice at START is not a step
  }
  final list = <Moment>[];
  final known = [for (final n in mine.keys.toList()..sort()) if (mine[n]!.every((s) => graph.nodes.contains(s['node']))) mine[n]!];
  for (final (number, run) in known.indexed) {
    final rounds = <List<Json>>[];
    for (final s in run) {
      final same = rounds.where((r) => r.first['step'] == s['step']).firstOrNull;
      same == null ? rounds.add([s]) : same.add(s);
    }
    final index = run.first['run'] as int, end = index < runs.length ? runs[index] as Json? : null, resumed = end?['resumed'] == true;
    for (final (i, r) in rounds.indexed) {
      list.add(Moment(run: number, round: i, steps: r, total: rounds.length, resumed: resumed));
    }
    final last = rounds.last, pause = end?['paused'] as Json?, result = Json.from(end?['result'] ?? const {});
    final whole = last.every((s) => !_yes(s['paused']) && !_yes(s['error']) && s['returned'] != null);
    if (pause != null || whole && last.any((s) => graph.edges.any((e) => e.from == s['node'] && e.to == endNode))) {
      list.add(Moment(run: number, round: rounds.length, total: rounds.length, resumed: resumed, pause: pause, finished: result));
    }
  }
  return (list: list, runs: known.length);
}

bool _yes(Object? value) => value != null && value != false && value != '';

/// How the whole graph looks at one moment.
class Scene {
  final Map<String, NodeLook> before = {}, after = {};
  final Map<String, int> visits = {};

  /// Lines that are lit, and whether the light runs along them just now.
  final Map<String, bool> lit = {};
}

Scene sceneAt(GraphPicture graph, List<Moment> list, int at, {required bool moving}) {
  final scene = Scene(), now = list[at];
  final all = [...list.take(at).where((m) => m.run == now.run), now];
  void light(String from, String to, bool slow) {
    final key = '$from\n$to';
    if (!graph.lines.containsKey(key)) return;
    scene.lit[key] = slow;
    scene.before[from] = NodeLook.been;
  }

  var before = now.resumed ? <String>[] : [startNode];
  for (final m in all) {
    final newest = identical(m, now);
    final names = m.steps.isNotEmpty
        ? {for (final s in m.steps) s['node'] as String}.toList()
        : m.pause != null
            ? m.pausedAt.where(graph.place.containsKey).toList()
            : [if (graph.place.containsKey(endNode)) endNode];
    for (final to in names) {
      for (final from in before) {
        final prior = list.where((x) => x.run == m.run && x.round == m.round - 1).firstOrNull;
        final said = prior?.steps.where((s) => s['node'] == from).firstOrNull?['goto'] as List?;
        if (said == null || said.isEmpty || said.contains(to) || graph.lines.containsKey('$from\n$to')) light(from, to, newest && moving);
      }
    }
    for (final s in m.steps) {
      scene.visits[s['node']] = (scene.visits[s['node']] ?? 0) + 1;
    }
    if (!newest) {
      for (final n in names) {
        scene.before[n] = NodeLook.been;
      }
    }
    before = names;
  }
  scene.after.addAll(scene.before);
  if (now.pause != null) {
    for (final n in now.pausedAt) {
      scene.after[n] = NodeLook.waiting;
    }
  } else if (now.steps.isEmpty) {
    scene.after[endNode] = NodeLook.live;
  }
  for (final s in now.steps) {
    scene.after[s['node']] = _yes(s['paused']) ? NodeLook.waiting : _yes(s['error']) ? NodeLook.failed : NodeLook.live;
  }
  return scene;
}
