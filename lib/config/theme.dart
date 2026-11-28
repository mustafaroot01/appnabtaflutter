import 'package:flutter/material.dart';

// ───────────────────────── ألوان العلامة ─────────────────────────
// هوية "دفتر الحقل": أرضية حجرية، حبر أخضر داكن، ولون شمسي للأفعال.

/// اللون الأساسي — أخضر ورقي عميق.
const Color primaryColor = Color(0xFF1E6A3B);

/// أخضر فاتح للإبرازات على الخلفيات الداكنة.
const Color secondaryColor = Color(0xFF9FD4A9);

/// لون الفعل (شمسي) — للإضافة والسقي والأزرار البارزة.
const Color accentColor = Color(0xFFE9A23B);

/// الحبر — النص الأساسي والأزرار الأساسية والشريط السفلي.
const Color inkColor = Color(0xFF17201A);

/// أخضر داكن جداً للترويسات.
const Color deepGreen = Color(0xFF0F3D22);

/// خط النصوص.
/// نسبة البنرات وأغلفة الحملات (مقاس التصميم الموصى به للرفع: 1500×515).
const double kBannerAspect = 1500 / 515;

const String _fontFamily = 'IBMPlexSansArabic';

/// خط العناوين: IBM Plex Sans Arabic (عريض) — واضح ولا يشوّه الحروف العربية.
const String displayFont = 'IBMPlexSansArabic';

/// خط الأرقام الكبيرة فقط (الإحصائيات والمراتب): Reem Kufi.
/// لا يُستخدم للنصوص العربية لأنه يدمج بعض الحروف بشكل مربك (مثل "تة").
const String numberFont = 'ReemKufi';

/// Reem Kufi ملف متغيّر الوزن: نطلب الوزن العريض صراحة حتى لا يُرسم عادياً.
const List<FontVariation> kNumberVariations = [FontVariation('wght', 700)];

/// نصف قطر الحواف الموحّد في كل التطبيق.
const double kRadius = 3;

/// توكنات ألوان دلالية تعمل في الوضعين الفاتح والداكن.
/// تُستعمل بدل الألوان الثابتة حتى يتبدّل التصميم تلقائيًا مع الثيم.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  /// خلفية الصفحة العامة.
  final Color pageBg;

  /// خلفية البطاقات والأسطح المرتفعة.
  final Color surface;

  /// سطح ثانوي (للحقول والصور البديلة).
  final Color surfaceAlt;

  /// لون الحدود والخطوط الفاصلة.
  final Color border;

  /// نص ثانوي.
  final Color textMuted;

  /// الحبر — النص الأساسي والخطوط العريضة (٢ بكسل) فوق الأقسام.
  final Color ink;

  /// ألوان الحالات.
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;

  /// خلفيات شارات الحالة (معتمدة / قيد المراجعة / مرفوضة).
  final Color successTint;
  final Color warningTint;
  final Color dangerTint;

  /// الترويسات — لون سادة (طرفا التدرّج متطابقان عمداً، لا تدرّجات في الهوية).
  final List<Color> headerGradient;

  const AppColors({
    required this.pageBg,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.textMuted,
    required this.ink,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.successTint,
    required this.warningTint,
    required this.dangerTint,
    required this.headerGradient,
  });

  /// فاتح: أرضية حجرية وحبر أخضر داكن.
  static const light = AppColors(
    pageBg: Color(0xFFECEAE4),
    surface: Color(0xFFF7F6F2),
    surfaceAlt: Color(0xFFDEDBD2),
    border: Color(0xFFC2BFB4),
    textMuted: Color(0xFF545C55),
    ink: inkColor,
    success: Color(0xFF1E6A3B),
    warning: Color(0xFFC98A1F),
    danger: Color(0xFFA3361F),
    info: Color(0xFF2F5F7A),
    successTint: Color(0xFFD7E8D9),
    warningTint: Color(0xFFF6DFB4),
    dangerTint: Color(0xFFF3D9D2),
    headerGradient: [deepGreen, deepGreen],
  );

  /// داكن: الحبر يصبح الأرضية، والنص حجري فاتح.
  static const dark = AppColors(
    pageBg: Color(0xFF111813),
    surface: Color(0xFF17201A),
    surfaceAlt: Color(0xFF222D25),
    border: Color(0xFF34413A),
    textMuted: Color(0xFFA9B2AA),
    ink: Color(0xFFECEAE4),
    success: Color(0xFF9FD4A9),
    warning: Color(0xFFE9A23B),
    danger: Color(0xFFE07A62),
    info: Color(0xFF7FB3D1),
    successTint: Color(0xFF1F3A27),
    warningTint: Color(0xFF3D2F14),
    dangerTint: Color(0xFF3F2119),
    headerGradient: [Color(0xFF0B2516), Color(0xFF0B2516)],
  );

  @override
  AppColors copyWith({
    Color? pageBg,
    Color? surface,
    Color? surfaceAlt,
    Color? border,
    Color? textMuted,
    Color? ink,
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? successTint,
    Color? warningTint,
    Color? dangerTint,
    List<Color>? headerGradient,
  }) {
    return AppColors(
      pageBg: pageBg ?? this.pageBg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      border: border ?? this.border,
      textMuted: textMuted ?? this.textMuted,
      ink: ink ?? this.ink,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      info: info ?? this.info,
      successTint: successTint ?? this.successTint,
      warningTint: warningTint ?? this.warningTint,
      dangerTint: dangerTint ?? this.dangerTint,
      headerGradient: headerGradient ?? this.headerGradient,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      pageBg: l(pageBg, other.pageBg),
      surface: l(surface, other.surface),
      surfaceAlt: l(surfaceAlt, other.surfaceAlt),
      border: l(border, other.border),
      textMuted: l(textMuted, other.textMuted),
      ink: l(ink, other.ink),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      danger: l(danger, other.danger),
      info: l(info, other.info),
      successTint: l(successTint, other.successTint),
      warningTint: l(warningTint, other.warningTint),
      dangerTint: l(dangerTint, other.dangerTint),
      headerGradient: [
        l(headerGradient[0], other.headerGradient[0]),
        l(headerGradient[1], other.headerGradient[1]),
      ],
    );
  }
}

/// اختصار للوصول للتوكنات: `context.c.surface`
extension AppColorsX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
  ColorScheme get scheme => Theme.of(this).colorScheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

// ───────────────────────── بناء الثيم ─────────────────────────

ThemeData _build(Brightness brightness, AppColors c) {
  final isDark = brightness == Brightness.dark;

  final scheme = ColorScheme.fromSeed(
    seedColor: primaryColor,
    brightness: brightness,
  ).copyWith(
    primary: isDark ? secondaryColor : primaryColor,
    onPrimary: isDark ? deepGreen : Colors.white,
    secondary: accentColor,
    onSecondary: inkColor,
    surface: c.surface,
    onSurface: c.ink,
    error: c.danger,
  );

  final radius = BorderRadius.circular(kRadius);
  // الزر الأساسي بلون الحبر؛ في الوضع الداكن يصبح أخضر فاتحاً بنص داكن.
  final primaryBtnBg = isDark ? secondaryColor : inkColor;
  final primaryBtnFg = isDark ? deepGreen : const Color(0xFFF7F6F2);

  TextStyle display(double size, [FontWeight w = FontWeight.w700]) =>
      TextStyle(fontFamily: displayFont, fontSize: size, fontWeight: w, height: 1.2, color: c.ink);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: _fontFamily,
    scaffoldBackgroundColor: c.pageBg,
    extensions: [c],
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: c.pageBg,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: c.border)),
      titleTextStyle: display(22),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: c.border)),
    ),
    textTheme: TextTheme(
      displayLarge: display(44),
      displayMedium: display(40),
      displaySmall: display(34),
      headlineLarge: display(32),
      headlineMedium: display(28),
      headlineSmall: display(24),
      titleLarge: const TextStyle(fontWeight: FontWeight.w700),
      titleMedium: const TextStyle(fontWeight: FontWeight.w600),
      bodyMedium: const TextStyle(height: 1.6),
      bodySmall: const TextStyle(height: 1.5),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(color: c.ink, width: 1.5),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: Border(top: BorderSide(color: c.ink, width: 2)),
    ),
    // الحقول النصية: خط سفلي عريض بلون الحبر (أسلوب دفتر الحقل).
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 14),
      border: UnderlineInputBorder(borderSide: BorderSide(color: c.ink, width: 2)),
      enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.ink, width: 2)),
      focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: scheme.primary, width: 2.4)),
      errorBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.danger, width: 2)),
      focusedErrorBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.danger, width: 2.4)),
      labelStyle: TextStyle(color: c.textMuted, fontWeight: FontWeight.w600),
      floatingLabelStyle: TextStyle(color: c.ink, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: c.textMuted),
      prefixIconColor: c.textMuted,
      suffixIconColor: c.ink,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primaryBtnBg,
        foregroundColor: primaryBtnFg,
        minimumSize: const Size(0, 54),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: TextStyle(fontFamily: _fontFamily, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accentColor,
        foregroundColor: inkColor,
        minimumSize: const Size(0, 54),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: TextStyle(fontFamily: _fontFamily, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.ink,
        minimumSize: const Size(0, 50),
        shape: RoundedRectangleBorder(borderRadius: radius),
        side: BorderSide(color: c.ink, width: 1.5),
        textStyle: TextStyle(fontFamily: _fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        textStyle: TextStyle(fontFamily: _fontFamily, fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.transparent,
      selectedColor: c.ink,
      side: BorderSide(color: c.ink),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(fontFamily: _fontFamily, color: c.ink, fontSize: 13),
      secondaryLabelStyle: TextStyle(fontFamily: _fontFamily, color: c.pageBg, fontSize: 13),
      checkmarkColor: c.pageBg,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: c.ink,
      textColor: c.ink,
      shape: Border(bottom: BorderSide(color: c.border)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accentColor,
      foregroundColor: inkColor,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      extendedTextStyle: TextStyle(fontFamily: _fontFamily, fontSize: 15, fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: inkColor, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: inkColor,
      shape: RoundedRectangleBorder(borderRadius: radius),
      contentTextStyle: TextStyle(fontFamily: _fontFamily, color: const Color(0xFFF7F6F2)),
    ),
    dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: c.surfaceAlt,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(c.surface),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? scheme.primary : c.border,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
  );
}

ThemeData appTheme() => _build(Brightness.light, AppColors.light);
ThemeData appDarkTheme() => _build(Brightness.dark, AppColors.dark);
