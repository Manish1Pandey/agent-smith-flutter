import 'dart:convert';
import 'dart:io';

import 'package:agentmaster/api.dart';
import 'package:agentmaster/main.dart';
import 'package:agentmaster/platform_native.dart';
import 'package:agentmaster/stores/app.dart';
import 'package:agentmaster/stores/lesson.dart';
import 'package:agentmaster/stores/player.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucia_net/testing.dart';

/// Answers that the real server gave.
final Json answers = jsonDecode(File('test/data/answers.json').readAsStringSync());

class Course {
  Course({Map<String, Object? Function(FakeRequest)> also = const {}, Set<String> notPassed = const {}}) {
    fake.on('*', '/api/**', (r) {
      final key = '${r.method} ${r.url.path.substring(5)}';
      if (also[key] case final make?) {
        final made = make(r);
        return made is FakeResponse ? made : FakeResponse.json(made);
      }
      if (!answers.containsKey(key)) return FakeResponse.json({'detail': 'No answer for $key'}, status: 404);
      var got = jsonDecode(jsonEncode(answers[key]));
      if (key == 'GET lessons') {
        for (final l in got['lessons']) {
          if (notPassed.contains(l['id'])) l['passed'] = false;
        }
      }
      return FakeResponse.json(got);
    });
  }
  final fake = FakeTransport();
  late final app = AppStore(Api('http://course.test', transport: fake));

  Future<void> open(WidgetTester t, String hash) async {
    t.view
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Browser.hash = hash;
    app.start();
    await t.pumpWidget(CourseApp(app));
    await t.pumpAndSettle();
  }

  LessonStore get lesson => app.lesson!;
  List<Json> sent(String path) => [for (final r in fake.requests) if (r.url.path == '/api/$path' && r.method == 'POST') r.json as Json];
}

Finder button(String name) => find.bySemanticsLabel(RegExp('^${RegExp.escape(name)}'));
bool keyboardOn(FocusNode node) => node.hasPrimaryFocus;

void main() {
  setUp(() {
    Browser.stored.clear();
    Browser.hash = '';
    Browser.online = true;
  });

  testWidgets('the map opens, and a lesson opens from the address', (t) async {
    final c = Course();
    await c.open(t, '');
    expect(find.text('Python from zero'), findsOneWidget);
    Browser.hash = 's0-01/run';
    await t.pumpAndSettle();
    expect(c.lesson.lesson.id, 's0-01');
    expect(c.lesson.peek, 'run');
    expect(find.text('Run it, then change it'), findsOneWidget);
  });

  testWidgets('a draft is kept, sent, and dropped only when the server has it', (t) async {
    final c = Course(also: {
      'POST lessons/s0-01/check': (_) => {'passed': false, 'failed': 'total is 40.', 'output': ''},
    });
    await c.open(t, 's0-01/build');
    final bench = c.lesson.build;
    bench.code.controller.value = const TextEditingValue(text: 'x = 1', selection: TextSelection.collapsed(offset: 5));
    expect(Browser.stored.values, contains('x = 1'));
    await bench.go('check');
    await t.pumpAndSettle();
    expect(c.sent('lessons/s0-01/check').single['code'], 'x = 1');
    expect(Browser.stored.values, isNot(contains('x = 1')));
    expect(bench.spoken.value, 'Not yet. total is 40.');
  });

  testWidgets('a fault marks its line and is explained', (t) async {
    final c = Course();
    await c.open(t, 's0-01/run');
    await c.lesson.run.go('run');
    await t.pumpAndSettle();
    expect(c.lesson.run.code.controller.wrongLine, 1);
    expect(find.textContaining('Line 1 stopped the program.', findRichText: true), findsWidgets);
  });

  testWidgets('when the server is not there, the page says how to start it', (t) async {
    final c = Course(also: {'POST lessons/s0-01/run': (_) => FakeResponse.offline()});
    await c.open(t, 's0-01/run');
    await c.lesson.run.go('run');
    await t.pumpAndSettle();
    expect(find.textContaining('AgentMaster is not running', findRichText: true), findsWidgets);
  });

  testWidgets('a check that ends after the learner left still ticks the step', (t) async {
    final c = Course(notPassed: {'s0-01'}, also: {
      'GET lessons/s0-01': (_) => {...answers['GET lessons/s0-01'] as Json, 'mine': {...(answers['GET lessons/s0-01'] as Json)['mine'] as Json, 'passed': false}},
      'POST lessons/s0-01/check': (_) => {'passed': true, 'output': ''},
    });
    await c.open(t, 's0-01/build');
    final lesson = c.lesson;
    expect(lesson.ready.contains('build'), isFalse);
    final going = lesson.build.go('check');
    Browser.hash = 's0-13';
    await t.pump();
    await t.pump();
    await going;
    await t.pumpAndSettle();
    expect(lesson.ready.contains('build'), isTrue);
  });

  testWidgets('the real practice does not go blank when Build passes meanwhile', (t) async {
    final c = Course(also: {'POST lessons/s2-03/check': (_) => {'passed': true, 'output': ''}});
    await c.open(t, 's2-03/build');
    final lesson = c.lesson;
    lesson.showStep('real');
    await t.pumpAndSettle();
    expect(find.text('Now with the real model'), findsOneWidget);
    await lesson.build.go('check');
    await t.pumpAndSettle();
    expect(find.text('Now with the real model'), findsOneWidget);
    expect(button('Try the real model'), findsWidgets);
    lesson.showStep('read');
    await t.pumpAndSettle();
    lesson.showStep('real');
    await t.pumpAndSettle();
    expect(button('Try the real model'), findsWidgets);
    expect(c.fake.requests.where((r) => r.url.path.endsWith('s2-03/real')).length, 2, reason: 'the practice is read again');
  });

  testWidgets('undo is still there after a look at another step', (t) async {
    final c = Course();
    await c.open(t, 's0-01/run');
    final code = c.lesson.run.code, first = code.peek;
    code.controller.value = const TextEditingValue(text: 'mine', selection: TextSelection.collapsed(offset: 4));
    c.lesson.run.startOver();
    expect(code.peek, first);
    c.lesson.showStep('read');
    await t.pumpAndSettle();
    c.lesson.showStep('run');
    await t.pumpAndSettle();
    code.undo();
    expect(code.peek, 'mine');
    code.undo();
    expect(code.peek, first);
    code.redo();
    expect(code.peek, 'mine');
    await t.pumpAndSettle();
  });

  testWidgets('review with Enter only: the keyboard goes along', (t) async {
    final c = Course(also: {'POST reviews': (_) => {'ok': true}});
    await c.open(t, 's0-01/remember');
    final card = c.lesson.cards.first;
    card.showAnswer();
    await t.pumpAndSettle();
    expect(keyboardOn(card.knewFocus), isTrue);
    await card.save(remembered: true);
    await t.pumpAndSettle();
    expect(card.peek, Recall.knew);
    expect(c.sent('reviews').single, {'lesson': 's0-01', 'question': 0, 'remembered': true});
  });

  testWidgets('a stage that is proved for the first time gets its party, and Esc closes it', (t) async {
    var passed = false;
    final c = Course(also: {
      'GET lessons': (_) {
        final all = jsonDecode(jsonEncode(answers['GET lessons']));
        for (final l in all['lessons']) {
          if (l['id'] == 's0-13') l['passed'] = passed;
        }
        return all;
      },
      'POST lessons/s0-13/check': (_) {
        passed = true;
        return {'passed': true, 'output': ''};
      },
    });
    await c.open(t, 's0-13/build');
    c.lesson.build.code.focus.requestFocus();
    await t.pump();
    await c.lesson.build.go('check');
    await t.pumpAndSettle();
    expect(c.app.party.value, 0);
    expect(find.text('You passed Python from zero.'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(c.app.party.value, isNull);
    expect(keyboardOn(c.lesson.build.code.focus), isTrue, reason: 'the keyboard is given back');
  });

  testWidgets('the graph plays, and its keys work', (t) async {
    final c = Course();
    await c.open(t, 's3-01/run');
    await c.lesson.run.go('run');
    await t.pumpAndSettle();
    final player = (c.lesson.run.peek as Ran).player!;
    expect(find.text('Your graph'), findsOneWidget);
    expect(player.place, 'step 1 of ${player.now.total}');
    player.jump(player.list.length - 1);
    await t.pumpAndSettle();
    expect(player.place, isNot('step 1 of ${player.now.total}'));
  });

  test('the player shows the moments in order and stops at the end', () {
    final Json run = answers['POST lessons/s3-01/run'];
    final player = PlayerStore(run['graph'], run['steps'], run['runs']);
    final seen = <String>[];
    for (var i = 0; i < player.list.length; i++) {
      player.jump(i);
      seen.add(player.spoken);
    }
    player.ahead();
    expect(player.peek, player.list.length - 1);
    expect(seen.toSet().length, player.list.length);
    player.dispose();
  });

  testWidgets('a video plays in the page, and without internet it says so', (t) async {
    final c = Course();
    await c.open(t, 's3-01/read');
    final video = c.lesson.lesson.videos!.first;
    c.lesson.play(video);
    await t.pumpAndSettle();
    expect(find.byKey(ValueKey('video ${video.id}')), findsOneWidget);
    c.lesson.stopVideo();
    await t.pumpAndSettle();
    expect(keyboardOn(c.lesson.videoCard(video.id).button), isTrue);
    Browser.online = false;
    c.lesson.play(video);
    await t.pumpAndSettle();
    expect(find.textContaining('A video needs the internet'), findsOneWidget);
  });

  testWidgets('the skill check: start, say how sure, hand in, finish', (t) async {
    final Json proof = jsonDecode(jsonEncode(answers['GET proof']));
    final tasks = [for (final (i, s) in ((proof['checks'] as List)[1]['skills'] as List).indexed) {'id': 'k$i', 'name': s['name'], 'task': 'Do it.', 'starter': 'a = $i\n', 'done': false}];
    var on = false;
    Json now() => {...proof, 'checks': [for (final k in proof['checks']) {...k as Json, 'finished': null, 'closed': k['kind'] == 'later' ? 'Later.' : null, 'open': on && k['kind'] == 'before'}], 'tasks': on ? tasks : []};
    final c = Course(also: {
      'GET proof': (_) => now(),
      'POST proof/start/before': (_) {
        on = true;
        return {'ok': true};
      },
      'POST proof/answer': (_) => {'ok': true},
      'POST proof/finish': (_) {
        on = false;
        return {'ok': true};
      },
    });
    await c.open(t, 'check');
    final check = (c.app.peek as CheckPage).store;
    await check.start('before');
    await t.pumpAndSettle();
    expect(find.text(tasks[0]['name']! as String), findsOneWidget);
    await check.sheet.peek!.handIn(skipped: false);
    await t.pumpAndSettle();
    expect(find.textContaining('Say first how sure you are.', findRichText: true), findsOneWidget);
    check.sheet.peek!.choices.first.requestFocus();
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(check.sheet.peek!.sure.peek, 2);
    await check.sheet.peek!.handIn(skipped: false);
    await t.pumpAndSettle();
    expect(c.sent('proof/answer').single['skill'], 'k0');
    expect(c.sent('proof/answer').single['sure'], 2);
    expect(check.at.peek, 1);
    expect(keyboardOn(c.app.stepHeading), isTrue);
    await check.finish();
    expect(check.sure.peek, isTrue, reason: 'it asks once more while tasks are open');
    await check.finish();
    await t.pumpAndSettle();
    expect(find.text('What can you do without help?'), findsOneWidget);
    check.stop();
  });

  testWidgets('the lesson chip opens the drawer, and the first stop of the keyboard skips the bar', (t) async {
    final c = Course();
    await c.open(t, 's3-01/read');
    await t.tapAt(t.getCenter(find.text('LangGraph, lesson 1 of 20')));
    await t.pumpAndSettle();
    expect(c.app.drawer.value, isTrue);
    c.app.drawer.value = false;
    await t.pumpAndSettle();
    c.app.skip.requestFocus();
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(keyboardOn(c.app.heading), isTrue);
  });

  testWidgets('the open lesson is in view in the drawer', (t) async {
    final c = Course();
    await c.open(t, 's3-01/read');
    t.view.physicalSize = const Size(1100, 500);
    c.app.drawer.value = true;
    await t.pumpAndSettle();
    expect(find.text('LangGraph'), findsWidgets);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(c.app.drawer.value, isFalse);
  });

  testWidgets('the models page shows what is on this computer', (t) async {
    final c = Course();
    await c.open(t, 'models');
    expect(find.text('A model for each job'), findsOneWidget);
    expect(find.textContaining('qwen3:8b', findRichText: true), findsWidgets);
  });

  test('no part of the page keeps its state outside Lucia', () {
    final found = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (RegExp(r'\bsetState\s*\(|extends (State<|StatefulWidget)').hasMatch(f.readAsStringSync())) f.path,
    ];
    expect(found, isEmpty);
  });
}
