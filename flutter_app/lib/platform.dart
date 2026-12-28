/// What the page needs from the browser. Tests use a stand-in that lives in memory.
library;

export 'platform_stub.dart' if (dart.library.js_interop) 'platform_web.dart';
