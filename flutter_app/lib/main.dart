import 'package:flutter/semantics.dart';
import 'package:flutter_lucia/flutter_lucia.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'look.dart';
import 'pages/frame.dart';
import 'pages/start.dart';
import 'parts/basics.dart';
import 'platform.dart';
import 'stores/app.dart';
import 'stores/start.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Browser.start();
  Hands.start();
  SemanticsBinding.instance.ensureSemantics(); // the page is readable for a screen reader from the start
  runApp(Browser.isApp ? MacApp(StartStore()..begin()) : CourseApp(AppStore(Api(Browser.origin))..start()));
}

class CourseApp extends StatelessWidget {
  const CourseApp(this.store, {super.key});
  final AppStore store;

  @override
  Widget build(BuildContext context) => Scope.value(values: [store], child: const Look(CourseFrame()));
}

/// The Mac app: first it starts the course, and then it shows the same page as the browser.
class MacApp extends StatelessWidget {
  const MacApp(this.start, {super.key});
  final StartStore start;

  @override
  Widget build(BuildContext context) => Look(Watch((_) {
        final app = start.state;
        return app == null ? StartView(start) : Scope.value(key: ObjectKey(app), values: [app], child: const CourseFrame());
      }));
}

/// The colours and letters around every page.
class Look extends StatelessWidget {
  const Look(this.home, {super.key});
  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
          title: 'AgentMaster',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: Brightness.dark,
            colorScheme: const ColorScheme.dark(primary: go, onPrimary: onGo, secondary: branch, surface: ink, onSurface: textColor, error: wrong),
            scaffoldBackgroundColor: ink,
            fontFamily: body,
            splashFactory: NoSplash.splashFactory,
            textSelectionTheme: const TextSelectionThemeData(cursorColor: go, selectionColor: Color(0xFF2B4A63), selectionHandleColor: go),
            scrollbarTheme: const ScrollbarThemeData(thumbColor: WidgetStatePropertyAll(edge)),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: MediaQuery.disableAnimationsOf(context) || Browser.calm),
            child: child!,
          ),
          home: home,
      );
}
