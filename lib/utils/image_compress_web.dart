import 'dart:async';
import 'dart:typed_data';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

/// يضغط صورة (bytes) داخل المتصفح باستخدام canvas:
/// - يصغّر الأبعاد بحيث لا يتجاوز أطول ضلع [maxDimension]
/// - يصدّرها JPEG بجودة [quality]
/// يرجع bytes مضغوطة بصيغة JPEG. عند الفشل يرجع البايتات الأصلية.
Future<Uint8List> compressImage(
  Uint8List bytes, {
  int maxDimension = 1280,
  double quality = 0.8,
}) async {
  final completer = Completer<Uint8List>();

  try {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'image/*'),
    );
    final url = web.URL.createObjectURL(blob);
    final img = web.HTMLImageElement();

    img.onload = (web.Event _) {
      try {
        var w = img.naturalWidth;
        var h = img.naturalHeight;

        if (w > maxDimension || h > maxDimension) {
          if (w >= h) {
            h = (h * maxDimension / w).round();
            w = maxDimension;
          } else {
            w = (w * maxDimension / h).round();
            h = maxDimension;
          }
        }

        final canvas = web.HTMLCanvasElement();
        canvas.width = w;
        canvas.height = h;
        final ctx = canvas.context2D;
        ctx.drawImage(img, 0, 0, w.toDouble(), h.toDouble());

        web.URL.revokeObjectURL(url);

        canvas.toBlob(
          (web.Blob? out) {
            if (out == null) {
              completer.complete(bytes);
              return;
            }
            final reader = web.FileReader();
            reader.onload = (web.Event _) {
              final result = reader.result;
              if (result != null) {
                final buffer = result as JSArrayBuffer;
                completer.complete(buffer.toDart.asUint8List());
              } else {
                completer.complete(bytes);
              }
            }.toJS;
            reader.onerror = ((web.Event _) => completer.complete(bytes)).toJS;
            reader.readAsArrayBuffer(out);
          }.toJS,
          'image/jpeg',
          quality.toJS,
        );
      } catch (_) {
        completer.complete(bytes);
      }
    }.toJS;

    img.onerror = (web.Event _) {
      web.URL.revokeObjectURL(url);
      completer.complete(bytes);
    }.toJS;

    img.src = url;
  } catch (_) {
    completer.complete(bytes);
  }

  // أمان: لو تعطّل المتصفح لأي سبب، أرجع البايتات الأصلية بدل التعليق
  return completer.future.timeout(
    const Duration(seconds: 8),
    onTimeout: () => bytes,
  );
}
