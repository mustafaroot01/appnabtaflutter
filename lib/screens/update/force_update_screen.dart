import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../services/app_config_service.dart';
import '../../widgets/app_toast.dart';

/// شاشة قفل التحديث: تظهر عندما تفعّل الإدارة "قفل التحديث" ونسخة التطبيق أقدم
/// من أقل نسخة مسموحة. لا يمكن تجاوزها — زر الرجوع يغلق التطبيق.
class ForceUpdateScreen extends ConsumerWidget {
  final AppConfig config;
  final String currentVersion;
  const ForceUpdateScreen({super.key, required this.config, required this.currentVersion});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final message = (config.updateMessage ?? '').trim().isNotEmpty
        ? config.updateMessage!.trim()
        : ref.t('update.defaultMessage');
    final store = config.storeUrl;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) SystemNavigator.pop();
      },
      child: Scaffold(
        backgroundColor: deepGreen,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(flex: 2),
                Align(
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: secondaryColor,
                      borderRadius: BorderRadius.circular(kRadius),
                    ),
                    child: const Icon(Icons.system_update_alt_rounded, color: deepGreen, size: 44),
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  ref.t('update.title'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: displayFont,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFF7F6F2),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, height: 1.8, color: Color(0xFFCFE0D3)),
                ),
                const SizedBox(height: 26),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFF2E5A3E)),
                    borderRadius: BorderRadius.circular(kRadius),
                  ),
                  child: Column(
                    children: [
                      _versionRow(ref.t('update.current'), currentVersion),
                      const Divider(color: Color(0xFF2E5A3E), height: 18),
                      _versionRow(ref.t('update.required'), config.minVersion ?? '—'),
                    ],
                  ),
                ),
                const Spacer(flex: 3),
                if (store != null)
                  SizedBox(
                    height: 54,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: secondaryColor,
                        foregroundColor: deepGreen,
                        textStyle: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                      ),
                      onPressed: () async {
                        HapticFeedback.selectionClick();
                        final ok = await openExternal(store);
                        if (!ok && context.mounted) AppToast.error(context, ref.t('blog.linkFailed'));
                      },
                      icon: const Icon(Icons.download_rounded),
                      label: Text(ref.t('update.button')),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _versionRow(String label, String value) {
    return Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 14, color: Color(0xFFA9B2AA)))),
        Text(
          value,
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            fontFamily: numberFont,
            fontVariations: kNumberVariations,
            fontSize: 17,
            color: Color(0xFFF7F6F2),
          ),
        ),
      ],
    );
  }
}
