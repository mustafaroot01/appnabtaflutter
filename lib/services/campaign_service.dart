import '../config/api.dart';
import '../models/campaign.dart';
import 'app_cache.dart';
import 'disk_cache.dart';

class CampaignService {
  final _dio = createDio();

  /// الحملات النشطة (عامة).
  Future<List<Campaign>> active({bool forceRefresh = false}) async {
    if (!forceRefresh && AppCache.instance.activeCampaigns != null) {
      return AppCache.instance.activeCampaigns!;
    }
    try {
      final res = await _dio.get('/campaigns');
      final list = res.data['data'] as List;
      final campaigns = list.map((e) => Campaign.fromJson(e)).toList();
      AppCache.instance.activeCampaigns = campaigns;
      DiskCache.saveCampaigns(list);
      return campaigns;
    } catch (_) {
      return AppCache.instance.activeCampaigns ?? [];
    }
  }

  /// كل الحملات لصفحة الحملات: النشطة أولاً ثم المنتهية.
  Future<List<Campaign>> all({bool forceRefresh = false}) async {
    if (!forceRefresh && AppCache.instance.allCampaigns != null) {
      return AppCache.instance.allCampaigns!;
    }
    try {
      final res = await _dio.get('/campaigns', queryParameters: {'include_ended': 1});
      final list = res.data['data'] as List;
      final campaigns = list.map((e) => Campaign.fromJson(e)).toList();
      AppCache.instance.allCampaigns = campaigns;
      return campaigns;
    } catch (_) {
      return AppCache.instance.allCampaigns ?? [];
    }
  }

  Future<Campaign?> show(String slug) async {
    try {
      final res = await _dio.get('/campaigns/$slug');
      return Campaign.fromJson(res.data['data']);
    } catch (_) {
      return null;
    }
  }

  /// صفحة من المشاركين (الأحدث أولاً): (القائمة، الإجمالي، هل يوجد المزيد).
  Future<(List<CampaignParticipant>, int, bool)> participants(
    int campaignId, {
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final res = await _dio.get(
        '/campaigns/$campaignId/participants',
        queryParameters: {'page': page, 'per_page': perPage},
      );
      final list = (res.data['data'] as List)
          .map((e) => CampaignParticipant.fromJson(e))
          .toList();
      return (
        list,
        (res.data['total'] ?? list.length) as int,
        (res.data['has_more'] ?? false) as bool,
      );
    } catch (_) {
      return (<CampaignParticipant>[], 0, false);
    }
  }

  /// بعد الانضمام/الانسحاب نمسح القوائم المخزّنة حتى تتحدّث شارة "منضم".
  void _invalidateLists() {
    AppCache.instance.activeCampaigns = null;
    AppCache.instance.allCampaigns = null;
  }

  Future<void> join(int campaignId) async {
    await _dio.post('/citizen/campaigns/$campaignId/join');
    _invalidateLists();
  }

  Future<void> leave(int campaignId) async {
    await _dio.post('/citizen/campaigns/$campaignId/leave');
    _invalidateLists();
  }
}
