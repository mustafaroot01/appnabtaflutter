export 'geolocation_stub.dart'
    if (dart.library.js_interop) 'geolocation_web.dart'
    if (dart.library.io) 'geolocation_io.dart';
