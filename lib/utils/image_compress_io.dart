import 'dart:typed_data';
import 'package:flutter_image_compress/flutter_image_compress.dart';

Future<Uint8List> compressImage(
  Uint8List bytes, {
  int maxDimension = 1280,
  double quality = 0.8,
}) async {
  try {
    final result = await FlutterImageCompress.compressWithList(
      bytes,
      minWidth: maxDimension,
      minHeight: maxDimension,
      quality: (quality * 100).round(),
      format: CompressFormat.jpeg,
    );
    return result;
  } catch (_) {
    return bytes;
  }
}
