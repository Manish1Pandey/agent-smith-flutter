import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../parts/basics.dart';
import '../stores/start.dart';
import 'frame.dart';

/// What the Mac app shows until the course runs.
class StartView extends StatelessWidget {
  const StartView(this.start, {super.key});
  final StartStore start;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Watch((_) {
                final trouble = start.trouble.value;
                return Column(mainAxisSize: MainAxisSize.min, spacing: 20, children: [
                  const CustomPaint(size: Size(84, 60), painter: Logo()),
                  Heading(trouble == null ? 'Starting the course' : 'The course did not start', size: 28, level: 1),
                  if (trouble == null) const WaitLine(space: 6) else ...[
                    SelectableText(trouble, textAlign: TextAlign.center, style: softStyle(size: 16)),
                    Btn('Try again', start.begin, kind: BtnKind.main),
                  ],
                ]);
              }),
            ),
          ),
        ),
      );
}
