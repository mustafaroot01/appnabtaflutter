import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../widgets/update_gate.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..forward();

  late final Animation<double> _scale = CurvedAnimation(
    parent: _ctrl,
    curve: Curves.easeOutBack,
  );

  late final Animation<double> _fade = CurvedAnimation(
    parent: _ctrl,
    curve: Curves.easeOut,
  );

  @override
  void initState() {
    super.initState();
    _proceed();
  }

  Future<void> _proceed() async {
    // انتظار قصير للحركة فقط (كان ثابتاً 1.35 ثانية ويؤخّر فتح التطبيق).
    final results = await Future.wait([
      SharedPreferences.getInstance(),
      Future.delayed(const Duration(milliseconds: 350)),
      // فحص قفل التحديث (بحد أقصى 0.8 ثانية؛ إن تأخر يُقفل التطبيق لاحقاً عند وصول الرد)
      UpdateGate.firstCheck.timeout(const Duration(milliseconds: 800), onTimeout: () {}),
    ]);
    if (!mounted) return;
    final prefs = results[0] as SharedPreferences;
    final done = prefs.getBool('onboarding_completed') ?? false;
    context.go(done ? '/home' : '/onboarding');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: deepGreen,
      body: SafeArea(
        child: Center(
          child: FadeTransition(
            opacity: _fade,
            child: ScaleTransition(
              scale: _scale,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: const BoxDecoration(color: accentColor, shape: BoxShape.circle),
                    child: const Icon(Icons.eco_outlined, color: inkColor, size: 46),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    ref.t('app.name'),
                    style: TextStyle(
                      fontFamily: displayFont,
                      color: const Color(0xFFF7F6F2),
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      ref.t('home.greenTagline'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFCFE0D3), fontSize: 14.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
