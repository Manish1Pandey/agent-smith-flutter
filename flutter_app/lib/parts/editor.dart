import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../stores/code.dart';

/// The code box: line numbers, colours, and the line that failed.
class CodeEditor extends StatelessWidget {
  const CodeEditor(this.code, {super.key, required this.label, this.onRun, this.readOnly = false});
  final CodeStore code;
  final String label;
  final VoidCallback? onRun;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final style = codeStyle();
    return ListenableBuilder(
      listenable: code.focus,
      builder: (context, child) => Container(
        key: code.place,
        decoration: BoxDecoration(color: deck, borderRadius: BorderRadius.circular(12)),
        foregroundDecoration: BoxDecoration(border: Border.all(color: code.focus.hasFocus ? branch : line), borderRadius: BorderRadius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
      child: _Lines(
        controller: code.controller,
        focus: code.focus,
        style: style,
        readOnly: readOnly,
        child: Semantics(
          label: label,
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: readOnly ? null : (_, event) => code.onKey(event, onRun),
            child: Actions(
              actions: {
                UndoTextIntent: CallbackAction<UndoTextIntent>(onInvoke: (_) => code.undo()),
                RedoTextIntent: CallbackAction<RedoTextIntent>(onInvoke: (_) => code.redo()),
              },
              child: TextField(
                controller: code.controller,
                focusNode: code.focus,
                readOnly: readOnly,
                maxLines: null,
                style: style,
                strutStyle: StrutStyle.fromTextStyle(style, forceStrutHeight: true),
                cursorColor: go,
                cursorWidth: 2,
                scrollPadding: const EdgeInsets.fromLTRB(20, 76, 20, 96), // the line that is typed stays clear of the bar with Next
                keyboardType: TextInputType.multiline,
                autocorrect: false,
                enableSuggestions: false,
                smartDashesType: SmartDashesType.disabled,
                smartQuotesType: SmartQuotesType.disabled,
                inputFormatters: [PythonIndent()],
                decoration: const InputDecoration.collapsed(hintText: null),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the numbers and the grounds of the lines, at the places where the text really stands.
class _Lines extends SingleChildRenderObjectWidget {
  const _Lines({required this.controller, required this.focus, required this.style, required this.readOnly, required super.child});
  final CodeController controller;
  final FocusNode focus;
  final TextStyle style;
  final bool readOnly;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLines(controller, focus, style, readOnly);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderLines).controller = controller;
}

class _RenderLines extends RenderShiftedBox {
  _RenderLines(this._controller, this.focus, this.style, this.readOnly) : super(null);

  CodeController _controller;
  set controller(CodeController value) {
    if (value == _controller) return;
    if (attached) _controller.removeListener(_changed);
    _controller = value;
    if (attached) _controller.addListener(_changed);
    markNeedsLayout();
  }

  final FocusNode focus;
  final TextStyle style;
  final bool readOnly;
  int _digits = 0;

  int get _count => '\n'.allMatches(_controller.text).length + 1;
  void _changed() {
    if ('$_count'.length != _digits) markNeedsLayout();
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _controller.addListener(_changed);
    focus.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _controller.removeListener(_changed);
    focus.removeListener(markNeedsPaint);
    super.detach();
  }

  double get _gutter => 1 + 8 + max(20, 5 + _digits * style.fontSize! * .6 + 3);

  @override
  void performLayout() {
    _digits = '$_count'.length;
    final left = _gutter + 10;
    child!.layout(BoxConstraints.tightFor(width: max(0, constraints.maxWidth - left - 18)), parentUsesSize: true);
    (child!.parentData! as BoxParentData).offset = Offset(left, 15);
    size = constraints.constrain(Size(constraints.maxWidth, child!.size.height + 30));
  }

  RenderEditable? _find(RenderObject? from) {
    if (from is RenderEditable) return from;
    RenderEditable? found;
    from?.visitChildren((c) => found ??= _find(c));
    return found;
  }

  @override
  bool hitTestSelf(Offset position) => false;

  @override
  void paint(PaintingContext context, Offset offset) {
    final field = _find(child), canvas = context.canvas;
    if (field != null) {
      final shift = MatrixUtils.transformPoint(field.getTransformTo(this), Offset.zero) + offset, row = field.preferredLineHeight;
      final text = _controller.text, cursor = _controller.selection.isValid ? _controller.selection.extentOffset : -1;
      final starts = [0, for (final m in '\n'.allMatches(text)) m.end];
      double topOf(int at) => field.getLocalRectForCaret(TextPosition(offset: at)).center.dy - row / 2 + shift.dy;
      final tops = [for (final s in starts) topOf(s)];
      final bottom = topOf(text.length) + row;
      for (final (i, start) in starts.indexed) {
        final end = i + 1 < starts.length ? starts[i + 1] - 1 : text.length, low = i + 1 < tops.length ? tops[i + 1] : max(bottom, tops[i] + row);
        final active = !readOnly && focus.hasFocus && cursor >= start && cursor <= end;
        final ground = Rect.fromLTRB(offset.dx + (_controller.wrongLine == i + 1 ? 0 : _gutter), tops[i], offset.dx + size.width, low);
        if (_controller.wrongLine == i + 1) {
          canvas
            ..drawRect(ground, Paint()..color = wrongDeep)
            ..drawRect(Rect.fromLTWH(ground.left, ground.top, 3, ground.height), Paint()..color = wrong);
        } else if (active) {
          canvas.drawRect(ground, Paint()..color = const Color(0x08FFFFFF));
        }
        final number = TextPainter(text: TextSpan(text: '${i + 1}', style: style.copyWith(color: active ? soft : const Color(0xFF7487A0))), textDirection: TextDirection.ltr)..layout();
        number.paint(canvas, Offset(offset.dx + _gutter - 3 - number.width, tops[i] + (row - number.height) / 2));
        number.dispose();
      }
      if (focus.hasFocus && !readOnly) {
        for (final at in _controller.brackets) {
          for (final box in field.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + 1))) {
            final r = Rect.fromCenter(center: box.toRect().center + shift, width: box.toRect().width, height: style.fontSize! * 1.35);
            canvas
              ..drawRect(r, Paint()..color = const Color(0x302FE3C8))
              ..drawRect(
                  r,
                  Paint()
                    ..style = PaintingStyle.stroke
                    ..color = const Color(0x802FE3C8));
          }
        }
      }
    }
    super.paint(context, offset);
  }
}
