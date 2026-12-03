import 'package:flutter/foundation.dart';
import '../models/campaign.dart';
import '../models/hero_entry.dart';
import '../models/plant.dart';
import 'disk_cache.dart';

/// مخزن مؤقت تفاعلي بالذاكرة (SWR Cache) لمنع إعادة التحميل عند التنقّل
/// وتحديث الشاشات لحظياً (Real-time) عند الإضافة أو الحذف أو الإبلاغ.
class AppCache extends ChangeNotifier {
  AppCache._();
  static final AppCache instance = AppCache._();

  List<Plant>? myPlants;
  List<String>? banners;
  List<Map<String, dynamic>>? categories;
  List<Map<String, dynamic>>? governorates;
  final Map<int, List<Map<String, dynamic>>> districtsByGov = {};
  List<Map<String, dynamic>>? accountTypes;
  List<Campaign>? activeCampaigns;

  /// كل الحملات (النشطة + المنتهية) لصفحة الحملات.
  List<Campaign>? allCampaigns;
  List<HeroEntry>? heroes;

  /// ترتيبي ونقاطي (حتى لو كنت خارج أفضل 25).
  HeroEntry? myStanding;
  List<Map<String, dynamic>>? defaultMapPlants;
  ({double lat, double lng})? lastLocation;

  void setMyPlants(List<Plant> plants) {
    myPlants = plants;
    notifyListeners();
  }

  /// إضافة نبتة جديدة فورياً في أعلى القائمة وعلى الخريطة.
  void prependMyPlant(Plant plant) {
    if (myPlants != null) {
      myPlants = [plant, ...myPlants!.where((p) => p.id != plant.id)];
    } else {
      myPlants = [plant];
    }
    if (defaultMapPlants != null) {
      final exists = defaultMapPlants!.any((p) => p['id'] == plant.id);
      if (!exists) {
        defaultMapPlants = [
          {
            'id': plant.id,
            'name': plant.name,
            'type': plant.type,
            'description': plant.description,
            'planting_date': plant.plantingDate,
            'age_label': plant.ageLabel,
            'image': plant.image,
            'images': plant.images,
            'category': plant.category?['name'],
            'color': plant.category?['color'],
            'campaign': plant.campaign?['title'],
            'likes_count': 0,
            'is_liked': false,
            'lat': plant.latitude,
            'lng': plant.longitude,
          },
          ...defaultMapPlants!,
        ];
      }
    }
    notifyListeners();
  }

  /// حذف نبتة فورياً من القائمة والخريطة.
  void removeMyPlant(int plantId) {
    myPlants = myPlants?.where((p) => p.id != plantId).toList();
    defaultMapPlants =
        defaultMapPlants?.where((p) => p['id'] != plantId).toList();
    notifyListeners();
  }

  /// زيادة عدّاد البلاغات فورياً إن وُجدت النبتة بالذاكرة.
  void incrementPlantReport(int plantId) {
    if (myPlants != null) {
      myPlants = myPlants!.map((p) {
        if (p.id != plantId) return p;
        return Plant(
          id: p.id,
          name: p.name,
          type: p.type,
          description: p.description,
          plantingDate: p.plantingDate,
          ageLabel: p.ageLabel,
          latitude: p.latitude,
          longitude: p.longitude,
          image: p.image,
          images: p.images,
          status: p.status,
          wateringsCount: p.wateringsCount,
          reportsCount: p.reportsCount + 1,
          category: p.category,
          governorate: p.governorate,
          campaign: p.campaign,
          owner: p.owner,
          createdAt: p.createdAt,
        );
      }).toList();
    }
    notifyListeners();
  }

  /// بعد حظر مستخدم: إخفاء نباتاته من الخريطة وإزالته من الأبطال فوراً.
  void hideOwner(int citizenId) {
    defaultMapPlants = defaultMapPlants?.where((p) => p['owner_id'] != citizenId).toList();
    heroes = heroes?.where((h) => h.id != citizenId).toList();
    notifyListeners();
  }

  /// مسح بيانات المستخدم الخاصة عند تسجيل الخروج.
  void clearUserSpecific() {
    myPlants = null;
    // حالة "منضم" خاصة بالمستخدم — نعيد جلب الحملات بعد الخروج.
    activeCampaigns = null;
    allCampaigns = null;
    myStanding = null;
    DiskCache.clearUserSpecific();
    notifyListeners();
  }
}
