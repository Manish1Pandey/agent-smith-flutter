import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The Mac app does itself what a browser does for the page. Without [attach], as in the tests, all of it stays in memory.
class Browser {
  static final Map<String, String> stored = {};
  static String _hash = '';
  static VoidCallback? _changed;
  static String _title = '', copied = '', opened = '', saved = '';
  static bool online = true, calm = true, isMac = true;

  static const _mac = MethodChannel('agentmaster/mac');
  static bool _attached = false;
  static String _folder = '', _language = '';
  static File? _file;
  static Process? _course;
  static final List<String> _past = [], _next = [];

  /// Called by the menu, to begin again as a browser does with Reload.
  static VoidCallback? onReload;

  /// True in the Mac app: there the course must be started first.
  static bool get isApp => _attached;
  static String get startHint => _attached ? 'Press ⌘R to start it again. Your code is still here.' : 'Double-click start.command, then press the button again. Your code is still here.';

  static Future<void> start() async {
    if (!Platform.isMacOS) return;
    _attached = true;
    final told = (await _mac.invokeMapMethod<String, Object?>('about'))!;
    _folder = '${told['folder'] ?? ''}';
    _language = '${told['language'] ?? 'en'}';
    calm = told['calm'] == true;
    _mac.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'online':
          online = call.arguments == true;
        case 'back':
          _step(_past, _next);
        case 'forward':
          _step(_next, _past);
        case 'map':
          hash = '';
        case 'reload':
          reload();
      }
    });
    _file = File('${Platform.environment['HOME']}/Library/Application Support/AgentMaster/page.json');
    try {
      stored.addAll((jsonDecode(_file!.readAsStringSync()) as Map).cast<String, String>());
    } catch (_) {} // the first start, or a damaged file: the page begins without drafts
    AppLifecycleListener(onExitRequested: () async {
      await _stop();
      return AppExitResponse.exit;
    });
  }

  /// Starts the course of the folder this app was made from, or finds the one that runs already. Gives its address.
  static Future<String> launch() async {
    await _stop();
    final python = '$_folder/.venv/bin/python';
    if (_folder.isEmpty || !File('$_folder/tools/setup.py').existsSync()) {
      throw 'The course was not found in ${_folder.isEmpty ? 'any folder' : _folder}.\n\nIf the folder is still there, allow AgentMaster to read it: System Settings, Privacy & Security, Files & Folders. If it was moved, run tools/install_mac_app.sh in the new place.';
    }
    if (!File(python).existsSync()) throw 'The course is not set up yet. Double-click setup.command in $_folder, and then try again.';
    final process = _course = await Process.start(python, ['-u', 'tools/setup.py', '--start', '--no-page'],
        workingDirectory: _folder, environment: {'PATH': '/opt/homebrew/bin:/usr/local/bin:${Platform.environment['PATH'] ?? '/usr/bin:/bin'}'});
    final address = Completer<String>(), said = <String>[];
    void hear(String text) {
      said.add(text);
      if (said.length > 12) said.removeAt(0);
      final found = RegExp(r'^PAGE (http://127\.0\.0\.1:\d+)$').firstMatch(text);
      if (found != null && !address.isCompleted) address.complete(found[1]!);
    }

    const lines = LineSplitter(), letters = Utf8Decoder(allowMalformed: true);
    final out = process.stdout.transform(letters).transform(lines).listen(hear).asFuture<void>();
    final faults = process.stderr.transform(letters).transform(lines).listen(hear).asFuture<void>();
    unawaited(process.exitCode.then((_) async {
      await Future.wait([out, faults]);
      if (identical(_course, process)) _course = null;
      if (!address.isCompleted) address.completeError(said.where((l) => l.trim().isNotEmpty).join('\n'));
    }));
    return address.future.timeout(const Duration(minutes: 3), onTimeout: () => throw 'The course did not start within three minutes.');
  }

  static Future<void> _stop() async {
    final process = _course;
    _course = null;
    if (process == null || !process.kill()) return;
    await process.exitCode.timeout(const Duration(seconds: 12), onTimeout: () => 0);
  }

  static String get origin => 'http://127.0.0.1:8765';
  static bool get hidden => const [AppLifecycleState.hidden, AppLifecycleState.paused].contains(WidgetsBinding.instance.lifecycleState);

  static String get title => _title;
  static set title(String text) {
    _title = text;
    if (_attached) _mac.invokeMethod<void>('title', text);
  }

  static String get hash => _hash;
  static set hash(String value) {
    if (value == _hash) return;
    _past.add(_hash);
    _next.clear();
    _hash = value;
    _changed?.call();
  }

  static void _step(List<String> from, List<String> to) {
    if (from.isEmpty) return;
    to.add(_hash);
    _hash = from.removeLast();
    _changed?.call();
  }

  static void onHash(VoidCallback call) => _changed = call;

  static String? read(String key) => stored[key];
  static void write(String key, String text) {
    stored[key] = text;
    _keep();
  }

  static void drop(String key) {
    stored.remove(key);
    _keep();
  }

  static List<String> keys() => [...stored.keys];

  /// Written beside the old file first, so a crash never leaves half of it.
  static void _keep() {
    final file = _file;
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      File('${file.path}.new')
        ..writeAsStringSync(jsonEncode(stored), flush: true)
        ..renameSync(file.path);
    } on FileSystemException catch (_) {} // a full disk: the page still works, as in a private window
  }

  static Future<bool> copy(String text) async {
    copied = text;
    if (!_attached) return true;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      return true;
    } catch (_) {
      return false;
    }
  }

  static void save(String name, String text) {
    saved = text;
    if (_attached) _mac.invokeMethod<void>('save', {'name': name, 'text': text});
  }

  static void open(String url) {
    opened = url;
    if (_attached) _mac.invokeMethod<void>('open', url);
  }

  static void reload() => onReload?.call();

  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  static String day(DateTime at) => _language.startsWith('en-US') ? '${_months[at.month - 1]} ${at.day}, ${at.year}' : '${at.day} ${_months[at.month - 1]} ${at.year}';

  static Widget video({required String id, required String title, required int start}) => _attached
      ? AppKitView(key: ValueKey('video $id'), viewType: 'agentmaster/video', creationParams: {'id': id, 'title': title, 'start': start}, creationParamsCodec: const StandardMessageCodec())
      : SizedBox(key: ValueKey('video $id'));
}
