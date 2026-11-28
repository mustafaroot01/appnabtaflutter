import 'package:geolocator/geolocator.dart';

/// موقع المستخدم الحالي (أندرويد/آيفون).
/// - إن كان لدى الجهاز موقع حديث (آخر دقيقتين) نُرجعه فوراً بدل انتظار GPS.
/// - وإلا نطلب قراءة دقيقة خلال 10 ثوانٍ، وعند انتهاء المهلة نرجع لآخر موقع معروف.
Future<({double lat, double lng})?> getCurrentLocation() async {
  try {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
    }
    if (permission == LocationPermission.deniedForever) return null;

    final last = await Geolocator.getLastKnownPosition();
    if (last != null && DateTime.now().difference(last.timestamp) < const Duration(minutes: 2)) {
      return (lat: last.latitude, lng: last.longitude);
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      return (lat: pos.latitude, lng: pos.longitude);
    } catch (_) {
      // انتهت المهلة: نستخدم آخر موقع معروف إن وُجد
      return last == null ? null : (lat: last.latitude, lng: last.longitude);
    }
  } catch (_) {
    return null;
  }
}
