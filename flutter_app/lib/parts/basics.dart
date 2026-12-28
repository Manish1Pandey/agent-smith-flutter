/// The small pieces that every page uses.
library;

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart' hide Page;

import '../look.dart';
import '../platform.dart';
import '../stores/move.dart';

/// Knows if the learner's last move was on the keyboard. Only then a ring shows where the keyboard is.
abstract final class Hands {
  static bool onKeys = true;
  static void start() {
    GestureBinding.instance.pointerRouter.addGlobalRoute((event) {
      if (event is PointerDownEvent) onKeys = false;
    });
    HardwareKeyboard.instance.addHandler((_) {
      onKeys = true;
      return false;
    });
  }
}

/// What a button knows about the pointer and the keyboard.
class TouchStore extends Store<({bool hover, bool focus, bool down})> {
  TouchStore() : super((hover: false, focus: false, down: false));
  void hover(bool on) => set((hover: on, focus: state.focus, down: state.down));
  void focus(bool on) => set((hover: state.hover, focus: on && Hands.onKeys, down: state.down));
  void down(bool on) => set((hover: state.hover, focus: state.focus, down: on));
}

/// Anything that can be pressed, by pointer, keyboard or screen reader.
class Tap extends StatelessWidget {
  const Tap({super.key, required this.onTap, required this.builder, this.label, this.link = false, this.selected, this.expanded, this.checked, this.busy = false, this.focusNode, this.radius = 9, this.hint});

  final VoidCallback? onTap;
  final Widget Function(BuildContext context, bool hover) builder;
  final String? label, hint;
  final bool link, busy;
  final bool? selected, expanded, checked;
  final FocusNode? focusNode;
  final double radius;

  @override
  Widget build(BuildContext context) => Scope.watch(TouchStore.new, (touch) {
        final s = touch.state, on = onTap != null;
        final face = CustomPaint(
          foregroundPainter: s.focus ? _FocusRing(radius) : null,
          child: Builder(builder: (context) => builder(context, s.hover && on)),
        );
        return MergeSemantics(
          child: Semantics(
            button: !link && checked == null,
            link: link,
            enabled: on,
            label: label,
            tooltip: hint,
            selected: selected,
            expanded: expanded,
            checked: checked,
            inMutuallyExclusiveGroup: checked == null ? null : true,
            onTap: onTap,
            child: FocusableActionDetector(
              enabled: on,
              focusNode: focusNode,
              mouseCursor: busy ? SystemMouseCursors.progress : on ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
              onShowHoverHighlight: touch.hover,
              onShowFocusHighlight: touch.focus,
              actions: {
                ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onTap?.call()),
                ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: (_) => onTap?.call()),
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: onTap,
                onTapDown: on ? (_) => touch.down(true) : null,
                onTapUp: on ? (_) => touch.down(false) : null,
                onTapCancel: on ? () => touch.down(false) : null,
                // Only the words are left out: the browser must still hear where the keyboard is.
                child: ExcludeSemantics(
                  excluding: label != null,
                  child: SelectionContainer.disabled(child: Transform.translate(offset: Offset(0, s.down ? 1 : 0), child: face)),
                ),
              ),
            ),
          ),
        );
      });
}

class _FocusRing extends CustomPainter {
  const _FocusRing(this.radius, {this.out = 4});
  final double radius, out;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).inflate(out), Radius.circular(max(0, radius + out))),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = branch);
  @override
  bool shouldRepaint(_FocusRing old) => old.radius != radius;
}

enum BtnKind { usual, main, quiet, tutor }

class Btn extends StatelessWidget {
  const Btn(this.text, this.onTap, {super.key, this.kind = BtnKind.usual, this.busy = false, this.keys, this.link = false, this.focusNode, this.expanded, this.small = false, this.light = false});

  final String text;
  final VoidCallback? onTap;
  final BtnKind kind;
  final bool busy, link, small;

  /// A quiet button that is lit, such as the tutor's while it is open.
  final bool light;
  final String? keys;
  final FocusNode? focusNode;
  final bool? expanded;

  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        link: link,
        busy: busy,
        focusNode: focusNode,
        expanded: expanded,
        builder: (context, hover) {
          final (fill, rim, ink) = switch (kind) {
            BtnKind.main => (hover ? const Color(0xFF6DF0DC) : go, go, onGo),
            BtnKind.quiet => (hover ? raise : raise.withAlpha(0), Colors.transparent, hover ? textColor : soft),
            BtnKind.tutor => (branchDeep, hover || light ? branchText : branch, textColor),
            BtnKind.usual => (deck, hover ? go : edge, textColor),
          };
          return Opacity(
            opacity: onTap == null ? .5 : 1,
            child: AnimatedContainer(
              duration: calm(context) ? Duration.zero : const Duration(milliseconds: 150),
              constraints: const BoxConstraints(minHeight: 44),
              padding: EdgeInsets.symmetric(horizontal: small ? 11 : 18, vertical: 8),
              decoration: BoxDecoration(color: fill, border: Border.all(color: rim), borderRadius: BorderRadius.circular(9)),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, spacing: 10, children: [
                if (busy) Spinner(color: ink),
                Flexible(child: Text(text, textAlign: TextAlign.center, style: bodyStyle(size: small ? 15 : 16, weight: 600, height: 1.4, color: ink))),
                if (keys != null && windowWidth(context) > 760) ExcludeSemantics(child: Opacity(opacity: .75, child: Text(keys!, style: codeStyle(size: 12, weight: 500, height: 1.4, color: ink)))),
              ]),
            ),
          );
        },
      );
}

class Spinner extends StatelessWidget {
  const Spinner({super.key, required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) {
    final picture = CustomPaint(size: const Size.square(14), painter: _Arc(color));
    if (calm(context)) return picture;
    return RepeatingAnimationBuilder<double>(
      animatable: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      builder: (context, turn, child) => Transform.rotate(angle: turn * 2 * pi, child: child),
      child: picture,
    );
  }
}

class _Arc extends CustomPainter {
  const _Arc(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawArc(
      (Offset.zero & size).deflate(1),
      0,
      1.5 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color);
  @override
  bool shouldRepaint(_Arc old) => old.color != color;
}

/// A line drawing, given by its points on a square of 16.
class Drawing extends StatelessWidget {
  const Drawing(this.lines, {super.key, this.size = 16, this.color = textColor, this.width = 2, this.fill = false});
  final List<List<Offset>> lines;
  final double size, width;
  final Color color;
  final bool fill;

  static const tick = [
    [Offset(3, 8.5), Offset(6.2, 11.7), Offset(13, 5)],
  ];
  static const down = [
    [Offset(3, 6), Offset(8, 11), Offset(13, 6)],
  ];
  static const cross = [
    [Offset(4, 4), Offset(12, 12)],
    [Offset(12, 4), Offset(4, 12)],
  ];
  static const back = [
    [Offset(11, 3), Offset(11, 13), Offset(4, 8)],
  ];
  static const ahead = [
    [Offset(5, 3), Offset(5, 13), Offset(12, 8)],
  ];
  static const play = [
    [Offset(4, 2.5), Offset(4, 13.5), Offset(13, 8)],
  ];
  static const pause = [
    [Offset(4, 3), Offset(7, 3), Offset(7, 13), Offset(4, 13)],
    [Offset(9, 3), Offset(12, 3), Offset(12, 13), Offset(9, 13)],
  ];

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _Lines(this));
}

class _Lines extends CustomPainter {
  const _Lines(this.d);
  final Drawing d;
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 16;
    canvas.scale(k);
    final paint = Paint()
      ..color = d.color
      ..style = d.fill ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = d.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final l in d.lines) {
      canvas.drawPath(Path()..addPolygon(l, d.fill), paint);
    }
  }

  @override
  bool shouldRepaint(_Lines old) => old.d.color != d.color || old.d.lines != d.lines || old.d.size != d.size;
}

/// The round mark before a lesson or a step.
class Mark extends StatelessWidget {
  const Mark({super.key, this.done = false, this.now = false, this.project = false, this.size = 18});
  final bool done, now, project;
  final double size;
  @override
  Widget build(BuildContext context) {
    final lit = project ? branch : go;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: done ? lit : ink,
        borderRadius: BorderRadius.circular(project ? 5 : size),
        border: Border.all(width: 2, color: now ? go : project ? branch : done ? go : edge),
        boxShadow: now && size == 18 ? const [BoxShadow(color: Color(0x262FE3C8), spreadRadius: 4)] : null,
      ),
      child: done ? const OverflowBox(maxWidth: 12, maxHeight: 12, child: Drawing(Drawing.tick, size: 10, color: onGo, width: 2.8)) : null,
    );
  }
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, required this.size, this.level = 2, this.weight = 700, this.spacing = -.02, this.height = 1.15, this.color = textColor, this.focusNode, this.after});
  final String text;
  final double size, spacing, height;
  final int level, weight;
  final Color color;

  /// The keyboard and the screen reader begin here after a change of page.
  final FocusNode? focusNode;
  final InlineSpan? after;
  @override
  Widget build(BuildContext context) {
    final words = Semantics(
      headingLevel: level,
      child: _Balance(child: Text.rich(TextSpan(text: text, children: [?after]), textWidthBasis: TextWidthBasis.parent, style: titleStyle(size, weight: weight, spacing: spacing, height: height, color: color))),
    );
    return focusNode == null ? words : Focus(focusNode: focusNode, child: words);
  }
}

/// Gives the lines of a heading about the same length, as `text-wrap: balance` does on a web page.
class _Balance extends SingleChildRenderObjectWidget {
  const _Balance({required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBalance();
}

class _RenderBalance extends RenderProxyBox {
  @override
  void performLayout() {
    final text = child!, most = constraints.maxWidth;
    double tall(double width) => text.getDryLayout(BoxConstraints(maxWidth: width)).height;
    final row = text.getMaxIntrinsicWidth(double.infinity);
    if (!most.isFinite || row <= most) return super.performLayout();
    final height = tall(most);
    var low = 0.0, high = most;
    while (high - low > 1) {
      final middle = (low + high) / 2;
      tall(middle) > height ? low = middle : high = middle;
    }
    text.layout(BoxConstraints(maxWidth: high), parentUsesSize: true);
    size = constraints.constrain(Size(most, text.size.height));
  }
}

/// Text in paragraphs, in which `code` stands on a darker ground.
class Prose extends StatelessWidget {
  const Prose(this.text, {super.key, this.style, this.gap, this.lead, this.maxWidth = double.infinity});
  final String text;
  final TextStyle? style;
  final double? gap;
  final InlineSpan? lead;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final look = style ?? bodyStyle(), size = look.fontSize!;
    final blocks = text.trim().split(RegExp(r'\n\s*\n'));
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: gap ?? size, children: [
        for (final (i, block) in blocks.indexed) _CodeGround(child: Text.rich(TextSpan(children: [if (i == 0) ?lead, ...spans(block, look)]), style: look)),
      ]),
    );
  }

  static List<InlineSpan> spans(String block, TextStyle look) {
    final out = <InlineSpan>[], air = look.fontSize! * .3;
    void plain(String t, {required bool beforeCode}) {
      if (t.isEmpty) return;
      final words = t.replaceAll('\n', ' ');
      if (!beforeCode) return out.add(TextSpan(text: words));
      // Room for the ground is made between the letters, so that copied text stays clean.
      final last = words.characters.last;
      out
        ..add(TextSpan(text: words.substring(0, words.length - last.length)))
        ..add(TextSpan(text: last, style: TextStyle(letterSpacing: air)));
    }

    var at = 0;
    if (block.startsWith('`')) out.add(WidgetSpan(child: SizedBox(width: air)));
    final code = codeStyle(size: look.fontSize! * .88, height: look.height!, color: look.color!);
    for (final m in RegExp(r'`[^`]+`').allMatches(block)) {
      plain(block.substring(at, m.start), beforeCode: true);
      final words = block.substring(m.start + 1, m.end - 1), last = words.characters.last;
      out
        ..add(CodeSpan(words.substring(0, words.length - last.length), code))
        ..add(CodeSpan(last, code.copyWith(letterSpacing: air), follows: true));
      at = m.end;
    }
    plain(block.substring(at), beforeCode: false);
    return out;
  }
}

/// A piece of code inside a sentence.
class CodeSpan extends TextSpan {
  const CodeSpan(String text, TextStyle style, {this.follows = false}) : super(text: text, style: style);
  final bool follows;
}

/// Paints the darker ground behind every [CodeSpan] of the text inside.
class _CodeGround extends SingleChildRenderObjectWidget {
  const _CodeGround({required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCodeGround();
}

class _RenderCodeGround extends RenderProxyBox {
  RenderParagraph? _find(RenderObject? from) {
    if (from is RenderParagraph) return from;
    RenderParagraph? found;
    from?.visitChildren((c) => found ??= _find(c));
    return found;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final words = _find(child);
    if (words != null) {
      final shift = offset + MatrixUtils.transformPoint(words.getTransformTo(this), Offset.zero), paint = Paint()..color = raise;
      final ranges = <(int, int)>[];
      var at = 0;
      words.text.visitChildren((span) {
        final long = span is TextSpan ? span.text?.length ?? 0 : 1;
        if (span is CodeSpan) span.follows && ranges.isNotEmpty ? ranges.last = (ranges.last.$1, at + long) : ranges.add((at, at + long));
        at += long;
        return true;
      });
      for (final (start, end) in ranges) {
        final rows = <double, Rect>{};
        for (final b in words.getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: end))) {
          final r = b.toRect();
          final row = rows.keys.where((k) => (k - r.center.dy).abs() < r.height / 2).firstOrNull;
          row == null ? rows[r.center.dy] = r : rows[row] = rows[row]!.expandToInclude(r);
        }
        for (final r in rows.values) {
          final high = min(r.height, words.text.style!.fontSize! * 1.38);
          context.canvas.drawRRect(
              RRect.fromRectAndRadius(Rect.fromLTRB(r.left - 4, r.center.dy - high / 2, r.right, r.center.dy + high / 2).shift(shift), const Radius.circular(5)), paint);
        }
      }
    }
    super.paint(context, offset);
  }
}

class Words extends StatelessWidget {
  const Words(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => Text(text, style: style ?? bodyStyle());
}

class Soft extends StatelessWidget {
  const Soft(this.text, {super.key, this.size = 15.5, this.color = soft});
  final String text;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(text, style: softStyle(size: size, color: color));
}

enum MsgKind { plain, good, bad }

/// A framed message. The screen reader says it when it appears.
class Msg extends StatelessWidget {
  const Msg({super.key, this.kind = MsgKind.plain, required this.children, this.live = false});
  final MsgKind kind;
  final List<Widget> children;
  final bool live;
  @override
  Widget build(BuildContext context) {
    final (fill, rim) = switch (kind) { MsgKind.plain => (deck, line), MsgKind.good => (goDeep, goEdge), MsgKind.bad => (wrongDeep, wrongEdge) };
    return Semantics(
      liveRegion: live,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(color: fill, border: Border.all(color: rim), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: children),
      ),
    );
  }
}

/// A fault, in words for the learner.
class Fault extends StatelessWidget {
  const Fault(this.text, {super.key, this.bad = true});
  final String text;
  final bool bad;
  @override
  Widget build(BuildContext context) => Msg(kind: bad ? MsgKind.bad : MsgKind.plain, live: true, children: [Words(text)]);
}

class Say extends StatelessWidget {
  const Say(this.strong, [this.text = '']) : super(key: null);
  final String strong, text;
  @override
  Widget build(BuildContext context) => Text.rich(
      TextSpan(children: [TextSpan(text: strong, style: titleStyle(18, height: 1.5, spacing: 0)), if (text.isNotEmpty) TextSpan(text: ' $text')]),
      style: bodyStyle());
}

/// A note with a coloured line at its side.
class Note extends StatelessWidget {
  const Note({super.key, this.title, required this.child, this.color = branch, this.gap = 16});
  final String? title;
  final Widget child;
  final Color color;
  final double gap;
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(gap, 2, 0, 2),
        decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null) Text(title!, style: bodyStyle(size: 15, weight: 600, color: branchText)),
          child,
        ]),
      );
}

/// What a program printed.
class Printed extends StatelessWidget {
  const Printed(this.text, {super.key, this.size = 14.5, this.maxHeight = 420, this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 14)});
  final String text;
  final double size, maxHeight;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(color: const Color(0xFF04060A), border: Border.all(color: line), borderRadius: BorderRadius.circular(12)),
        child: ScrollArea(reach: true, padding: padding, child: Text(text.endsWith('\n') ? text.substring(0, text.length - 1) : text, style: codeStyle(size: size, height: 1.6))),
      );
}

/// A part of the page that scrolls by itself. Its scroller belongs to a store, so it ends with the widget.
class ScrollStore extends Store<int> {
  ScrollStore() : super(0);
  final controller = ScrollController();
  late final ring = cell(false);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}

class ScrollArea extends StatelessWidget {
  const ScrollArea({super.key, required this.child, this.padding, this.across = false, this.controller, this.reach = false, this.radius = 12});

  /// The keyboard can stop here, so that the arrow keys scroll what does not fit.
  final bool reach;
  final double radius;
  final Widget child;
  final EdgeInsets? padding;
  final bool across;
  final ScrollController? controller;
  @override
  Widget build(BuildContext context) => controller != null && !reach
      ? _area(controller!, child)
      : Scope.watch(ScrollStore.new, (s) {
          final c = controller ?? s.controller;
          if (!reach) return _area(c, child);
          return CustomPaint(
            foregroundPainter: s.ring.value ? _FocusRing(radius, out: -2) : null,
            child: _area(c, Focus(onFocusChange: (on) => s.ring.value = on && Hands.onKeys, child: child)),
          );
        });
  Widget _area(ScrollController c, Widget child) => Scrollbar(
        controller: c,
        child: SingleChildScrollView(
          controller: c,
          primary: false,
          padding: padding,
          scrollDirection: across ? Axis.horizontal : Axis.vertical,
          child: child,
        ),
      );
}

/// Scrolls to its child once, when it appears.
class RevealStore extends Store<GlobalKey> {
  RevealStore({required bool centre}) : super(GlobalKey()) {
    bringNear(peek, centre: centre);
  }
}

class Reveal extends StatelessWidget {
  const Reveal({super.key, required this.child, required this.centre});
  final Widget child;
  final bool centre;
  @override
  Widget build(BuildContext context) => Scope.watch(() => RevealStore(centre: centre), (s) => KeyedSubtree(key: s.state, child: child));
}

/// The keys that scroll move the nearest part that can still move that way, and at the end of it the page.
class ScrollOn extends ScrollAction {
  ScrollOn(this.page, {required this.free});
  final ScrollController page;
  final bool Function() free;

  @override
  bool isEnabled(ScrollIntent intent, [BuildContext? context]) => true;

  @override
  void invoke(ScrollIntent intent, [BuildContext? context]) {
    bool move(ScrollableState part) {
      if (axisDirectionToAxis(part.axisDirection) != axisDirectionToAxis(intent.direction)) return false;
      final at = part.position, by = ScrollAction.getDirectionalIncrement(part, intent);
      if (by == 0 || (by < 0 ? at.pixels <= at.minScrollExtent : at.pixels >= at.maxScrollExtent)) return false;
      final to = (at.pixels + by).clamp(at.minScrollExtent, at.maxScrollExtent);
      Browser.calm ? at.jumpTo(to) : at.animateTo(to, duration: const Duration(milliseconds: 100), curve: Curves.easeInOut);
      return true;
    }

    var part = (context ?? primaryFocus?.context) == null ? null : Scrollable.maybeOf((context ?? primaryFocus!.context)!);
    while (part != null) {
      if (move(part)) return;
      part = Scrollable.maybeOf(part.context);
    }
    if (free() && page.hasClients) move(page.position.context as ScrollableState);
  }
}

/// A part of the page that Tab goes through before it moves on, also when parts lie over each other while scrolling.
class Stop extends StatelessWidget {
  const Stop(this.at, {super.key, required this.child});
  final double at;
  final Widget child;
  @override
  Widget build(BuildContext context) => FocusTraversalOrder(order: NumericFocusOrder(at), child: FocusTraversalGroup(child: child));
}

class Stops extends StatelessWidget {
  const Stops({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => FocusTraversalGroup(policy: OrderedTraversalPolicy(), child: child);
}

class SmallLabel extends StatelessWidget {
  const SmallLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 7), child: Text(text, style: bodyStyle(size: 14, weight: 600, height: 1.21, color: soft)));
}

/// Comes up from a little below, once, after [delay].
class Rise extends StatelessWidget {
  const Rise({super.key, required this.child, this.delay = 0, this.time = 380, this.from = const Offset(0, 12), this.scale = 1});
  final Widget child;
  final int delay, time;
  final Offset from;
  final double scale;
  @override
  Widget build(BuildContext context) {
    if (calm(context)) return child;
    final all = delay + time;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: all),
      child: child,
      builder: (context, t, child) {
        final v = Interval(delay / all, 1, curve: ease).transform(t);
        if (v == 1) return Transform.translate(offset: Offset.zero, child: Opacity(opacity: 1, child: child));
        return Transform.translate(offset: from * (1 - v), child: Opacity(opacity: v.clamp(0, 1), child: child));
      },
    );
  }
}

/// Counts from 0 to 1 once, for drawings that move.
class Once extends StatelessWidget {
  const Once({super.key, required this.time, this.delay = 0, this.curve = ease, required this.builder});
  final int time, delay;
  final Curve curve;
  final Widget Function(BuildContext context, double t) builder;
  @override
  Widget build(BuildContext context) => calm(context)
      ? builder(context, 1)
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: delay + time),
          builder: (context, t, _) => builder(context, Interval(delay / (delay + time), 1, curve: curve).transform(t)),
        );
}

/// The ground with fine dots.
class Dots extends StatelessWidget {
  const Dots({super.key, required this.child, this.color = deck, this.radius = 0, this.border = false, this.padding = EdgeInsets.zero});
  final Widget child;
  final Color color;
  final double radius;
  final bool border;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _DotPainter(color, radius, border),
        child: Padding(padding: padding, child: child),
      );
}

class _DotPainter extends CustomPainter {
  const _DotPainter(this.color, this.radius, this.border);
  final Color color;
  final double radius;
  final bool border;
  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)), dot = Paint()..color = const Color(0xFF1C2737);
    canvas
      ..save()
      ..clipRRect(box)
      ..drawRRect(box, Paint()..color = color);
    for (var y = 10.0; y < size.height; y += 20) {
      for (var x = 10.0; x < size.width; x += 20) {
        canvas.drawCircle(Offset(x, y), 1.1, dot);
      }
    }
    canvas.restore();
    if (border) {
      canvas.drawRRect(
          box.deflate(.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = line);
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.color != color || old.radius != radius || old.border != border;
}

/// A straight dashed line, from top to bottom or from left to right.
class Dashes extends CustomPainter {
  const Dashes(this.color, {this.width = 2, this.dash = 6, this.gap = 6});
  final Color color;
  final double width, dash, gap;
  @override
  void paint(Canvas canvas, Size size) {
    final down = size.height > size.width, long = max(size.height, size.width), paint = Paint()
      ..color = color
      ..strokeWidth = width;
    for (var at = 0.0; at < long; at += dash + gap) {
      final to = min(at + dash, long);
      canvas.drawLine(down ? Offset(size.width / 2, at) : Offset(at, size.height / 2), down ? Offset(size.width / 2, to) : Offset(to, size.height / 2), paint);
    }
  }

  @override
  bool shouldRepaint(Dashes old) => old.color != color;
}

/// A dashed frame with round corners.
class DashedFrame extends CustomPainter {
  const DashedFrame(this.color, this.radius, {this.width = 1.5, this.dash = 4});
  final Color color;
  final double radius, width, dash;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
      dashed(Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(width / 2), Radius.circular(radius))), dash, dash),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color);
  @override
  bool shouldRepaint(DashedFrame old) => old.color != color;
}

Path dashed(Path path, double dash, double gap) {
  final out = Path();
  for (final m in path.computeMetrics()) {
    for (var at = 0.0; at < m.length; at += dash + gap) {
      out.addPath(m.extractPath(at, min(at + dash, m.length)), Offset.zero);
    }
  }
  return out;
}

/// Words that open another page.
class TextLink extends StatelessWidget {
  const TextLink(this.text, this.onTap, {super.key, this.color = textColor, this.size = 15.5, this.line = true});
  final String text;
  final VoidCallback onTap;
  final Color color;
  final double size;
  final bool line;
  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        link: true,
        radius: 2,
        builder: (context, hover) => Text(text,
            style: bodyStyle(size: size, color: hover ? textColor : color).copyWith(decoration: line ? TextDecoration.underline : null, decorationColor: hover ? textColor : color)),
      );
}

String get runKeys => Browser.isMac ? '⌘ Enter' : 'Ctrl Enter';
