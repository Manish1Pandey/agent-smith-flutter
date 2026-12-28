import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_lucia/flutter_lucia.dart';

import '../api.dart';
import '../data.dart';
import '../platform.dart';
import 'app.dart';
import 'code.dart';
import 'move.dart';
import 'player.dart';

/// What stands in the result box.
sealed class Outcome {
  const Outcome();
}

/// Nothing yet, or still at work.
class Waiting extends Outcome {
  const Waiting(this.text);
  final String text;
}

class Failed extends Outcome {
  const Failed(this.text);
  final String text;
}

/// What the program did, with what the lesson adds to it.
class Ran extends Outcome {
  Ran(this.result, {required this.checking, this.extra}) : player = result['graph'] == null ? null : PlayerStore(result['graph'], result['steps'], result['runs']);
  final Json result;
  final bool checking;
  final PlayerStore? player;
  final Extra? extra;
}

/// What a step adds under a result.
enum Extra { change, whyItBroke, strip, whatItShows }

enum Side { task, result }

/// The code box with its buttons and its result. The state is the result.
class BenchStore extends Store<Outcome> {
  BenchStore(this.home, {required this.part, required String original, String? saved, this.check = false, this.real = false})
      : first = '${original.replaceFirst(RegExp(r'^\n+'), '').trimRight()}\n',
        super(const Waiting('')) {
    final drafts = home.app.course.drafts;
    code = own(CodeStore(drafts.get(key) ?? (part == 'build' ? home.lesson.myCode : null) ?? saved ?? first, onEdit: (text) => drafts.set(key, text)));
    set(_waiting);
  }

  final LessonStore home;
  final String part, first;
  final bool check, real;
  late final CodeStore code;
  final box = GlobalKey(), bench = GlobalKey();

  late final show = cell(Side.task);

  /// The action that is running now: run, check or real.
  late final busy = cell<String?>(null);
  late final spoken = cell('');

  String get key => '${home.lesson.id}/$part';
  bool get changed => code.state != first;

  Waiting get _waiting => Waiting(real
      ? 'Try the real model, and you will see here what it answered.'
      : check
          ? 'Check your answer, and you will see here what happened.'
          : 'Run the code, and you will see here what happened.');

  void _put(Outcome next) {
    final old = peek;
    if (old is Ran) old.player?.dispose();
    set(next);
  }

  void startOver() {
    code.replace(first);
    _put(_waiting);
    show.value = Side.task;
  }

  void press() => go(check ? 'check' : real ? 'real' : 'run');

  Future<void> go(String action) async {
    if (busy.peek != null) return;
    busy.value = action;
    spoken.value = 'Running';
    final lesson = home.lesson, drafts = home.app.course.drafts;
    if (real) {
      _put(Waiting('The real model is answering ${lesson.real!.cases} cases, and then hidden ones if you reach the goal. This can take about a minute.'));
      show.value = Side.result;
    }
    try {
      final sent = code.peek;
      final Json result = await home.app.api('lessons/${lesson.id}/$action', {'code': sent});
      if (action != 'run' && !isDisposed && drafts.get(key) == sent) drafts.drop(key); // the server has it now, and nothing newer was typed
      if (isDisposed) return await home.lateResult(part, action, result, sent);
      final extra = await home.onResult(this, action, result, sent);
      if (isDisposed) return;
      code.controller.markError(result['error']?['line']);
      final ran = Ran(result, checking: action != 'run', extra: extra);
      _put(ran);
      show.value = Side.result;
      spoken.value = _said(ran);
    } catch (error) {
      if (isDisposed) return;
      _put(Failed(plainText(error)));
      show.value = Side.result;
      spoken.value = plainText(error);
    } finally {
      if (!isDisposed) {
        busy.value = null;
        home.app.showBench(this);
      }
    }
  }

  static String _said(Ran ran) {
    final r = ran.result, error = r['error'];
    if (error != null) return '${error['line'] == null ? 'The program stopped.' : 'Line ${error['line']} stopped the program.'} ${error['plain']}';
    if (r['cases'] != null) {
      final (strong, more) = caseWords(r);
      return '$strong $more';
    }
    if (r['passed'] == true) return 'Correct. Every check passed.';
    if (r['passed'] == false) return 'Not yet. ${r['failed']}';
    final out = '${r['output']}';
    return out.isEmpty ? 'It ran without errors and printed nothing.' : 'It ran. Printed: ${out.substring(0, out.length.clamp(0, 300))}';
  }

  void stopPlayer() {
    if (peek case Ran(:final player?)) player.pause();
  }

  @override
  void dispose() {
    if (peek case Ran(:final player?)) player.dispose();
    super.dispose();
  }
}

/// What the live model reached, in words: for the screen and for the screen reader.
(String, String) caseWords(Json r) {
  final cases = (r['cases'] as List).length;
  if (cases == 0) return ('It could not start.', '${r['failed'] ?? ''}');
  return (
    '${r['good']} of $cases good.',
    r['hidden'] == null
        ? 'The goal is ${r['goal']}. Read the ones that failed before you change anything.'
        : r['reached'] == true
            ? 'You reached the goal, and your code also works on questions you never saw.'
            : 'You reached the goal here, but not yet on the hidden questions.'
  );
}

/// One question to answer aloud.
enum Recall { asked, shown, saving, knew, missed }

class RecallStore extends Store<Recall> {
  RecallStore(this.app, {required this.lesson, required this.number, required this.q, required this.a, this.after}) : super(Recall.asked);
  final AppStore app;
  final String lesson, q, a;
  final int number;
  final Future<void> Function()? after;
  late final trouble = cell<String?>(null);

  final knewFocus = FocusNode(debugLabel: 'I knew it');

  void showAnswer() {
    set(Recall.shown);
    focusSoon(knewFocus);
  }

  @override
  void dispose() {
    knewFocus.dispose();
    super.dispose();
  }

  Future<void> save({required bool remembered}) async {
    set(Recall.saving);
    trouble.value = null;
    try {
      await app.api('reviews', {'lesson': lesson, 'question': number, 'remembered': remembered});
      set(remembered ? Recall.knew : Recall.missed);
      await after?.call();
    } catch (error) {
      if (peek == Recall.saving) showAnswer();
      trouble.value = plainText(error);
    }
  }
}

/// Hints and the answer, in the order in which they were asked for.
sealed class Help {
  const Help(this.text);
  final String text;
}

class Hint extends Help {
  const Hint(this.number, super.text);
  final int number;
}

class Answer extends Help {
  const Answer(super.text, {this.why});
  final String? why;
}

class HelpTrouble extends Help {
  const HelpTrouble(super.text, {required this.bad});
  final bool bad;
}

class HelpStore extends Store<List<Help>> {
  HelpStore(this.app, this.id) : super(const []);
  final AppStore app;
  final String id;
  late final asking = cell(false);

  int get hints => state.whereType<Hint>().length;
  bool get answered => state.any((h) => h is Answer);
  List<Help> get _calm => [for (final h in peek) if (h is! HelpTrouble) h];

  Future<void> hint() async {
    if (asking.peek) return;
    asking.value = true;
    try {
      final next = peek.whereType<Hint>().length + 1;
      final Json got = await app.api('lessons/$id/hints/$next');
      set([..._calm, Hint(next, got['hint'])]);
    } catch (error) {
      set([..._calm, HelpTrouble(plainText(error), bad: true)]);
    }
    asking.value = false;
  }

  Future<void> answer({bool real = false}) async {
    try {
      final Json got = await app.api('lessons/$id/${real ? 'real/' : ''}solution');
      set([..._calm, Answer('${got['solution']}'.trim(), why: real ? got['why'] : null)]);
    } catch (error) {
      set([..._calm, HelpTrouble(plainText(error), bad: false)]);
    }
  }
}

class RealPractice {
  RealPractice(Json j)
      : task = j['task'],
        starter = j['starter'],
        own = j['own'],
        code = j['code'];
  final String task, starter;
  final String? own, code;
  bool get hasOwn => own != null && own!.trim() != starter.trim();
}

/// One open lesson. Its state is the step that is shown.
class LessonStore extends Store<String> {
  LessonStore(this.app, this.lesson, this.ready) : super('');

  final AppStore app;
  final Lesson lesson;
  final SetCell<String> ready;
  final Map<String, BenchStore> _benches = {};

  late final chosen = cell<int?>(null);
  late final playing = cell<String?>(null);
  late final offline = cell<String?>(null);
  late final passedCode = cell(lesson.passedCode);
  late final score = cell(lesson.real);
  late final help = own(HelpStore(app, lesson.id));
  late final realHelp = own(HelpStore(app, lesson.id));
  late final example = own(CodeStore(lesson.runCode.trim()));
  late final practice = cell<RealPractice?>(null);
  late final practiceLocked = cell(false);
  late final practiceTrouble = cell<String?>(null);
  late final cards = [
    for (final (i, r) in lesson.recall.indexed) own(RecallStore(app, lesson: lesson.id, number: i, q: r.q, a: r.a, after: () async => _remembered())),
  ];

  late final run = _bench(BenchStore(this, part: 'run', original: lesson.runCode));
  late final broken = _bench(BenchStore(this, part: 'break', original: lesson.breakCode));
  late final build = _bench(BenchStore(this, part: 'build', original: lesson.starter, check: true));
  BenchStore? _real;
  BenchStore get real => _real ??= _bench(BenchStore(this, part: 'real', original: practice.peek!.starter, saved: practice.peek!.code, real: true));

  BenchStore _bench(BenchStore made) => _benches[made.part] = own(made);

  /// The code on the open step, for the tutor.
  String get codeNow => switch (peek) {
        'run' || 'break' || 'build' => _benches[peek]?.code.peek ?? '',
        'real' => _real?.code.peek ?? '',
        _ => '',
      };

  List<String> get steps => lesson.steps;

  /// True when the open practice began before the code of Build changed. It stays on the screen until the next step.
  bool _old = false;

  void _renewPractice() {
    _old = false;
    final old = _real;
    _real = null;
    _benches.remove('real');
    practice.value = null;
    practiceLocked.value = false;
    // It still stands on the screen until the next picture.
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.isDisposed ? null : old.dispose());
  }

  void showStep(String step) {
    if (_old) _renewPractice();
    if (!steps.contains(step)) step = 'read';
    if (step != peek) {
      playing.value = null;
      for (final b in _benches.values) {
        b.stopPlayer();
      }
    }
    if (step == 'real' && practice.peek == null) unawaited(_openPractice());
    if (step == 'read') ready.add('read');
    set(step);
  }

  Future<void> _openPractice() async {
    practiceTrouble.value = null;
    if (app.course.peek.find(lesson.id)?.passed != true) {
      practiceLocked.value = true;
      return;
    }
    practiceLocked.value = false;
    try {
      final got = RealPractice(await app.api('lessons/${lesson.id}/real'));
      if (!isDisposed) practice.value = got;
    } catch (error) {
      if (!isDisposed) practiceTrouble.value = plainText(error);
    }
  }

  void guess(int option) {
    if (chosen.peek != null) return;
    chosen.value = option;
    ready.add('guess');
  }

  final Map<String, ({GlobalKey place, FocusNode button})> _videos = {};
  ({GlobalKey place, FocusNode button}) videoCard(String id) => _videos[id] ??= (place: GlobalKey(), button: FocusNode(debugLabel: 'video $id'));

  void play(Video video) {
    if (!Browser.online) {
      offline.value = video.id;
      return;
    }
    offline.value = null;
    playing.value = video.id;
    bringNear(videoCard(video.id).place, centre: true);
  }

  void stopVideo() {
    final id = playing.peek;
    playing.value = null;
    if (id != null) focusSoon(videoCard(id).button);
  }

  @override
  void dispose() {
    for (final v in _videos.values) {
      v.button.dispose();
    }
    super.dispose();
  }

  void _remembered() {
    if (cards.every((c) => c.peek == Recall.knew || c.peek == Recall.missed)) ready.add('remember');
  }

  /// A result that came after the learner left this lesson: what was done still counts.
  Future<void> lateResult(String part, String action, Json result, String sent) async {
    if (part == 'run' || part == 'break') ready.add(part);
    if (part == 'real' && result['reached'] == true) ready.add('real');
    if (part == 'build' && action == 'check' && result['passed'] == true) {
      ready.add('build');
      final open = app.isDisposed ? null : app.lesson;
      if (open != null && open.lesson.id == lesson.id) open.passedCode.value = sent;
    }
    await _refresh();
  }

  /// What a result means for this lesson, and what to show under it.
  Future<Extra?> onResult(BenchStore bench, String action, Json result, String sent) async {
    switch (bench.part) {
      case 'run':
        ready.add('run');
        return Extra.change;
      case 'break':
        ready.add('break');
        return bench.code.peek.trim() == lesson.breakCode.trim() ? Extra.whyItBroke : null;
      case 'build':
        if (action != 'check') return null;
        final passed = result['passed'] == true;
        if (passed) {
          passedCode.value = sent;
          ready.add('build');
        }
        final known = app.course.peek.proved(lesson.stage), first = app.course.peek.find(lesson.id)?.passed != true;
        await _refresh();
        if (!passed || isDisposed) return null;
        // The code that passed is a new starting point for the real model.
        if (peek == 'real' && _real != null) {
          _old = true;
        } else {
          _renewPractice();
          if (peek == 'real') unawaited(_openPractice());
        }
        if (!known && app.course.peek.proved(lesson.stage) && app.isOpen(this)) app.party.value = lesson.stage;
        return first ? Extra.strip : null;
      default:
        final secret = result['hidden'];
        score.value = RealScore.better(score.peek!, good: result['good'], secret: secret?['good']);
        final reached = result['reached'] == true;
        if (reached) ready.add('real');
        await _refresh();
        return reached ? Extra.whatItShows : null;
    }
  }

  /// The result is worth showing also when the lists cannot be read again.
  Future<void> _refresh() async {
    try {
      await app.course.refresh();
    } catch (_) {}
  }
}
