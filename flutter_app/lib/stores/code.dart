import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_lucia/flutter_lucia.dart';

// Python's own shapes. A long text that is not closed yet runs to the end of the program.
const _over = r'(?![\s\S])';
const _texts = r'"""[\s\S]*?(?:"""|' + _over + r""")|'{3}[\s\S]*?(?:'{3}|""" + _over + r''')|"(?:\\[\s\S]|[^"\\\n])*(?:"|$)|'(?:\\[\s\S]|[^'\\\n])*(?:'|$)''';
final _python = RegExp(
  r'(?<comment>#[^\n]*)'
  '|(?<string>(?:\\b[rRbBuUfFtT]{1,2})?(?:$_texts))'
  r'|(?<number>\b(?:0[xX][\da-fA-F_]+|0[bB][01_]+|0[oO][0-7_]+|\d[\d_]*(?:\.[\d_]*)?(?:[eE][+-]?\d+)?j?)\b|\.\d[\d_]*)'
  r'|(?<meta>^[ \t]*@[\w.]+)'
  r'|(?<word>[^\W\d]\w*)'
  r'|(?<operator>[-+*/%=<>!&|^~:.,;()\[\]{}@]+)',
  multiLine: true,
  unicode: true,
);
const _keywords = {
  'and', 'as', 'assert', 'async', 'await', 'break', 'class', 'continue', 'def', 'del', 'elif', 'else', 'except', 'finally', 'for', 'from', //
  'global', 'if', 'import', 'in', 'is', 'lambda', 'nonlocal', 'not', 'or', 'pass', 'raise', 'return', 'try', 'while', 'with', 'yield',
};
const _purple = Color(0xFFB3A5FF), _mint = Color(0xFF8FF0DE), _amber = Color(0xFFFFC97A), _sky = Color(0xFF8EC8FF), _grey = Color(0xFF8495AB), _pale = Color(0xFFA9B8CB);

/// The colour of every part of a Python program. Parts that are left out keep the usual colour.
List<({int start, int end, Color colour, bool slant})> colourPython(String code) {
  final found = <({int start, int end, Color colour, bool slant})>[];
  String? before;
  for (final m in _python.allMatches(code)) {
    Color? colour;
    var slant = false;
    if (m.namedGroup('comment') != null) {
      colour = _grey;
      slant = true;
    } else if (m.namedGroup('string') != null) {
      colour = _mint;
    } else if (m.namedGroup('number') != null) {
      colour = _amber;
    } else if (m.namedGroup('meta') != null) {
      colour = _purple;
    } else if (m.namedGroup('operator') != null) {
      colour = _pale;
    } else {
      final word = m[0]!;
      final after = code.substring(m.end).trimLeftSpaces();
      colour = switch (word) {
        'True' || 'False' || 'None' => _amber,
        _ when _keywords.contains(word) => _purple,
        'match' || 'case' when RegExp(r'(^|\n)[ \t]*$').hasMatch(code.substring(0, m.start)) && !after.startsWith(RegExp(r'[=.,)(]')) => _purple,
        _ when before == 'class' => _amber,
        _ when after.startsWith('(') => _sky,
        _ => null,
      };
      before = word;
      if (colour == null) continue;
    }
    found.add((start: m.start, end: m.end, colour: colour, slant: slant));
  }
  return found;
}

extension on String {
  String trimLeftSpaces() {
    var i = 0;
    while (i < length && (this[i] == ' ' || this[i] == '\t')) {
      i++;
    }
    return i < length ? substring(i, i + 1) : '';
  }
}

/// The text of one code box: it colours Python and marks the line that failed.
class CodeController extends TextEditingController {
  // Without a place for the cursor, undo would not know the first text.
  CodeController({String text = ''}) : super.fromValue(TextEditingValue(text: text, selection: const TextSelection.collapsed(offset: 0))) {
    _last = text;
    addListener(_watchText);
  }

  late String _last;
  int? _wrong;
  void Function(String text)? onText;

  int? get wrongLine => _wrong;
  void markError(int? line) {
    _wrong = line != null && line <= '\n'.allMatches(text).length + 1 ? line : null;
    notifyListeners();
  }

  void _watchText() {
    if (text == _last) return;
    _last = text;
    _wrong = null;
    onText?.call(text);
  }

  String? _coloured;
  List<({int start, int end, Color colour, bool slant})> _parts = const [];

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (_coloured != text) {
      _coloured = text;
      _parts = colourPython(text);
    }
    final children = <TextSpan>[];
    var at = 0;
    for (final p in _parts) {
      if (p.start > at) children.add(TextSpan(text: text.substring(at, p.start)));
      children.add(TextSpan(text: text.substring(p.start, p.end), style: TextStyle(color: p.colour, fontStyle: p.slant ? FontStyle.italic : null)));
      at = p.end;
    }
    if (at < text.length) children.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: style, children: children);
  }

  /// The bracket beside the cursor and its partner.
  List<int> get brackets {
    final at = selection.isCollapsed ? selection.baseOffset : -1;
    if (at < 0) return const [];
    const open = '([{', close = ')]}';
    for (final i in [at - 1, at]) {
      if (i < 0 || i >= text.length) continue;
      final o = open.indexOf(text[i]), c = close.indexOf(text[i]);
      if (o < 0 && c < 0) continue;
      final step = o >= 0 ? 1 : -1, mine = text[i], other = o >= 0 ? close[o] : open[c];
      var deep = 0;
      for (var j = i; j >= 0 && j < text.length; j += step) {
        if (text[j] == mine) deep++;
        if (text[j] == other && --deep == 0) return [i, j];
      }
      return const [];
    }
    return const [];
  }
}

int _lineStart(String text, int at) => at == 0 ? 0 : text.lastIndexOf('\n', at - 1) + 1;
int _lineEnd(String text, int at) {
  final end = text.indexOf('\n', at);
  return end < 0 ? text.length : end;
}

int _indent(String line) => line.length - line.trimLeft().length;

/// Changes every line of the selection.
TextEditingValue _eachLine(TextEditingValue value, String Function(String line) change) {
  final s = value.selection, from = _lineStart(value.text, s.start);
  final to = _lineEnd(value.text, s.end > s.start && value.text[s.end - 1] == '\n' ? s.end - 1 : s.end);
  final lines = value.text.substring(from, to).split('\n'), done = [for (final l in lines) change(l)];
  final text = value.text.replaceRange(from, to, done.join('\n'));
  final first = done.first.length - lines.first.length, all = text.length - value.text.length;
  final start = (s.start + first).clamp(from, text.length), end = (s.end + all).clamp(start, text.length);
  return TextEditingValue(text: text, selection: TextSelection(baseOffset: start, extentOffset: end));
}

/// The keys of the code box. Each returns null when the key should do its usual work.
abstract final class CodeKeys {
  static TextEditingValue tab(TextEditingValue v) {
    if (!v.selection.isCollapsed) return _eachLine(v, (l) => l.isEmpty ? l : '    $l');
    final at = v.selection.start, add = 4 - (at - _lineStart(v.text, at)) % 4;
    return TextEditingValue(text: v.text.replaceRange(at, at, ' ' * add), selection: TextSelection.collapsed(offset: at + add));
  }

  static TextEditingValue shiftTab(TextEditingValue v) => _eachLine(v, (l) => l.substring(_indent(l).clamp(0, 4)));

  static TextEditingValue? backspace(TextEditingValue v) {
    final at = v.selection.start;
    if (!v.selection.isCollapsed || at < 2) return null;
    final from = _lineStart(v.text, at), before = v.text.substring(from, at);
    if (before.length < 2 || before.trim().isNotEmpty || before.contains('\t')) return null;
    final less = before.length % 4 == 0 ? 4 : before.length % 4;
    return TextEditingValue(text: v.text.replaceRange(at - less, at, ''), selection: TextSelection.collapsed(offset: at - less));
  }

  static TextEditingValue comment(TextEditingValue v) {
    final s = v.selection, picked = v.text.substring(_lineStart(v.text, s.start), _lineEnd(v.text, s.end)).split('\n').where((l) => l.trim().isNotEmpty);
    if (picked.isEmpty) return v;
    final off = picked.every((l) => l.trimLeft().startsWith('#'));
    return _eachLine(v, (l) {
      if (l.trim().isEmpty) return l;
      final i = _indent(l);
      return off ? l.replaceFirst(RegExp('# ?'), '', i) : '${l.substring(0, i)}# ${l.substring(i)}';
    });
  }

  static TextEditingValue? move(TextEditingValue v, {required bool up}) {
    final s = v.selection, from = _lineStart(v.text, s.start), to = _lineEnd(v.text, s.end);
    if (up ? from == 0 : to == v.text.length) return null;
    final block = v.text.substring(from, to);
    final a = up ? _lineStart(v.text, from - 1) : from, b = up ? to : _lineEnd(v.text, to + 1);
    final other = up ? v.text.substring(a, from - 1) : v.text.substring(to + 1, b);
    final by = up ? -(other.length + 1) : other.length + 1;
    return TextEditingValue(
      text: v.text.replaceRange(a, b, up ? '$block\n$other' : '$other\n$block'),
      selection: TextSelection(baseOffset: s.baseOffset + by, extentOffset: s.extentOffset + by),
    );
  }
}

/// Gives a new line the right indent, and pulls `else:` and its like back.
class PythonIndent extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final at = newValue.selection.baseOffset;
    if (!newValue.selection.isCollapsed || at < 1 || newValue.composing.isValid && !newValue.composing.isCollapsed) return newValue;
    final typed = newValue.text.length - (oldValue.text.length - (oldValue.selection.end - oldValue.selection.start).abs());
    if (typed != 1) return newValue;
    final from = _lineStart(newValue.text, at);
    if (newValue.text[at - 1] == '\n') {
      final before = newValue.text.substring(_lineStart(newValue.text, at - 1), at - 1), bare = before.replaceFirst(RegExp(r'\s+#.*$'), '').trimRight();
      final more = bare.endsWith(':') || bare.endsWith('(') || bare.endsWith('[') || bare.endsWith('{') ? 4 : 0;
      final add = ' ' * (_indent(before.trim().isEmpty ? '$before.' : before) + more);
      return TextEditingValue(text: newValue.text.replaceRange(at, at, add), selection: TextSelection.collapsed(offset: at + add.length));
    }
    final line = newValue.text.substring(from, at), mine = _indent(line);
    if (mine > 0 && at == _lineEnd(newValue.text, at) && RegExp(r'^\s*(else:|elif |except[ :]|finally:)$').hasMatch(line)) {
      final word = line.trimLeft();
      final partner = word.startsWith('e') && !word.startsWith('except') ? RegExp(r'^\s*(if|elif|for|while|try|except)\b') : RegExp(r'^\s*(try|except)\b');
      for (final l in newValue.text.substring(0, from).split('\n').reversed.skip(1)) {
        if (l.trim().isEmpty) continue;
        if (_indent(l) == mine && partner.hasMatch(l)) return newValue; // it stands right already
        if (_indent(l) < mine) {
          if (!partner.hasMatch(l)) return newValue;
          final less = mine - _indent(l);
          return TextEditingValue(text: newValue.text.replaceRange(from, from + less, ''), selection: TextSelection.collapsed(offset: at - less));
        }
      }
    }
    return newValue;
  }
}

/// One code box. Its state is the text.
class CodeStore extends Store<String> {
  CodeStore(super.text, {this.onEdit}) {
    controller = CodeController(text: peek)
      ..onText = (text) {
        set(text);
        onEdit?.call(text);
      }
      ..addListener(_remember);
    _seen = controller.value;
  }

  final void Function(String text)? onEdit;
  late final CodeController controller;
  late final focus = FocusNode(debugLabel: 'code');
  final place = GlobalKey();
  bool _leaving = false;

  // Undo lives here and not in the text field, so it is still there after a look at another step.
  final List<TextEditingValue> _past = [], _future = [];
  late TextEditingValue _seen;
  final _pause = Stopwatch();

  void _remember() {
    final now = controller.value;
    if (now.text != _seen.text) {
      // Letters typed without a pause are undone together.
      if (_past.isEmpty || !_pause.isRunning || _pause.elapsedMilliseconds > 500) _past.add(_seen);
      if (_past.length > 300) _past.removeAt(0);
      _future.clear();
      _pause
        ..reset()
        ..start();
    }
    _seen = now;
  }

  void _travel(List<TextEditingValue> from, List<TextEditingValue> to) {
    if (from.isEmpty) return;
    to.add(controller.value);
    _seen = from.removeLast();
    controller.value = _seen;
    _pause.stop();
  }

  void undo() => _travel(_past, _future);
  void redo() => _travel(_future, _past);

  /// A change that is undone by itself.
  void _change(TextEditingValue next) {
    _pause.stop();
    controller.value = next;
    _pause.stop();
  }

  void replace(String text) => _change(TextEditingValue(text: text, selection: const TextSelection.collapsed(offset: 0)));

  /// Tab adds spaces. After Esc it leaves the box, so nobody is caught in it.
  KeyEventResult onKey(KeyEvent event, VoidCallback? onRun) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance, key = event.logicalKey, strong = keys.isMetaPressed || keys.isControlPressed, v = controller.value;
    if (key == LogicalKeyboardKey.escape) {
      _leaving = true;
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) && strong) {
      onRun?.call();
      return onRun == null ? KeyEventResult.ignored : KeyEventResult.handled;
    }
    if (!v.selection.isValid || v.composing.isValid && !v.composing.isCollapsed) return KeyEventResult.ignored;
    TextEditingValue? changed;
    if (key == LogicalKeyboardKey.tab && !strong && !keys.isAltPressed) {
      if (_leaving) {
        _leaving = false;
        return KeyEventResult.ignored;
      }
      changed = keys.isShiftPressed ? CodeKeys.shiftTab(v) : CodeKeys.tab(v);
    } else if (key == LogicalKeyboardKey.backspace && !strong && !keys.isAltPressed) {
      changed = CodeKeys.backspace(v);
    } else if (key == LogicalKeyboardKey.slash && strong) {
      changed = CodeKeys.comment(v);
    } else if (keys.isAltPressed && !strong && !keys.isShiftPressed && (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown)) {
      changed = CodeKeys.move(v, up: key == LogicalKeyboardKey.arrowUp);
    }
    if (key != LogicalKeyboardKey.shiftLeft && key != LogicalKeyboardKey.shiftRight) _leaving = false;
    if (changed == null) return KeyEventResult.ignored;
    _change(changed);
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    controller.dispose();
    focus.dispose();
    super.dispose();
  }
}
