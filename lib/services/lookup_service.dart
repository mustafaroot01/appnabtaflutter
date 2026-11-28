import 'package:dio/dio.dart';
import '../config/api.dart';
import 'app_cache.dart';

class LookupService {
  final Dio _dio = createDio();

  Future<List<Map<String, dynamic>>> accountTypes({bool forceRefresh = false}) async {
    if (!forceRefresh && AppCache.instance.accountTypes != null) {
      return AppCache.instance.accountTypes!;
    }
    final res = await _dio.get('/account-types/active');
    final list = List<Map<String, dynamic>>.from(res.data);
    AppCache.instance.accountTypes = list;
    return list;
  }

  Future<List<Map<String, dynamic>>> governorates({bool forceRefresh = false}) async {
    if (!forceRefresh && AppCache.instance.governorates != null) {
      return AppCache.instance.governorates!;
    }
    final res = await _dio.get('/governorates/active');
    final list = List<Map<String, dynamic>>.from(res.data);
    AppCache.instance.governorates = list;
    return list;
  }

  Future<List<Map<String, dynamic>>> districts({
    int? governorateId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        governorateId != null &&
        AppCache.instance.districtsByGov.containsKey(governorateId)) {
      return AppCache.instance.districtsByGov[governorateId]!;
    }
    final res = await _dio.get('/districts/active', queryParameters: {
      if (governorateId != null) 'governorate_id': governorateId,
    });
    final list = List<Map<String, dynamic>>.from(res.data);
    if (governorateId != null) {
      AppCache.instance.districtsByGov[governorateId] = list;
    }
    return list;
  }
}
