import 'package:agentmaster/stores/code.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue at(String text) {
  final i = text.indexOf('|'), j = text.lastIndexOf('|');
  final clean = text.replaceAll('|', '');
  return TextEditingValue(text: clean, selection: TextSelection(baseOffset: i, extentOffset: i == j ? i : j - 1));
}

String show(TextEditingValue v) {
  final s = v.selection;
  return s.isCollapsed ? v.text.replaceRange(s.start, s.start, '|') : '${v.text.substring(0, s.start)}|${v.text.substring(s.start, s.end)}|${v.text.substring(s.end)}';
}

String type(String before, String letters) {
  var v = at(before);
  final indent = PythonIndent();
  for (final c in letters.split('')) {
    final next = TextEditingValue(text: v.text.replaceRange(v.selection.start, v.selection.end, c), selection: TextSelection.collapsed(offset: v.selection.start + 1));
    v = indent.formatEditUpdate(v, next);
  }
  return show(v);
}

List<String> parts(String code) => [for (final p in colourPython(code)) code.substring(p.start, p.end)];

void main() {
  test('Tab and Shift-Tab', () {
    expect(show(CodeKeys.tab(at('x|'))), 'x   |');
    expect(show(CodeKeys.tab(at('|x'))), '    |x');
    expect(show(CodeKeys.tab(at('|a\n\nb|'))), '    |a\n\n    b|');
    expect(show(CodeKeys.shiftTab(at('      a|'))), '  a|');
    expect(show(CodeKeys.shiftTab(at('|    a\n  b|\nc'))), '|a\nb|\nc');
  });
  test('Backspace takes one step of an indent, and never text', () {
    expect(show(CodeKeys.backspace(at('        |x'))!), '    |x');
    expect(show(CodeKeys.backspace(at('      |x'))!), '    |x');
    expect(CodeKeys.backspace(at('a   |')), isNull);
    expect(CodeKeys.backspace(at('|')), isNull);
  });
  test('Comment and back', () {
    final on = CodeKeys.comment(at('|if x:\n    y|'));
    expect(on.text, '# if x:\n    # y');
    expect(CodeKeys.comment(on).text, 'if x:\n    y');
  });
  test('Moving lines', () {
    expect(show(CodeKeys.move(at('a\nb|\nc'), up: true)!), 'b|\na\nc');
    expect(show(CodeKeys.move(at('a\nb|\nc'), up: false)!), 'a\nc\nb|');
    expect(CodeKeys.move(at('a|\nb'), up: true), isNull);
  });
  test('A new line knows its indent', () {
    expect(type('if x:|', '\n'), 'if x:\n    |');
    expect(type('    y = 1|', '\n'), '    y = 1\n    |');
    expect(type('f(|', '\n'), 'f(\n    |');
    expect(type('for a in b:  # go|', '\n'), 'for a in b:  # go\n    |');
    expect(type('|', '\n'), '\n|');
    expect(type('if x:\n    y\n    |', 'else:'), 'if x:\n    y\nelse:|');
    expect(type('def f():\n    if x:\n        y\n    |', 'else:'), 'def f():\n    if x:\n        y\n    else:|');
    expect(type('try:\n    y\n    |', 'except '), 'try:\n    y\nexcept |');
  });
  test('Colours', () {
    expect(parts("x = 'a' # b"), ['=', "'a'", '# b']);
    expect(parts('"""a\nb""" + c'), ['"""a\nb"""', '+']);
    expect(parts("'''a\nb"), ["'''a\nb"]);
    expect(parts('f"x {y}"'), ['f"x {y}"']);
    expect(parts("print('it\\'s')"), ['print', '(', "'it\\'s'", ')']);
    expect(parts("'open\nx = 1"), ["'open", '=', '1']);
    expect(parts('class A:'), ['class', 'A', ':']);
    expect(parts('match = 1'), ['=', '1']);
    expect(parts('match x:'), ['match', ':']);
    expect(parts('@tool\ndef f(): return None'), ['@tool', 'def', 'f', '():', 'return', 'None']);
    expect(parts('नाम = 3'), ['=', '3']);
  });
  test('Brackets find their partner', () {
    final c = CodeController(text: 'f(a[1], (2))');
    c.selection = const TextSelection.collapsed(offset: 1);
    expect(c.brackets, [1, 11]);
    c.selection = const TextSelection.collapsed(offset: 6);
    expect(c.brackets, [5, 3]);
    c.dispose();
  });
  test('The mark on a wrong line goes with the next change', () {
    final s = CodeStore('a\nb');
    s.controller.markError(2);
    expect(s.controller.wrongLine, 2);
    s.controller.markError(9);
    expect(s.controller.wrongLine, isNull);
    s.controller.markError(1);
    s.controller.text = 'c';
    expect(s.controller.wrongLine, isNull);
    expect(s.peek, 'c');
    s.dispose();
  });
}
