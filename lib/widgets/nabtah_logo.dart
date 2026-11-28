import 'package:flutter/material.dart';

/// مسار الشعار الرسمي (علامة شجرة وأثر) كأصل ثابت في كل التطبيق.
const String kLogoAssetPath = 'assets/images/logo_icon.png';

/// شعار "شجرة وأثر": العلامة الرسمية داخل بطاقة بيضاء بزوايا ناعمة وظل خفيف،
/// موحّدة في كل مكان يظهر فيه الشعار بالتطبيق.
class NabtahLogo extends StatelessWidget {
  final double size;

  /// عند false يُعرض الشعار مباشرة بدون البطاقة البيضاء.
  final bool showBadge;

  /// تلوين اختياري للعلامة (نادراً ما يُستخدم — العلامة ملوّنة أصلاً بهويتها).
  final Color? color;

  const NabtahLogo({super.key, this.size = 72, this.showBadge = true, this.color});

  @override
  Widget build(BuildContext context) {
    final mark = Image.asset(
      kLogoAssetPath,
      width: size * (showBadge ? 0.58 : 1),
      height: size * (showBadge ? 0.58 : 1),
      fit: BoxFit.contain,
      color: color,
    );

    if (!showBadge) return mark;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: size * 0.22,
            offset: Offset(0, size * 0.08),
          ),
        ],
      ),
      child: Center(child: mark),
    );
  }
}

/// الشعار مع اسم المشروع بجانبه.
class NabtahWordmark extends StatelessWidget {
  final double logoSize;
  final double fontSize;
  final Color? textColor;

  const NabtahWordmark({super.key, this.logoSize = 40, this.fontSize = 22, this.textColor});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NabtahLogo(size: logoSize),
        SizedBox(width: logoSize * 0.26),
        Text(
          'شجرة وأثر',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            color: textColor ?? Theme.of(context).colorScheme.onSurface,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }
}
