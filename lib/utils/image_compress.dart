export 'image_compress_stub.dart'
    if (dart.library.js_interop) 'image_compress_web.dart'
    if (dart.library.io) 'image_compress_io.dart';
