import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Where a part stands in [StickyColumns]. With [pin], it stays that far below the top while the page scrolls.
class StickyPart extends ParentDataWidget<_Place> {
  const StickyPart({super.key, required this.column, this.pin, this.lift = 0, required super.child});

  /// It begins this far higher, as with a negative margin.
  final double lift;
  final int column;
  final double? pin;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _Place;
    if (data.column == column && data.pin == pin && data.lift == lift) return;
    data
      ..column = column
      ..pin = pin
      ..lift = lift;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => StickyColumns;
}

class _Place extends ContainerBoxParentData<RenderBox> {
  int column = 0;
  double lift = 0;
  double? pin;
}

/// Columns side by side. Some of their parts stay in view while the rest scrolls, as `position: sticky` does on a web page.
class StickyColumns extends MultiChildRenderObjectWidget {
  const StickyColumns({super.key, required this.widths, required this.gap, required super.children});
  final List<double> widths;
  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSticky(widths, gap, Scrollable.maybeOf(context)?.position);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderSticky)
    ..widths = widths
    ..gap = gap
    ..position = Scrollable.maybeOf(context)?.position;
}

class _RenderSticky extends RenderBox with ContainerRenderObjectMixin<RenderBox, _Place>, RenderBoxContainerDefaultsMixin<RenderBox, _Place>, WidgetsBindingObserver {
  _RenderSticky(this._widths, this._gap, this._position);

  List<double> _widths;
  set widths(List<double> value) {
    if ('$value' == '$_widths') return;
    _widths = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  ScrollPosition? _position;
  set position(ScrollPosition? value) {
    if (value == _position) return;
    if (attached) _position?.removeListener(_moved);
    _position = value;
    if (attached) _position?.addListener(_moved);
    markNeedsPaint();
  }

  /// A phone's keyboard opens or closes: the page may move then without saying so.
  @override
  void didChangeMetrics() => _moved();

  void _moved() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    WidgetsBinding.instance.addObserver(this);
    _position?.addListener(_moved);
  }

  @override
  void detach() {
    WidgetsBinding.instance.removeObserver(this);
    _position?.removeListener(_moved);
    super.detach();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Place) child.parentData = _Place();
  }

  List<RenderBox> get _parts {
    final all = <RenderBox>[];
    for (var c = firstChild; c != null; c = childAfter(c)) {
      all.add(c);
    }
    return all;
  }

  Size _arrange(ChildLayouter layout, {required bool place}) {
    final down = List.filled(_widths.length, 0.0);
    for (final c in _parts) {
      final at = c.parentData! as _Place, n = at.column;
      final size = layout(c, BoxConstraints.tightFor(width: _widths[n]));
      if (place) at.offset = Offset([for (var i = 0; i < n; i++) _widths[i] + _gap].fold(0.0, (a, b) => a + b), down[n] - at.lift);
      down[n] += size.height - at.lift;
    }
    return constraintsFor(Size(_widths.fold(_gap * (_widths.length - 1), (a, b) => a + b), down.reduce(max)));
  }

  Size constraintsFor(Size size) => constraints.constrain(size);

  @override
  void performLayout() => size = _arrange(ChildLayoutHelper.layoutChild, place: true);

  @override
  double computeMinIntrinsicWidth(double height) => 0;
  @override
  double computeMaxIntrinsicWidth(double height) => _widths.fold(_gap * (_widths.length - 1), (a, b) => a + b);

  /// How far this box is above the top edge of the view.
  double get _above {
    final position = _position;
    if (position == null || !position.hasPixels) return 0;
    return position.pixels - RenderAbstractViewport.of(this).getOffsetToReveal(this, 0).offset;
  }

  Offset _offsetOf(RenderBox child, double above) {
    final at = child.parentData! as _Place;
    if (at.pin == null) return at.offset;
    final shift = (above + at.pin! - at.offset.dy).clamp(0.0, max<double>(0, size.height - at.offset.dy - child.size.height));
    return at.offset.translate(0, shift);
  }

  List<RenderBox> get _painted => [
        for (final c in _parts) if ((c.parentData! as _Place).pin == null) c,
        for (final c in _parts) if ((c.parentData! as _Place).pin != null) c,
      ];

  @override
  void paint(PaintingContext context, Offset offset) {
    final above = _above;
    for (final c in _painted) {
      context.paintChild(c, offset + _offsetOf(c, above));
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final above = _above;
    for (final c in _painted.reversed) {
      final hit = result.addWithPaintOffset(offset: _offsetOf(c, above), position: position, hitTest: (result, at) => c.hitTest(result, position: at));
      if (hit) return true;
    }
    return false;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final at = _offsetOf(child, _above);
    transform.translateByDouble(at.dx, at.dy, 0, 1);
  }
}
