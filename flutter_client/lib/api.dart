// Use the browser transport only when compiled for web.
export 'api_native.dart' if (dart.library.js_interop) 'api_web.dart';
