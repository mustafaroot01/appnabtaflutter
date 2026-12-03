import '../config/api.dart';
import 'app_cache.dart';
import 'disk_cache.dart';

class BannerService {
  final _dio = createDio();

  /// البنرات المفعّلة لعرضها كسلايدر أعلى الصفحة الرئيسية.
  Future<List<String>> active({bool forceRefresh = false}) async {
    if (!forceRefresh && AppCache.instance.banners != null) {
      return AppCache.instance.banners!;
    }
    try {
      final res = await _dio.get('/banners');
      final list = res.data as List;
      final urls = list
          .map((e) => (e['url'] ?? '').toString())
          .where((u) => u.isNotEmpty)
          .toList();
      AppCache.instance.banners = urls;
      DiskCache.saveBanners(urls);
      return urls;
    } catch (_) {
      return AppCache.instance.banners ?? [];
    }
  }
}
