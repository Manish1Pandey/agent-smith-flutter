import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:web/web.dart' as web;

@JS('Date')
extension type _Date._(JSObject _) implements JSObject {
  external _Date(num at);
  external String toLocaleDateString(String language, JSAny options);
}

class Browser {
  /// The course uses the address itself (#lesson/step), so Flutter must leave it alone.
  static Future<void> start() async => setUrlStrategy(null);

  // A browser opens the page only when the course runs already.
  static bool get isApp => false;
  static VoidCallback? onReload;
  static Future<String> launch() async => origin;
  static String get startHint => 'Double-click start.command, then press the button again. Your code is still here.';

  static String get origin => web.window.location.origin;
  static String get hash => Uri.decodeComponent(web.window.location.hash.replaceFirst('#', ''));
  static set hash(String value) => web.window.location.hash = value;
  static void onHash(VoidCallback call) => web.window.addEventListener('hashchange', ((web.Event _) => call()).toJS);

  static set title(String text) => web.document.title = text;
  static bool get online => web.window.navigator.onLine;
  static bool get hidden => web.document.hidden;
  static bool get calm => web.window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  static bool get isMac => web.window.navigator.platform.contains('Mac');

  // In a private window the storage may refuse. The page still works then.
  static String? read(String key) {
    try {
      return web.window.localStorage.getItem(key);
    } catch (_) {
      return null;
    }
  }

  static void write(String key, String text) {
    try {
      web.window.localStorage.setItem(key, text);
    } catch (_) {}
  }

  static void drop(String key) {
    try {
      web.window.localStorage.removeItem(key);
    } catch (_) {}
  }

  static List<String> keys() {
    try {
      final all = web.window.localStorage;
      return [for (var i = 0; i < all.length; i++) all.key(i)!];
    } catch (_) {
      return const [];
    }
  }

  static Future<bool> copy(String text) async {
    try {
      await web.window.navigator.clipboard.writeText(text).toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  static void save(String name, String text) {
    final url = web.URL.createObjectURL(web.Blob([text.toJS].toJS, web.BlobPropertyBag(type: 'application/json')));
    (web.document.createElement('a') as web.HTMLAnchorElement)
      ..href = url
      ..download = name
      ..click();
    Future.delayed(const Duration(seconds: 1), () => web.URL.revokeObjectURL(url));
  }

  static void open(String url) => web.window.open(url, '_blank', 'noopener,noreferrer');
  static void reload() => web.window.location.reload();

  /// A date the way this browser writes it.
  static String day(DateTime at) => _Date(at.millisecondsSinceEpoch).toLocaleDateString(web.window.navigator.language, {'day': 'numeric', 'month': 'long', 'year': 'numeric'}.jsify()!);

  static Widget video({required String id, required String title, required int start}) => HtmlElementView.fromTagName(
        key: ValueKey('video $id'),
        tagName: 'iframe',
        onElementCreated: (element) {
          (element as web.HTMLIFrameElement)
            ..title = title
            ..allow = 'autoplay; encrypted-media; fullscreen; picture-in-picture'
            ..referrerPolicy = 'strict-origin-when-cross-origin'
            ..allowFullscreen = true
            ..src = 'https://www.youtube-nocookie.com/embed/$id?autoplay=1&rel=0&start=$start';
          element.style
            ..border = '0'
            ..width = '100%'
            ..height = '100%'
            ..borderRadius = '12px'
            ..background = '#000';
          Future.delayed(const Duration(milliseconds: 150), () => (element as web.HTMLElement).focus());
        },
      );
}
