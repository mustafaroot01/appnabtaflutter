import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

/// يجلب الموقع الجغرافي الحالي من المتصفح (GPS).
/// يُرجع (lat, lng) عند النجاح، أو null عند الرفض/الفشل/انتهاء المهلة.
Future<({double lat, double lng})?> getCurrentLocation() {
  final completer = Completer<({double lat, double lng})?>();

  void done(({double lat, double lng})? v) {
    if (!completer.isCompleted) completer.complete(v);
  }

  try {
    web.window.navigator.geolocation.getCurrentPosition(
      (web.GeolocationPosition pos) {
        done((lat: pos.coords.latitude, lng: pos.coords.longitude));
      }.toJS,
      (web.GeolocationPositionError _) {
        done(null);
      }.toJS,
      web.PositionOptions(enableHighAccuracy: true, timeout: 10000, maximumAge: 0),
    );
  } catch (_) {
    done(null);
  }

  return completer.future.timeout(const Duration(seconds: 12), onTimeout: () => null);
}
