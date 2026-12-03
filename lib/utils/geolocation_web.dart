import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

/// الموقع الحالي من المتصفح.
///
/// على الويب نحاول مرتين حتى يعمل على الهاتف والحاسبة:
/// 1) دقة عالية (GPS) مع قبول موقع حديث محفوظ (آخر دقيقة) — سريع على الهواتف.
/// 2) إن انتهت المهلة أو تعذّرت الدقة العالية (شائع على الحاسبات بلا GPS):
///    دقة عادية (Wi‑Fi/الشبكة) مع قبول موقع محفوظ حتى 10 دقائق.
/// إن رفض المستخدم الإذن نتوقف فوراً (لا فائدة من المحاولة الثانية).
/// يُرجع null عند الرفض أو الفشل، أو إن كانت الصفحة غير آمنة (الموقع يتطلب HTTPS).
Future<({double lat, double lng})?> getCurrentLocation() async {
  if (!web.window.isSecureContext) return null;

  final first = await _request(highAccuracy: true, timeoutMs: 8000, maxAgeMs: 60000);
  if (first.pos != null) return first.pos;
  if (first.denied) return null;

  final second = await _request(highAccuracy: false, timeoutMs: 10000, maxAgeMs: 600000);
  return second.pos;
}

/// طلب واحد من واجهة المتصفح. `denied` = رفض المستخدم الإذن (الخطأ رقم 1).
Future<({({double lat, double lng})? pos, bool denied})> _request({
  required bool highAccuracy,
  required int timeoutMs,
  required int maxAgeMs,
}) {
  final completer = Completer<({({double lat, double lng})? pos, bool denied})>();

  void done(({double lat, double lng})? pos, {bool denied = false}) {
    if (!completer.isCompleted) completer.complete((pos: pos, denied: denied));
  }

  try {
    web.window.navigator.geolocation.getCurrentPosition(
      (web.GeolocationPosition p) {
        done((lat: p.coords.latitude, lng: p.coords.longitude));
      }.toJS,
      (web.GeolocationPositionError e) {
        done(null, denied: e.code == 1);
      }.toJS,
      web.PositionOptions(
        enableHighAccuracy: highAccuracy,
        timeout: timeoutMs,
        maximumAge: maxAgeMs,
      ),
    );
  } catch (_) {
    done(null);
  }

  // احتياط إن لم يستدعِ المتصفح أياً من الدالتين
  return completer.future.timeout(
    Duration(milliseconds: timeoutMs + 2000),
    onTimeout: () => (pos: null, denied: false),
  );
}
