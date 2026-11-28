import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../screens/update/force_update_screen.dart';
import '../services/app_config_service.dart';

/// فحص التحديث: يقرأ /app-config عند فتح التطبيق وعند الرجوع إليه من الخلفية.
/// إذا فعّلت الإدارة "قفل التحديث" ونسخة التطبيق أقدم من أقل نسخة مسموحة،
/// يُستبدل التطبيق كله بشاشة التحديث (لا يمكن تجاوزها).
class UpdateGate extends StatefulWidget {
  final Widget child;
  const UpdateGate({super.key, required this.child});

  /// أول فحص — تنتظره شاشة البداية (بحد أقصى ثوانٍ قليلة) حتى لا تظهر الرئيسية ثم تُقفل.
  static final Completer<void> _first = Completer<void>();
  static Future<void> get firstCheck => _first.future;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  AppConfig? _blockedBy;
  String _version = '';
  DateTime? _lastCheck;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check(first: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // عند الرجوع للتطبيق: نعيد الفحص (مرة كل دقيقة على الأكثر)
    if (state == AppLifecycleState.resumed &&
        (_lastCheck == null || DateTime.now().difference(_lastCheck!) > const Duration(minutes: 1))) {
      _check();
    }
  }

  Future<void> _check({bool first = false}) async {
    _lastCheck = DateTime.now();
    try {
      if (_version.isEmpty) {
        final info = await PackageInfo.fromPlatform();
        _version = info.version;
      }
      final cfg = await AppConfigService.instance.config(
        forceRefresh: !first,
        timeout: const Duration(seconds: 4),
      );
      if (!mounted) return;
      final blocked = !kIsWeb && cfg != null && cfg.blocks(_version);
      setState(() => _blockedBy = blocked ? cfg : null);
    } catch (_) {
      // بدون اتصال: لا نقفل التطبيق
    } finally {
      if (first && !UpdateGate._first.isCompleted) UpdateGate._first.complete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _blockedBy;
    if (cfg == null) return widget.child;
    // Overlay حتى تعمل التنبيهات العائمة خارج الـ Navigator
    return Overlay(
      initialEntries: [
        OverlayEntry(builder: (_) => ForceUpdateScreen(config: cfg, currentVersion: _version)),
      ],
    );
  }
}
