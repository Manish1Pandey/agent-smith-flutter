import 'package:flutter_lucia/flutter_lucia.dart';

import '../api.dart';
import '../data.dart';
import '../platform.dart';

class Due {
  Due(Json j)
      : lesson = j['lesson'],
        question = j['question'],
        title = j['title'],
        q = j['q'],
        a = j['a'];
  final String lesson, title, q, a;
  final int question;
}

/// The list of lessons, what is passed, and what is due for review.
class CourseStore extends Store<Course> {
  CourseStore(this.api) : super(const Course());

  final Api api;
  late final due = cell(const <Due>[]);
  late final drafts = Drafts(() => peek.book);

  Future<List<Due>> refresh() async {
    final [listing, waiting] = await Future.wait([api('lessons'), api('reviews')]);
    set(Course.from(listing));
    drafts.move();
    return due.value = [for (final d in waiting) Due(d)];
  }
}

/// Code that is not checked yet. It stays in this browser, so a reload never loses it. A new progress file starts without it.
class Drafts {
  Drafts(this._book);
  final String Function() _book;

  String _name(String key) => 'code/${_book()}/$key';
  String? get(String key) => Browser.read(_name(key));
  void set(String key, String text) => Browser.write(_name(key), text);
  void drop(String key) => Browser.drop(_name(key));

  /// Mastery was Stage 5 once. Its unsaved code follows it to Stage 7, one time, before the new Stage 5 can keep any.
  void move() {
    if (get('moved') != null) return;
    for (final old in Browser.keys().where((k) => k.startsWith(_name('s5-0')))) {
      Browser.write(old.replaceFirst('/s5-', '/s7-'), Browser.read(old) ?? '');
      Browser.drop(old);
    }
    set('moved', '1');
  }
}
