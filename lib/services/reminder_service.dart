import 'dart:ui' show Color;
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/plant.dart';

/// تذكير السقي: إشعار محلي يُجدول على الجهاز (لا يحتاج خادماً).
///
/// المنطق: لكل نبتة معتمدة، موعد السقي التالي = آخر سقية + 24 ساعة.
/// نجدول التذكير عند أقرب موعد، ضمن ساعات النهار فقط (9 صباحاً – 9 مساءً)،
/// ثم تذكيرين احتياطيين بعده بيوم ويومين إن لم يُفتح التطبيق.
/// كل فتح للتطبيق أو سقي يعيد الجدولة من جديد حسب الحالة الحالية.
class ReminderService {
  ReminderService._();
  static final instance = ReminderService._();

  static const _prefKey = 'watering_reminder_enabled';
  static const _ids = [7001, 7002, 7003];
  static const _channelId = 'watering_reminders';

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  List<Plant>? _lastPlants;

  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> init() async {
    if (_ready || !supported) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_leaf'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefKey) ?? true;
  }

  /// تفعيل/إيقاف التذكير. عند التفعيل نطلب صلاحية الإشعارات (أندرويد 13+ وآيفون).
  /// يرجع false إن رفض المستخدم الصلاحية.
  Future<bool> setEnabled(bool on) async {
    final prefs = await SharedPreferences.getInstance();
    if (!on) {
      await prefs.setBool(_prefKey, false);
      await _cancelAll();
      return true;
    }
    final granted = await requestPermission();
    await prefs.setBool(_prefKey, granted);
    if (granted && _lastPlants != null) await reschedule(_lastPlants!);
    return granted;
  }

  Future<bool> requestPermission() async {
    await init();
    if (!_ready) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return await ios.requestPermissions(alert: true, sound: true, badge: false) ?? false;
    return false;
  }

  /// نطلب صلاحية الإشعارات مرة واحدة فقط (أول مرة تكون عند المستخدم نبتة معتمدة).
  Future<void> askOnce() async {
    if (!supported) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('watering_reminder_asked') ?? false) return;
    await prefs.setBool('watering_reminder_asked', true);
    if (!await isEnabled()) return;
    final granted = await requestPermission();
    if (!granted) await prefs.setBool(_prefKey, false);
    if (granted && _lastPlants != null) await reschedule(_lastPlants!);
  }

  Future<void> _cancelAll() async {
    if (!_ready) return;
    for (final id in _ids) {
      await _plugin.cancel(id: id);
    }
  }

  /// يقرّب الموعد إلى ساعات النهار: قبل 9 صباحاً → 9 صباحاً، بعد 9 مساءً → 9 صباح اليوم التالي.
  static DateTime _daytime(DateTime t) {
    if (t.hour < 9) return DateTime(t.year, t.month, t.day, 9);
    if (t.hour >= 21) return DateTime(t.year, t.month, t.day + 1, 9);
    return t;
  }

  /// يعيد جدولة التذكيرات حسب حالة نباتاتي الحالية.
  Future<void> reschedule(List<Plant> plants) async {
    _lastPlants = plants;
    if (!supported) return;
    try {
      await init();
      await _cancelAll();
      if (!await isEnabled()) return;

      final approved = plants.where((p) => p.status == 'approved' && p.wateringKnown).toList();
      if (approved.isEmpty) return;

      final now = DateTime.now();
      // موعد كل نبتة: آخر سقية + 24 ساعة (أو الآن إن لم تُسقَ بعد)
      final dueTimes = approved
          .map((p) => p.lastWateredAt == null ? now : p.lastWateredAt!.add(const Duration(hours: 24)))
          .toList()
        ..sort();

      // أول تذكير: أقرب موعد، لكن ليس قبل ساعة من الآن (حتى لا نزعج من فتح التطبيق للتو)
      var first = dueTimes.first;
      final minFirst = now.add(const Duration(hours: 1));
      if (first.isBefore(minFirst)) first = minFirst;
      first = _daytime(first);

      // عدد النباتات التي ستحتاج سقياً عند موعد التذكير الأول
      final dueCount = dueTimes.where((d) => !d.isAfter(first)).length;
      final name = approved.length == 1 ? approved.first.name : null;

      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'تذكير السقي',
          channelDescription: 'تذكير بسقي نباتاتك كل 24 ساعة',
          importance: Importance.high,
          priority: Priority.high,
          color: const Color(0xFF1E6A3B),
          icon: 'ic_stat_leaf',
        ),
        iOS: const DarwinNotificationDetails(),
      );

      final body = name != null
          ? 'نبتة «$name» بانتظار سقيتها اليوم — كل سقية تقرّبك للقمة.'
          : dueCount > 1
              ? '$dueCount من نباتاتك بانتظار السقي اليوم — كل سقية تقرّبك للقمة.'
              : 'إحدى نباتاتك بانتظار السقي اليوم — كل سقية تقرّبك للقمة.';

      final times = [first, _daytime(first.add(const Duration(days: 1))), _daytime(first.add(const Duration(days: 2)))];
      for (var i = 0; i < times.length; i++) {
        await _plugin.zonedSchedule(
          id: _ids[i],
          // الوقت المطلق (UTC) — لا نحتاج معرفة المنطقة الزمنية للجهاز
          scheduledDate: tz.TZDateTime.from(times[i].toUtc(), tz.UTC),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: 'حان وقت السقي',
          body: body,
        );
      }
      if (kDebugMode) debugPrint('watering reminders at $times');
    } catch (e) {
      if (kDebugMode) debugPrint('reminder schedule failed: $e');
    }
  }

  /// للتجربة من الإعدادات: إشعار فوري بنفس الشكل.
  Future<void> showTest() async {
    await init();
    if (!_ready || !await requestPermission()) return;
    await _plugin.show(
      id: 7099,
      title: 'حان وقت السقي',
      body: 'هكذا سيصلك تذكير السقي — كل سقية تقرّبك للقمة.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'تذكير السقي',
          channelDescription: 'تذكير بسقي نباتاتك كل 24 ساعة',
          importance: Importance.high,
          priority: Priority.high,
          color: Color(0xFF1E6A3B),
          icon: 'ic_stat_leaf',
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }
}
