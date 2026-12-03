import '../config/api.dart';
import '../models/hero_entry.dart';
import 'app_cache.dart';
import 'disk_cache.dart';

class LeaderboardService {
  final _dio = createDio();

  /// أبطال التشجير — أعلى 25 مستخدماً حسب النقاط.
  /// فلاتر اختيارية: محافظة معيّنة، أو نشاط هذا الشهر فقط.
  /// (نخزّن النتيجة الافتراضية فقط — بدون فلاتر.)
  Future<List<HeroEntry>> heroes({
    bool forceRefresh = false,
    int? governorateId,
    bool thisMonth = false,
  }) async {
    final isDefault = governorateId == null && !thisMonth;
    if (isDefault && !forceRefresh && AppCache.instance.heroes != null) {
      return AppCache.instance.heroes!;
    }
    try {
      final res = await _dio.get('/leaderboard', queryParameters: {
        'governorate_id': ?governorateId,
        if (thisMonth) 'period': 'month',
      });
      final list = res.data['data'] as List;
      final items = list.map((e) => HeroEntry.fromJson(e)).toList();
      if (isDefault) {
        AppCache.instance.heroes = items;
        DiskCache.saveLeaderboard({'data': list, 'me': res.data['me']});
        final me = res.data['me'];
        // الخوادم الأقدم لا ترسل "me": نأخذ ترتيبي من القائمة إن كنت ضمنها
        AppCache.instance.myStanding = me is Map
            ? HeroEntry.fromJson(Map<String, dynamic>.from(me))
            : items.where((e) => e.isMe).firstOrNull;
      }
      return items;
    } catch (_) {
      return isDefault ? (AppCache.instance.heroes ?? []) : [];
    }
  }

  /// ترتيبي ونقاطي في الترتيب العام (null إن لم أزرع بعد أو لم أسجّل دخولاً).
  Future<HeroEntry?> myStanding({bool forceRefresh = false}) async {
    if (!forceRefresh && AppCache.instance.myStanding != null) return AppCache.instance.myStanding;
    await heroes(forceRefresh: true);
    return AppCache.instance.myStanding;
  }
}
