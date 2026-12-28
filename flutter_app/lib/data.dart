/// The shapes of what the server sends.
library;

import 'api.dart';

class RealScore {
  RealScore(Json j)
      : goal = j['goal'],
        cases = j['cases'],
        best = j['best'],
        hidden = j['hidden'],
        hiddenGoal = j['hidden_goal'],
        hiddenCases = j['hidden_cases'],
        done = j['done'];
  RealScore.better(RealScore old, {required int good, int? secret})
      : goal = old.goal,
        cases = old.cases,
        best = _most(old.best, good),
        hidden = secret == null ? old.hidden : _most(old.hidden, secret),
        hiddenGoal = old.hiddenGoal,
        hiddenCases = old.hiddenCases,
        done = old.done;
  static int _most(int? a, int b) => (a ?? 0) > b ? a! : b;

  final int goal, cases, hiddenGoal, hiddenCases;
  final int? best, hidden;
  final bool done;
}

/// One lesson in the lists.
class Entry {
  Entry(Json j)
      : id = j['id'],
        stage = j['stage'],
        title = j['title'],
        gate = j['gate'],
        open = j['open'],
        passed = j['passed'],
        real = j['real'] == null ? null : RealScore(j['real']);

  final String id, title;
  final int stage;
  final bool gate, open, passed;
  final RealScore? real;
  String get name => gate ? 'Project: $title' : title;
}

class Course {
  const Course({this.stages = const [], this.lessons = const [], this.book = ''});
  Course.from(Json j)
      : stages = List<String>.from(j['stages']),
        lessons = [for (final l in j['lessons']) Entry(l)],
        book = '${j['book']}';

  final List<String> stages;
  final List<Entry> lessons;
  final String book;

  List<Entry> of(int stage) => [for (final l in lessons) if (l.stage == stage) l];
  Entry? find(String id) => lessons.where((l) => l.id == id).firstOrNull;

  /// A passed project proves its stage, so nobody is sent back there.
  bool proved(int stage) => of(stage).where((l) => l.gate).every((l) => l.passed);

  /// The next useful lesson.
  Entry? get next {
    bool waits(Entry l) => l.open && !l.passed;
    final stage = [for (var s = 0; s < stages.length; s++) s].where((s) => !proved(s)).firstOrNull;
    return (stage == null ? null : of(stage).where(waits).firstOrNull) ?? lessons.where(waits).firstOrNull;
  }
}

class Video {
  Video(Json j)
      : id = j['id'],
        title = j['title'],
        channel = j['channel'],
        language = j['language'],
        uploaded = j['uploaded'],
        why = j['why'],
        warning = j['warning'],
        seconds = j['seconds'],
        start = j['start'];
  final String id, title, channel, language, uploaded, why, warning;
  final int seconds, start;

  static String clock(int s) {
    String two(int n) => '$n'.padLeft(2, '0');
    return s >= 3600 ? '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}' : '${s ~/ 60}:${two(s % 60)}';
  }

  String get about => [
        channel,
        if (language != 'English') language,
        uploaded.substring(0, 4),
        start > 0 ? 'starts at ${clock(start)} of ${clock(seconds)}' : clock(seconds),
      ].join(' · ');
}

const _names = {'read': 'Read', 'guess': 'Guess', 'run': 'Run', 'break': 'Break', 'build': 'Build', 'real': 'Real', 'remember': 'Remember'};
String stepName(String step) => _names[step]!;

/// One whole lesson.
class Lesson {
  Lesson(Json j)
      : id = j['id'],
        title = j['title'],
        needs = j['needs'],
        problem = j['problem'],
        explain = j['explain'],
        change = j['change'],
        stage = j['stage'],
        gate = j['gate'] == true,
        picture = List<String>.from(j['picture']),
        plainPicture = j['picture_kind'] == 'list',
        question = j['predict']['question'],
        why = j['predict']['why'],
        options = [for (final o in j['predict']['options']) '$o'],
        answer = j['predict']['answer'],
        runCode = j['run']['code'],
        breakCode = j['break']['code'],
        breakWhy = j['break']['why'],
        task = j['exercise']['task'],
        starter = j['exercise']['starter'],
        recall = [for (final r in j['recall']) (q: '${r['q']}', a: '${r['a']}')],
        models = j['models'] == null ? null : List<String>.from(j['models']),
        videos = j['videos'] == null ? null : [for (final v in j['videos']) Video(v)],
        videosChecked = '${j['videos_checked']}',
        passed = j['mine']['passed'],
        myCode = j['mine']['code'],
        passedCode = j['mine']['passed_code'],
        real = j['real'] == null ? null : RealScore(j['real']);

  final String id, title, needs, problem, explain, change, question, why, runCode, breakCode, breakWhy, task, starter, videosChecked;
  final int stage, answer;
  final bool gate, passed, plainPicture;
  final List<String> picture, options;
  final List<({String q, String a})> recall;
  final List<String>? models;
  final List<Video>? videos;
  final String? myCode, passedCode;
  final RealScore? real;

  /// Some lessons have one more step, where the live model gets the learner's code.
  List<String> get steps => ['read', 'guess', 'run', 'break', 'build', if (real != null) 'real', 'remember'];
}
