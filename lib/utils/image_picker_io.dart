import 'dart:typed_data';
import 'package:image_picker/image_picker.dart' as ip;

class PickedImage {
  final Uint8List bytes;
  final String name;
  const PickedImage(this.bytes, this.name);
}

Future<PickedImage?> pickImage() async {
  final picker = ip.ImagePicker();
  final xFile = await picker.pickImage(source: ip.ImageSource.gallery, imageQuality: 85);
  if (xFile == null) return null;
  final bytes = await xFile.readAsBytes();
  return PickedImage(bytes, xFile.name);
}
