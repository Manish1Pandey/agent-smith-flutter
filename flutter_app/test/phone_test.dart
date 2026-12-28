import 'dart:io';

import 'package:agentmaster/parts/basics.dart';
import 'package:agentmaster/platform_native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'page_test.dart' show Course, button;

/// The window of an iPhone in Safari, and the part of it that the keyboard covers.
const phone = Size(402, 714), keyboard = 330.0;

Future<Course> open(WidgetTester t, String hash) async {
  final c = Course();
  await c.open(t, hash);
  t.view.physicalSize = phone;
  await t.pumpAndSettle();
  return c;
}

Future<void> keys(WidgetTester t, {required bool on}) async {
  t.view.viewInsets = FakeViewPadding(bottom: on ? keyboard : 0);
  await t.pumpAndSettle();
}

double footTop(WidgetTester t) => t.getTopLeft(button('Ask the tutor').first).dy - 12;

void main() {
  // The letters of the page: a test draws wide blocks otherwise, and nothing fits.
  setUpAll(() async {
    for (final (family, file) in const [
      ('Manrope', 'fonts/manrope.woff2'),
      ('Inter', 'fonts/inter.woff2'),
      ('JetBrains Mono', 'fonts/jetbrains-mono.woff2'),
    ]) {
      await (FontLoader(family)..addFont(File(file).readAsBytes().then((b) => ByteData.sublistView(b)))).load();
    }
  });
  setUp(() {
    Browser.stored.clear();
    Browser.hash = '';
    Browser.online = true;
  });

  testWidgets('the line that is typed stays above the bar at the bottom', (t) async {
    final c = await open(t, 's0-01/build');
    final field = find.byType(EditableText).first;
    await t.ensureVisible(field);
    await t.tap(field);
    await keys(t, on: true);
    await t.enterText(field, [for (var i = 0; i < 14; i++) 'line_$i = $i'].join('\n'));
    await t.pumpAndSettle();
    final edit = t.renderObject<RenderBox>(find.byType(EditableText).first);
    RenderEditable? text;
    void look(RenderObject o) => o is RenderEditable ? text = o : o.visitChildren(look);
    look(edit);
    final caret = text!.localToGlobal(text!.getLocalRectForCaret(text!.selection!.extent).bottomLeft).dy;
    expect(caret, lessThan(footTop(t)));
    expect(caret, greaterThan(60));
    expect(c.app.scroll.offset, greaterThan(0));
  });

  testWidgets('the buttons above the code stand right after the keyboard closes', (t) async {
    final c = await open(t, 's0-01/build');
    await keys(t, on: true);
    c.app.scroll.jumpTo(c.app.scroll.position.maxScrollExtent);
    await t.pumpAndSettle();
    await keys(t, on: false);
    final seen = t.getTopLeft(button('Check my answer').first).dy;
    c.app.scroll.jumpTo(c.app.scroll.offset - .01); // makes everything find its place anew
    await t.pumpAndSettle();
    expect(seen, moreOrLessEquals(t.getTopLeft(button('Check my answer').first).dy, epsilon: 1));
  });

  testWidgets('the question to the tutor and its button fit above the keyboard', (t) async {
    final c = await open(t, 's0-01/build');
    await t.tap(button('Ask the tutor').first);
    await t.pumpAndSettle();
    await keys(t, on: true);
    expect(t.takeException(), isNull);
    final ask = find.widgetWithText(Btn, 'Ask');
    expect(t.getBottomLeft(ask).dy, lessThan(footTop(t)));
    expect(find.text('Models'), findsNothing);
    expect(c.app.tutor.question.focusNode.hasFocus, isTrue);
    await keys(t, on: false);
    expect(find.text('Models'), findsOneWidget);
    expect(c.app.tutor.question.focusNode.hasFocus, isTrue);
  });

  testWidgets('after Next the steps stand just under the bar', (t) async {
    final c = await open(t, 's0-01/read');
    c.app.scroll.jumpTo(600);
    await t.pumpAndSettle();
    await t.tap(button('Next: Guess').first);
    await t.pumpAndSettle();
    expect(c.lesson.peek, 'guess');
    expect(t.getTopLeft(button('Guess').first).dy, moreOrLessEquals(84, epsilon: 6));
  });

  for (final width in [360.0, 390.0, 402.0]) {
    testWidgets('the bar and the pages fit in $width', (t) async {
      final c = await open(t, 's0-01/read');
      t.view.physicalSize = Size(width, 700);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('1 of 13'), findsOneWidget);
      for (final page in ['s3-01/run', 'models', 'check', 'review', '']) {
        c.app.to(page);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: page);
      }
    });
  }
}
