/// What the page needs from the browser. The Mac app does the same work itself.
library;

export 'platform_native.dart' if (dart.library.js_interop) 'platform_web.dart';
