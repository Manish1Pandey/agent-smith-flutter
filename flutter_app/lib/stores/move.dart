import 'package:flutter/widgets.dart';

/// Moves the keyboard and the screen reader there, once the next picture stands.
void focusSoon(FocusNode node) {
  WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      if (node.context != null) node.requestFocus();
    })
    ..ensureVisualUpdate();
}

/// Scrolls a part into view: to the middle, or only as far as needed.
void bringNear(GlobalKey place, {bool centre = false}) {
  WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      final context = place.currentContext;
      if (context == null) return;
      if (centre) {
        Scrollable.ensureVisible(context, alignment: .5);
      } else {
        Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      }
    })
    ..ensureVisualUpdate();
}
