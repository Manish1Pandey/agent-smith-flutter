import 'package:flutter/widgets.dart';
import 'package:flutter_lucia/flutter_lucia.dart';

import '../api.dart';
import 'app.dart';
import 'course.dart';
import 'lesson.dart';
import 'move.dart';

typedef Planned = ({String title, int step, int days});

/// Today's review, one card at a time. The state is the number of the card.
class ReviewStore extends Store<int> {
  ReviewStore(this.app, this.due) : super(0);

  final AppStore app;
  final List<Due> due;
  late final plan = cell(const <Planned>[]);

  /// True when the open card is answered and the next one can come.
  late final answered = cell(false);
  final nextFocus = FocusNode(debugLabel: 'next question');
  late final cards = [
    for (final d in due) own(RecallStore(app, lesson: d.lesson, number: d.question, q: d.q, a: d.a, after: _after)),
  ];

  bool get over => state >= due.length;

  Future<void> readPlan() async {
    final List<dynamic> all = await app.api('reviews/plan');
    plan.value = [for (final Json p in all) (title: p['title'], step: p['step'], days: p['days'])];
  }

  Future<void> _after() async {
    answered.value = true;
    focusSoon(nextFocus);
    await Future.wait([app.course.refresh(), readPlan()]);
  }

  void next() {
    answered.value = false;
    set(peek + 1);
  }

  @override
  void dispose() {
    nextFocus.dispose();
    super.dispose();
  }
}
