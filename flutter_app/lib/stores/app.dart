import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_lucia/flutter_lucia.dart';

import '../api.dart';
import '../data.dart';
import '../platform.dart';
import 'check.dart';
import 'course.dart';
import 'lesson.dart';
import 'review.dart';
import 'tutor.dart';

/// The page that is open.
sealed class Page {
  const Page();
}

class Opening extends Page {
  const Opening({this.quiet = false});
  final bool quiet;
}

class MapPage extends Page {
  const MapPage();
}

class LessonPage extends Page {
  const LessonPage(this.store);
  final LessonStore store;
}

class ReviewPage extends Page {
  const ReviewPage(this.store);
  final ReviewStore store;
}

class CheckPage extends Page {
  const CheckPage(this.store);
  final CheckStore store;
}

class ModelsPage extends Page {
  const ModelsPage(this.data);
  final Json data;
}

class TroublePage extends Page {
  const TroublePage(this.text);
  final String text;
}

/// Opens the page that the address names. The state is that page.
class AppStore extends Store<Page> {
  AppStore(this.api) : super(const Opening(quiet: true));

  final Api api;
  late final course = own(CourseStore(api));
  late final tutor = own(TutorStore(this));

  /// The word after # that is open, for the links at the top.
  late final place = cell('');
  late final drawer = cell(false);

  /// The stage that was just finished, while the party is on.
  late final party = cell<int?>(null);
  final Map<String, SetCell<String>> _done = {};
  int _visit = 0;

  final scroll = ScrollController();
  final heading = FocusNode(debugLabel: 'heading', skipTraversal: true), stepHeading = FocusNode(debugLabel: 'step', skipTraversal: true), skip = FocusNode(debugLabel: 'skip');
  final stepsKey = GlobalKey();

  void start() {
    Browser.onHash(open);
    open();
  }

  bool isOpen(LessonStore lesson) => switch (peek) { LessonPage(:final store) => identical(store, lesson), _ => false };
  LessonStore? get lesson => switch (peek) { LessonPage(:final store) => store, _ => null };

  /// Goes to a page. The same address again draws the step again.
  void to(String hash) {
    drawer.value = false;
    Browser.hash == hash ? open() : Browser.hash = hash;
  }

  /// A link at the top. The page that is already open stays as it is.
  void visit(String hash) {
    if (Browser.hash != hash) to(hash);
  }

  void _put(Page page) {
    final old = peek;
    set(page);
    // The old page still stands on the screen until the next picture.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      switch (old) {
        case LessonPage(:final store) when !(page is LessonPage && identical(page.store, store)):
          store.dispose();
        case ReviewPage(:final store):
          store.dispose();
        case CheckPage(:final store):
          store.dispose();
        default:
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _top() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(0);
        heading.requestFocus();
      });

  Future<void> open() async {
    final [id, ...rest] = Browser.hash.split('/');
    final step = rest.firstOrNull;
    if (id == 'main') return;
    final turn = ++_visit;
    bool still() => turn == _visit && !isDisposed; // a late answer never draws over the page that was opened after it
    place.value = id;
    if (peek case CheckPage(:final store)) store.stop();
    try {
      switch (id) {
        case 'check' || 'models' || 'review':
          tutor.leave();
          await course.refresh();
          final Page page;
          if (id == 'check') {
            page = CheckPage(CheckStore(this, CheckData(await api('proof'))));
          } else if (id == 'models') {
            page = ModelsPage(await api('models'));
          } else {
            final review = ReviewStore(this, course.due.peek);
            await review.readPlan();
            page = ReviewPage(review);
          }
          if (!still()) return;
          Browser.title = '${const {'check': 'Skill check', 'models': 'Models', 'review': 'Review'}[id]} · AgentMaster';
          _put(page);
          _top();
        case _ when lesson != null && lesson!.lesson.id == id:
          _step(lesson!, step ?? lesson!.peek, first: false);
        default:
          await course.refresh();
          if (!still()) return;
          if (course.peek.find(id)?.open == true) return await _openLesson(id, step, still);
          tutor.leave();
          Browser.title = 'AgentMaster';
          _put(const MapPage());
          _top();
      }
    } catch (error) {
      if (!still()) return;
      tutor.leave();
      _put(TroublePage(plainText(error)));
    }
  }

  Future<void> _openLesson(String id, String? step, bool Function() still) async {
    _put(const Opening());
    final got = Lesson(await api('lessons/$id'));
    if (!still()) return;
    final ready = _done[id] ??= own(SetCell<String>({}));
    for (final step in [if (got.passed) ...const ['read', 'guess', 'run', 'break', 'build', 'remember'], if (got.real?.done == true) 'real']) {
      ready.add(step);
    }
    final store = LessonStore(this, got, ready);
    Browser.title = '${got.title} · AgentMaster';
    store.showStep(step ?? (got.gate && got.myCode != null ? 'build' : 'read'));
    _put(LessonPage(store));
    tutor.moved();
    _top();
  }

  void _step(LessonStore store, String step, {required bool first}) {
    store.showStep(step);
    tutor.moved();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final steps = stepsKey.currentContext?.findRenderObject();
      if (steps is RenderBox && scroll.hasClients) {
        final top = steps.localToGlobal(Offset(0, steps.size.height)).dy - 84 + scroll.offset; // the key is on the gap above the steps
        if (scroll.offset > top) scroll.jumpTo(top.clamp(0, scroll.position.maxScrollExtent));
      }
      stepHeading.requestFocus();
    });
  }

  /// Brings the bench, or on a narrow page its result, into view when it is far away.
  void showBench(BenchStore bench) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!scroll.hasClients) return;
        final context = bench.bench.currentContext;
        if (context == null) return;
        final window = MediaQuery.sizeOf(context), wide = window.width >= 1000;
        final box = (wide ? context : bench.box.currentContext)?.findRenderObject();
        if (box is! RenderBox || !box.attached) return;
        final seen = box.localToGlobal(Offset.zero).dy;
        if (wide ? seen <= 90 : seen <= window.height - 260 && seen >= 60) return;
        final to = (scroll.offset + seen - 76).clamp(0.0, scroll.position.maxScrollExtent);
        Browser.calm ? scroll.jumpTo(to) : scroll.animateTo(to, duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
      });

  @override
  void dispose() {
    scroll.dispose();
    heading.dispose();
    skip.dispose();
    stepHeading.dispose();
    super.dispose();
  }
}
