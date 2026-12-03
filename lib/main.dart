import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'config/router.dart';
import 'config/theme.dart';
import 'providers/theme_provider.dart';
import 'providers/locale_provider.dart';
import 'l10n/ku_material_fallback.dart';
import 'widgets/account_blocked_listener.dart';
import 'widgets/update_gate.dart';
import 'services/disk_cache.dart';

final ThemeData _lightTheme = appTheme();
final ThemeData _darkTheme = appDarkTheme();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // التطبيق بالوضع العمودي فقط (بدون دوران الشاشة)
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // آخر بيانات محفوظة على الجهاز — تظهر الرئيسية فوراً ثم تتحدث من الخادم
  await DiskCache.load();
  runApp(const ProviderScope(child: NabtahApp()));
}

class NabtahApp extends ConsumerWidget {
  const NabtahApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final lang = ref.watch(localeProvider);

    return MaterialApp.router(
      title: 'شجرة وأثر',
      debugShowCheckedModeBanner: false,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: themeMode,
      locale: Locale(lang.code),
      localizationsDelegates: const [
        KuMaterialLocalizationsDelegate(),
        KuWidgetsLocalizationsDelegate(),
        KuCupertinoLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ar'), Locale('en'), Locale('ku')],
      routerConfig: router,
      builder: (context, child) {
        return Directionality(
          textDirection: lang.direction,
          child: UpdateGate(
            child: AccountBlockedListener(router: router, child: child!),
          ),
        );
      },
    );
  }
}
