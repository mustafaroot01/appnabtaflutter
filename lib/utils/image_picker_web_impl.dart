import 'dart:async';
import 'dart:typed_data';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

class PickedImage {
  final Uint8List bytes;
  final String name;
  const PickedImage(this.bytes, this.name);
}

Future<PickedImage?> pickImage() {
  final completer = Completer<PickedImage?>();
  final input = web.document.createElement('input') as web.HTMLInputElement;
  input.type = 'file';
  input.accept = 'image/*';
  input.style.position = 'fixed';
  input.style.top = '-9999px';
  input.style.opacity = '0';
  web.document.body!.append(input);

  void done([PickedImage? result]) {
    if (completer.isCompleted) return;
    try { input.remove(); } catch (_) {}
    completer.complete(result);
  }

  input.addEventListener('change', (web.Event _) {
    final files = input.files;
    if (files == null || files.length == 0) { done(); return; }

    final file = files.item(0)!;
    final reader = web.FileReader();
    reader.onload = (web.Event _) {
      final result = reader.result;
      if (result == null) { done(); return; }
      done(PickedImage((result as JSArrayBuffer).toDart.asUint8List(), file.name));
    }.toJS;
    reader.onerror = ((web.Event _) => done()).toJS;
    reader.readAsArrayBuffer(file);
  }.toJS);

  // click() must run synchronously from user gesture — no Future.delayed
  input.click();

  return completer.future;
}
