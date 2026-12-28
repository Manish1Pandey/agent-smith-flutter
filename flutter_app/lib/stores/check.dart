import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_lucia/flutter_lucia.dart';

import '../api.dart';
import '../platform.dart';
import 'app.dart';
import 'code.dart';
import 'lesson.dart';
import 'move.dart';

class CheckSkill {
  CheckSkill(Json j)
      : name = j['name'],
        passed = j['passed'],
        lessons = List<String>.from(j['lessons']);
  final String name;
  final bool passed;
  final List<String> lessons;
}

class CheckInfo {
  CheckInfo(Json j)
      : kind = j['kind'],
        closed = j['closed'],
        open = j['open'],
        finished = j['finished'] == null ? null : DateTime.parse(j['finished']).toLocal(),
        late = j['late'] is int ? j['late'] : 0,
        skills = [for (final s in j['skills']) CheckSkill(s)];
  final String kind;
  final String? closed;
  final bool open;
  final DateTime? finished;
  final int late;
  final List<CheckSkill> skills;
  int get solved => skills.where((s) => s.passed).length;
}

class CheckTask {
  CheckTask(Json j)
      : id = j['id'],
        name = j['name'],
        task = j['task'],
        starter = '${'${j['starter']}'.trim()}\n',
        done = j['done'];
  CheckTask.handedIn(CheckTask t)
      : id = t.id,
        name = t.name,
        task = t.task,
        starter = t.starter,
        done = true;
  final String id, name, task, starter;
  final bool done;
}

class CheckData {
  CheckData(Json j)
      : checks = [for (final c in j['checks']) CheckInfo(c)],
        tasks = [for (final t in j['tasks']) CheckTask(t)];
  final List<CheckInfo> checks;
  final List<CheckTask> tasks;
}

/// The skill check: ten tasks without help. What was right is shown only after the check is finished.
class CheckStore extends Store<CheckData> {
  CheckStore(this.app, super.data) {
    _sit();
  }

  final AppStore app;
  Timer? _clock;

  /// The tasks of the check that is open. Empty when none is.
  late final tasks = cell(const <CheckTask>[]);
  late final at = cell(0);
  late final sheet = cell<TaskStore?>(null);
  late final trouble = cell<String?>(null);
  late final sure = cell(false);
  late final report = cell<String?>(null);
  late final reportTrouble = cell<String?>(null);

  String get kind => peek.checks.firstWhere((c) => c.open).kind;
  int get left => tasks.state.where((t) => !t.done).length;
  String _draft(String id) => 'check/$kind/$id';
  String _spent(String id) => 'check/$kind/$id/seconds';
  int seconds(String id) => int.tryParse(app.course.drafts.get(_spent(id)) ?? '') ?? 0;

  void _sit() {
    stop();
    tasks.value = peek.tasks;
    if (peek.tasks.isEmpty) return _open(null);
    turnTo([for (final (i, t) in peek.tasks.indexed) if (!t.done) i].firstOrNull ?? 0, move: false);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      final t = tasks.peek[at.peek];
      if (!Browser.hidden && !t.done) app.course.drafts.set(_spent(t.id), '${seconds(t.id) + 1}');
    });
  }

  void stop() {
    _clock?.cancel();
    _clock = null;
  }

  void _open(TaskStore? next) {
    final old = sheet.peek;
    sheet.value = next;
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  /// Opens a task. The keyboard and the screen reader go with it.
  void turnTo(int task, {bool move = true}) {
    at.value = task;
    sure.value = false;
    trouble.value = null;
    final t = tasks.peek[task];
    _open(t.done ? null : TaskStore(this, t));
    if (move) focusSoon(app.stepHeading);
  }

  void nextOpen() => turnTo(tasks.peek.indexWhere((t) => !t.done));

  String? draftOf(CheckTask t) => app.course.drafts.get(_draft(t.id));
  void keep(CheckTask t, String text) => app.course.drafts.set(_draft(t.id), text);

  Future<void> start(String kind) => _try(() async {
        await app.api('proof/start/$kind', {});
        await _again();
      });

  Future<void> _again() async {
    final data = CheckData(await app.api('proof'));
    if (isDisposed) return;
    report.value = null; // it was about the check before
    reportTrouble.value = null;
    set(data);
    _sit();
    if (app.scroll.hasClients) app.scroll.jumpTo(0);
    focusSoon(app.heading);
  }

  Future<void> _try(Future<void> Function() work) async {
    trouble.value = null;
    try {
      await work();
    } catch (error) {
      trouble.value = plainText(error);
    }
  }

  /// The first press asks again when tasks are still open.
  Future<void> finish() async {
    if (tasks.peek.any((t) => !t.done) && !sure.peek) {
      sure.value = true;
      return;
    }
    await _try(() async {
      await app.api('proof/finish', {});
      await app.course.refresh();
      await _again();
    });
  }

  void handedIn(CheckTask task) {
    app.course.drafts
      ..drop(_draft(task.id))
      ..drop(_spent(task.id));
    tasks.value = [for (final t in tasks.peek) t.id == task.id ? CheckTask.handedIn(t) : t];
    final after = tasks.peek.indexWhere((t) => !t.done);
    turnTo(after >= 0 ? after : at.peek);
    if (app.scroll.hasClients) app.scroll.jumpTo(0);
  }

  Future<void> saveReport() async {
    reportTrouble.value = null;
    try {
      final text = const JsonEncoder.withIndent('  ').convert(await app.api('proof/report'));
      Browser.save('agentmaster-results.json', text);
      report.value = text;
    } catch (error) {
      reportTrouble.value = plainText(error);
    }
  }

  @override
  void dispose() {
    stop();
    sheet.peek?.dispose();
    super.dispose();
  }
}

/// One task of the check. Its state is what the last run showed.
class TaskStore extends Store<Outcome?> {
  TaskStore(this.check, this.task) : super(null) {
    code = own(CodeStore(check.draftOf(task) ?? task.starter, onEdit: (text) => check.keep(task, text)));
  }

  final CheckStore check;
  final CheckTask task;
  late final CodeStore code;
  late final running = cell(false);
  late final handing = cell(false);
  late final sure = cell<int?>(null);
  final choices = [for (var i = 0; i < 3; i++) FocusNode(debugLabel: 'sure ${i + 1}', skipTraversal: i > 0)];

  /// The three answers are one stop for Tab, and the arrow keys choose between them.
  void choose(int n) {
    sure.value = n;
    for (final (i, node) in choices.indexed) {
      node.skipTraversal = i != n - 1;
    }
  }

  void step(int by) {
    final focused = choices.indexWhere((c) => c.hasFocus), to = ((focused < 0 ? (sure.peek ?? 1) - 1 : focused) + by) % 3;
    choose(to + 1);
    choices[to].requestFocus();
  }

  /// What stands under the buttons, and whether it is a fault.
  late final notice = cell<({String text, bool bad})?>(null);

  void _put(Outcome next) {
    if (peek case Ran(:final player?)) player.dispose();
    set(next);
  }

  Future<void> run() async {
    if (running.peek) return;
    running.value = true;
    try {
      final Json result = await check.app.api('proof/run', {'code': code.peek});
      if (isDisposed) return;
      code.controller.markError(result['error']?['line']);
      _put(Ran(result, checking: false));
    } catch (error) {
      if (!isDisposed) _put(Failed(plainText(error)));
    }
    running.value = false;
  }

  Future<void> handIn({required bool skipped}) async {
    if (handing.peek) return;
    if (!skipped && sure.peek == null) {
      notice.value = (text: 'Say first how sure you are.', bad: false);
      return;
    }
    handing.value = true;
    try {
      await check.app.api('proof/answer', {
        'skill': task.id,
        'code': code.peek,
        'sure': sure.peek,
        'skipped': skipped,
        'seconds': check.seconds(task.id).clamp(0, 86400),
      });
      if (!check.isDisposed) check.handedIn(task);
    } catch (error) {
      notice.value = (text: plainText(error), bad: true);
    }
    handing.value = false;
  }

  @override
  void dispose() {
    if (peek case Ran(:final player?)) player.dispose();
    for (final node in choices) {
      node.dispose();
    }
    super.dispose();
  }
}
