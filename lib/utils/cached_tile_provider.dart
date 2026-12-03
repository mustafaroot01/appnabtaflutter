import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_map/flutter_map.dart';

/// مربعات الخريطة تُحفظ على الجهاز (30 يوماً، حتى 6000 مربع):
/// بعد أول فتح تظهر الخريطة فوراً حتى بإنترنت ضعيف أو بدون إنترنت.
final CacheManager mapTileCache = CacheManager(
  Config(
    'mapTilesV2',
    stalePeriod: const Duration(days: 30),
    maxNrOfCacheObjects: 6000,
  ),
);

/// خوادم الخرائط بالترتيب (كلها مجانية وبلا مفتاح).
/// إذا تعطّل خادم أو تأخر ننتقل للذي بعده تلقائياً، ونتجنّبه دقيقتين.
const List<String> kMapTileServers = [
  // ١. OSM بنمط HOT — أسماء عربية وسريع من العراق
  'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
  // ٢. OSM ألمانيا
  'https://tile.openstreetmap.de/{z}/{x}/{y}.png',
  // ٣. خادم OSM الرئيسي (أبطأ من العراق لكنه الأكثر ثباتاً)
  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
];

const _subdomains = ['a', 'b', 'c'];
const _timeout = Duration(seconds: 6);
const _cooldown = Duration(minutes: 2);

/// حالة كل خادم: عدد الإخفاقات المتتالية ووقت آخر إخفاق.
final Map<int, int> _failures = {};
final Map<int, DateTime> _lastFailure = {};

bool _isHealthy(int i) {
  final last = _lastFailure[i];
  if ((_failures[i] ?? 0) < 3 || last == null) return true;
  if (DateTime.now().difference(last) > _cooldown) {
    _failures[i] = 0; // انتهت فترة التجنّب — نعطيه فرصة جديدة
    return true;
  }
  return false;
}

/// الخوادم السليمة أولاً بترتيبها، ثم المتعطلة (كحل أخير بدل شاشة فارغة).
List<int> _serverOrder() {
  final all = List<int>.generate(kMapTileServers.length, (i) => i);
  return [...all.where(_isHealthy), ...all.where((i) => !_isHealthy(i))];
}

String _url(int server, TileCoordinates c) {
  final s = _subdomains[(c.x + c.y).abs() % _subdomains.length];
  return kMapTileServers[server]
      .replaceAll('{s}', s)
      .replaceAll('{z}', '${c.z}')
      .replaceAll('{x}', '${c.x}')
      .replaceAll('{y}', '${c.y}');
}

class CachedTileProvider extends TileProvider {
  CachedTileProvider({super.headers});

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _CachedTileImage(coordinates, headers);
}

@immutable
class _CachedTileImage extends ImageProvider<_CachedTileImage> {
  final TileCoordinates coords;
  final Map<String, String> headers;

  const _CachedTileImage(this.coords, this.headers);

  /// مفتاح الحفظ لا يعتمد على الخادم: أي خادم جلب المربع يُحفظ تحت نفس المفتاح.
  String get _key => 'tile/${coords.z}/${coords.x}/${coords.y}';

  @override
  Future<_CachedTileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_CachedTileImage>(this);

  @override
  ImageStreamCompleter loadImage(_CachedTileImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    // ١) من الجهاز مباشرة إن وُجد
    final cached = await mapTileCache.getFileFromCache(_key);
    if (cached != null) {
      return decode(await ui.ImmutableBuffer.fromUint8List(await cached.file.readAsBytes()));
    }

    // ٢) من الخوادم بالترتيب، مع مهلة لكل خادم
    Object? lastError;
    for (final server in _serverOrder()) {
      try {
        final file = await mapTileCache
            .getSingleFile(_url(server, coords), key: _key, headers: headers)
            .timeout(_timeout);
        final bytes = await file.readAsBytes();
        _failures[server] = 0;
        return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
      } catch (e) {
        lastError = e;
        _failures[server] = (_failures[server] ?? 0) + 1;
        _lastFailure[server] = DateTime.now();
      }
    }
    throw lastError ?? StateError('map tile unavailable');
  }

  @override
  bool operator ==(Object other) => other is _CachedTileImage && other._key == _key;

  @override
  int get hashCode => _key.hashCode;
}
