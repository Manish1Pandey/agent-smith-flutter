import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_lucia/flutter_lucia.dart';

import '../api.dart';
import '../platform.dart';
import 'app.dart';
import 'lesson.dart';

const quickQuestions = {
  'read': ['Explain this in simpler words', 'Give me another example'],
  'guess': ['What should I look at first?'],
  'run': ['What does each line do?', 'What can I change here?'],
  'break': ['What does this error mean?', 'Which line should I look at?'],
  'build': ['Why does my code not work?', 'Explain the task in other words', 'What is my next step?'],
  'real': ['Why does the model answer like this?', 'What should I improve first?'],
  'remember': ['Explain this lesson in short'],
};

sealed class Said {
  const Said();
}

class Asked extends Said {
  const Asked(this.text);
  final String text;
}

class Replied extends Said {
  const Replied(this.text);
  final String text;
}

class NoReply extends Said {
  const NoReply(this.text);
  final String text;
}

/// A question that is ready for the forum. What the learner types in it stays.
class ForPeople extends Said {
  ForPeople(String text) : field = TextEditingController(text: text);
  final TextEditingController field;
  final focus = FocusNode(debugLabel: 'forum');
  final copy = Cell('Copy');

  Future<void> take() async {
    focus.requestFocus();
    field.selection = TextSelection(baseOffset: 0, extentOffset: field.text.length);
    copy.value = await Browser.copy(field.text) ? 'Copied' : 'Press ⌘C to copy';
  }
}

/// The tutor beside a lesson. Its state is what was said, lesson by lesson.
class TutorStore extends Store<Map<String, List<Said>>> {
  TutorStore(this.app) : super(const {});

  final AppStore app;
  late final open = cell(false);

  /// The lesson whose question the tutor is answering.
  late final waiting = cell<({String id, String title})?>(null);
  late final question = own(TextCell());
  final log = ScrollController();
  final opener = FocusNode(debugLabel: 'Ask the tutor');
  String _studied = '';

  LessonStore? get _lesson => app.lesson;
  List<Said> talk(String id) => state[id] ?? const [];
  void _say(String id, List<Said> all) {
    set({...peek, id: all});
    moved();
  }

  /// The newest words are always in view.
  void moved() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (log.hasClients) log.jumpTo(log.position.maxScrollExtent);
      });

  void toggle() => show(!open.peek);
  void show(bool on) {
    open.value = on;
    if (!on) return opener.requestFocus();
    moved();
    WidgetsBinding.instance.addPostFrameCallback((_) => question.focusNode.requestFocus());
    prepare();
  }

  void leave() => open.value = false;

  /// Lets the tutor study the code before the question comes. When this fails, the question itself still works.
  void prepare() {
    final at = _lesson;
    if (at == null || waiting.peek != null) return; // the next lesson is still loading, or the tutor is busy
    final id = at.lesson.id, step = at.peek, code = at.codeNow, mark = [id, step, code].join('\n');
    if (mark == _studied) return;
    _studied = mark;
    unawaited(app.api('lessons/$id/tutor/ready', {'step': step, 'code': code}).then<void>((_) {}, onError: (_) => _studied = ''));
  }

  Future<void> ask(String asked) async {
    final at = _lesson, text = asked.trim();
    if (at == null || waiting.peek != null || text.isEmpty) return;
    final id = at.lesson.id, said = peek[id] ?? const <Said>[];
    final before = [
      for (final m in said)
        if (m case Asked(:final text)) {'who': 'human', 'text': _short(text)} else if (m case Replied(:final text)) {'who': 'ai', 'text': _short(text)},
    ];
    question.clear();
    waiting.value = (id: id, title: at.lesson.title);
    _say(id, [...said, Asked(text)]);
    final sent = <String, dynamic>{'text': text, 'step': at.peek, 'code': at.codeNow, 'before': before.skip((before.length - 6).clamp(0, before.length)).toList()};
    try {
      final Json first = await app.api('lessons/$id/tutor', sent);
      final reply = Replied(first['answer']);
      _say(id, [...peek[id]!, reply]);
      if (first['more'] == true) {
        // What is certain stands there already, and the whole answer takes its place.
        String whole;
        try {
          whole = (await app.api('lessons/$id/tutor', {...sent, 'rest': true}))['answer'];
        } catch (_) {
          whole = first['otherwise'];
        }
        _say(id, [for (final m in peek[id]!) identical(m, reply) ? Replied(whole) : m]);
      }
    } catch (error) {
      _say(id, [...peek[id]!, NoReply(plainText(error))]);
    }
    waiting.value = null;
    moved();
  }

  static String _short(String text) => text.length > 6000 ? text.substring(0, 6000) : text;

  void toPerson() {
    final at = _lesson;
    if (at == null) return;
    final id = at.lesson.id, said = peek[id] ?? const <Said>[], code = at.codeNow.trim();
    final last = said.whereType<Asked>().lastOrNull?.text ?? '(write your question here)';
    _say(id, [
      ...said,
      ForPeople('I am learning with a course and I am stuck.\n\nLesson: ${at.lesson.title}\nMy question: $last\n'
          '${code.isEmpty ? '' : '\nMy code:\n```python\n$code\n```\n'}\nWhat I expected:\nWhat happened instead:\n'),
    ]);
  }

  KeyEventResult onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if ((event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter) && !HardwareKeyboard.instance.isShiftPressed) {
      final composing = question.controller.value.composing;
      if (composing.isValid && !composing.isCollapsed) return KeyEventResult.ignored;
      unawaited(ask(question.peek));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    log.dispose();
    opener.dispose();
    super.dispose();
  }
}
