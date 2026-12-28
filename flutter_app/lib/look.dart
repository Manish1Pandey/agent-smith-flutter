/// Colours, type and sizes of the course, in one place.
library;

import 'package:flutter/widgets.dart';

const ink = Color(0xFF07090D), deck = Color(0xFF0B1018), raise = Color(0xFF131B27), line = Color(0xFF202B3B), edge = Color(0xFF3A4C64);
const textColor = Color(0xFFE8EEF7), soft = Color(0xFFA8B7CA), dim = Color(0xFF7F91A8);
const go = Color(0xFF2FE3C8), goDeep = Color(0xFF0E3A38), goEdge = Color(0xFF1F7F74), onGo = Color(0xFF03110F);
const branch = Color(0xFF9D8BFF), branchDeep = Color(0xFF241F49), branchText = Color(0xFFC9C0FF), maybe = Color(0xFF6A5FB0);
const wrong = Color(0xFFFF8F7D), wrongDeep = Color(0xFF351A1A), wrongEdge = Color(0xFF7C3F3A), wrongText = Color(0xFFF3C3BB);
const wait = Color(0xFFFFC97A);

const display = 'Manrope', body = 'Inter', mono = 'JetBrains Mono';
const ease = Cubic(.2, .8, .2, 1);
const barHeight = 60.0;

TextStyle _style(String family, double size, int weight, double height, Color color, double spacing, {bool plain = false}) => TextStyle(
      fontFamily: family,
      fontSize: size,
      height: height,
      color: color,
      letterSpacing: spacing * size,
      leadingDistribution: TextLeadingDistribution.even,
      fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
      fontVariations: [FontVariation('wght', weight.toDouble())],
      fontFeatures: plain ? const [FontFeature.disable('calt'), FontFeature.disable('liga')] : null,
      decoration: TextDecoration.none,
    );

TextStyle bodyStyle({double size = 17, int weight = 400, double height = 1.65, Color color = textColor}) => _style(body, size, weight, height, color, 0);
TextStyle softStyle({double size = 15.5, Color color = soft, double height = 1.65}) => bodyStyle(size: size, color: color, height: height);
TextStyle titleStyle(double size, {int weight = 700, double height = 1.15, double spacing = -.02, Color color = textColor}) => _style(display, size, weight, height, color, spacing);
TextStyle codeStyle({double size = 14.5, int weight = 400, double height = 1.65, Color color = textColor}) => _style(mono, size, weight, height, color, 0, plain: true);

/// The width of [count] digits, as CSS counts it in `ch`.
double ch(double count, [double size = 17]) => count * size * .63;

double windowWidth(BuildContext context) => MediaQuery.sizeOf(context).width;
double windowHeight(BuildContext context) => MediaQuery.sizeOf(context).height;

/// A size that grows with the window between two limits.
double fluid(BuildContext context, double least, double share, double most) => (windowWidth(context) * share).clamp(least, most);
double tall(BuildContext context, double least, double share, double most) => (windowHeight(context) * share).clamp(least, most);

/// True when the learner asked their computer for less motion.
bool calm(BuildContext context) => MediaQuery.disableAnimationsOf(context);
