import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/campaign.dart';
import '../models/hero_entry.dart';
import '../models/plant.dart';
import 'app_cache.dart';

/// تخزين بيانات الرئيسية على الجهاز بين مرات فتح التطبيق.
///
/// عند الإقلاع نقرأ آخر نسخة محفوظة فتظهر الرئيسية فوراً (الحملات، البنرات،
/// المدونة، ترتيبي، نباتاتي)، ثم تُحدَّث من الخادم بالخلفية. نحفظ ردّ الخادم
/// الخام (JSON) كما هو حتى لا نحتاج تحويلاً عكسياً للنماذج.
class DiskCache {
  DiskCache._();

  static const _campaigns = 'dc_campaigns';
  static const _banners = 'dc_banners';
  static const _posts = 'dc_posts';
  static const _leaderboard = 'dc_leaderboard';
  static const _myPlants = 'dc_my_plants';
  static const _lastLoc = 'dc_last_location';

  static SharedPreferences? _prefs;

  /// المنشورات المحفوظة (تقرؤها خدمة المدونة عند الإقلاع).
  static List<Map<String, dynamic>>? posts;

  /// يُستدعى مرة عند الإقلاع قبل رسم الواجهة — يملأ AppCache من الجهاز.
  static Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      final cache = AppCache.instance;

      final c = _read(p, _campaigns);
      if (c is List) cache.activeCampaigns = c.map((e) => Campaign.fromJson(Map<String, dynamic>.from(e))).toList();

      final b = _read(p, _banners);
      if (b is List) cache.banners = b.map((e) => e.toString()).toList();

      final ps = _read(p, _posts);
      if (ps is List) posts = ps.map((e) => Map<String, dynamic>.from(e as Map)).toList();

      final lb = _read(p, _leaderboard);
      if (lb is Map) {
        final data = (lb['data'] as List?) ?? [];
        cache.heroes = data.map((e) => HeroEntry.fromJson(Map<String, dynamic>.from(e))).toList();
        final me = lb['me'];
        cache.myStanding = me is Map
            ? HeroEntry.fromJson(Map<String, dynamic>.from(me))
            : cache.heroes!.where((e) => e.isMe).firstOrNull;
      }

      // آخر موقع معروف: تفتح الخريطة عليه فوراً بدل انتظار GPS
      final ll = _read(p, _lastLoc);
      if (ll is Map && ll['lat'] is num && ll['lng'] is num) {
        cache.lastLocation = (lat: (ll['lat'] as num).toDouble(), lng: (ll['lng'] as num).toDouble());
      }

      // نباتاتي خاصة بالمستخدم — فقط إن كان مسجلاً دخوله
      if (p.getString('auth_token') != null) {
        final mp = _read(p, _myPlants);
        if (mp is List) cache.myPlants = mp.map((e) => Plant.fromJson(Map<String, dynamic>.from(e))).toList();
      }
    } catch (_) {
      // ملف تالف أو صيغة قديمة: نتجاهله ونكمل من الخادم
    }
  }

  static Object? _read(SharedPreferences p, String key) {
    final s = p.getString(key);
    if (s == null) return null;
    try {
      return jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _write(String key, Object? value) async {
    try {
      final p = _prefs ??= await SharedPreferences.getInstance();
      await p.setString(key, jsonEncode(value));
    } catch (_) {}
  }

  static Future<void> saveCampaigns(List raw) => _write(_campaigns, raw);
  static Future<void> saveBanners(List<String> urls) => _write(_banners, urls);
  static Future<void> savePosts(List raw) => _write(_posts, raw);
  static Future<void> saveLeaderboard(Map raw) => _write(_leaderboard, raw);
  static void saveLastLocation(({double lat, double lng}) loc) {
    try {
      _prefs?.setString(_lastLoc, jsonEncode({'lat': loc.lat, 'lng': loc.lng}));
    } catch (_) {}
  }

  static Future<void> saveMyPlants(List raw) => _write(_myPlants, raw);

  /// عند تسجيل الخروج: نحذف ما يخص المستخدم (نباتاتي وترتيبي وحالة "منضم").
  static Future<void> clearUserSpecific() async {
    try {
      final p = _prefs ??= await SharedPreferences.getInstance();
      await p.remove(_myPlants);
      await p.remove(_leaderboard);
      await p.remove(_campaigns);
    } catch (_) {}
  }
}
