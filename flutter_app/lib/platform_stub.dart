import 'package:flutter/widgets.dart';

class Browser {
  static final Map<String, String> stored = {};
  static String _hash = '';
  static VoidCallback? _changed;
  static String title = '', copied = '', opened = '', saved = '';
  static bool online = true, hidden = false, calm = true, isMac = true;

  static void start() {}
  static String get origin => 'http://127.0.0.1:8765';
  static String get hash => _hash;
  static set hash(String value) {
    if (value == _hash) return;
    _hash = value;
    _changed?.call();
  }

  static void onHash(VoidCallback call) => _changed = call;
  static String? read(String key) => stored[key];
  static void write(String key, String text) => stored[key] = text;
  static void drop(String key) => stored.remove(key);
  static List<String> keys() => [...stored.keys];
  static Future<bool> copy(String text) async {
    copied = text;
    return true;
  }

  static void save(String name, String text) => saved = text;
  static void open(String url) => opened = url;
  static void reload() {}
  static String day(DateTime at) => '${at.day}.${at.month}.${at.year}';
  static Widget video({required String id, required String title, required int start}) => SizedBox(key: ValueKey('video $id'));
}
