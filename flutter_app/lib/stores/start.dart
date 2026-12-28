import 'package:flutter/widgets.dart';
import 'package:flutter_lucia/flutter_lucia.dart';

import '../api.dart';
import '../platform.dart';
import 'app.dart';

/// The Mac app starts the course before it can show it. The state is the course that runs, or null while it starts.
class StartStore extends Store<AppStore?> {
  StartStore() : super(null) {
    Browser.onReload = begin;
  }

  late final trouble = cell<String?>(null);
  bool _busy = false;

  Future<void> begin() async {
    if (_busy) return;
    _busy = true;
    final old = peek;
    trouble.value = null;
    set(null);
    // The old page still stands on the screen until the next picture.
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    try {
      set(AppStore(Api(await Browser.launch()))..start());
    } catch (error) {
      trouble.value = '$error';
    } finally {
      _busy = false;
    }
  }
}
