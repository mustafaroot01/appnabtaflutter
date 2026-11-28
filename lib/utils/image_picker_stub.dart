import 'dart:typed_data';

class PickedImage {
  final Uint8List bytes;
  final String name;
  const PickedImage(this.bytes, this.name);
}

Future<PickedImage?> pickImage() async => throw UnsupportedError('No implementation');
