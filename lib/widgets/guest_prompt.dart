import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/translations.dart';
import '../config/theme.dart';

/// شاشة تظهر للزائر (غير مسجّل) تدعوه لتسجيل الدخول.
class GuestPrompt extends ConsumerWidget {
  final String title;
  final String message;
  const GuestPrompt({super.key, required this.title, required this.message});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: TextStyle(fontFamily: displayFont, fontSize: 30, fontWeight: FontWeight.w700, height: 1.25, color: c.ink),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: c.ink, width: 2), bottom: BorderSide(color: c.border)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: const BoxDecoration(color: accentColor, shape: BoxShape.circle),
                        child: const Icon(Icons.eco_outlined, color: inkColor, size: 34),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.textMuted, fontSize: 15, height: 1.6),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => context.go('/login'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  child: Text(ref.t('auth.login')),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => context.go('/register'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                  child: Text(ref.t('auth.register')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
