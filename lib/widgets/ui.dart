import 'package:flutter/material.dart';
import '../config/theme.dart';

/// مكوّنات مشتركة لهوية "دفتر الحقل".
/// تُستخدم في كل الشاشات حتى يبقى الشكل موحّداً.

/// عنوان قسم: نص صغير باهت وتحته خط بلون الحبر بسماكة ٢ بكسل.
/// يقبل [action] اختيارياً (مثل "عرض الكل" أو "تعديل") في الطرف المقابل.
class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? action;
  const SectionHeader(this.title, {super.key, this.action});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.ink, width: 2))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(title,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.textMuted)),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// شارة حالة النبتة حسب قيمة `status` القادمة من الـ API.
class StatusChip extends StatelessWidget {
  final String status;
  final String label;
  const StatusChip({super.key, required this.status, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (bg, fg) = switch (status) {
      'approved' => (c.successTint, context.isDark ? c.success : deepGreen),
      'rejected' => (c.dangerTint, context.isDark ? c.danger : const Color(0xFF8A2A17)),
      _ => (c.warningTint, context.isDark ? c.warning : const Color(0xFF5C3B06)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(2)),
      child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg)),
    );
  }
}

/// شارة نصية محاطة بحد (للتصنيف ونوع الحساب).
class OutlineTag extends StatelessWidget {
  final String label;
  const OutlineTag(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(label, style: TextStyle(fontSize: 11.5, color: c.textMuted)),
    );
  }
}

/// رقم كبير بخط العناوين مع تسمية تحته — لصفوف الإحصائيات.
class BigStat extends StatelessWidget {
  final String value;
  final String label;
  final Color? color;
  final double size;

  /// خط العناوين (Reem Kufi) يناسب الأرقام فقط؛ للنصوص (مثل "زُرعت اليوم")
  /// نمرّر `text: true` فيُستخدم خط النص بحجم أصغر وسطرين.
  final bool text;
  const BigStat({
    super.key,
    required this.value,
    required this.label,
    this.color,
    this.size = 38,
    this.text = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value,
            maxLines: text ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: text ? null : numberFont,
              fontVariations: text ? null : kNumberVariations,
              fontSize: text ? 17 : size,
              fontWeight: FontWeight.w700,
              height: text ? 1.35 : 1.05,
              color: color ?? c.ink,
            )),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 12, color: c.textMuted)),
      ],
    );
  }
}

/// صف إحصائيات مقسّم بخطوط رأسية، بخط عريض فوقه (أسلوب الدفتر).
class StatsRow extends StatelessWidget {
  final List<BigStat> stats;
  const StatsRow({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: c.ink, width: 2),
          bottom: BorderSide(color: c.border),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < stats.length; i++) ...[
              if (i > 0) VerticalDivider(width: 1, thickness: 1, color: c.border),
              Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: i == 0 ? 0 : 12,
                    end: 12,
                    top: 14,
                    bottom: 14,
                  ),
                  child: stats[i],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// صف معلومة: تسمية باهتة في طرف وقيمة في الطرف الآخر، وتحته خط فاصل.
class InfoLine extends StatelessWidget {
  final String label;
  final String value;
  final bool ltr;
  const InfoLine({super.key, required this.label, required this.value, this.ltr = false});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Row(
        children: [
          Text(label, style: TextStyle(fontSize: 14, color: c.textMuted)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              textDirection: ltr ? TextDirection.ltr : null,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// صورة بديلة مخطّطة حين لا توجد صورة للنبتة أو الحملة.
class HatchPlaceholder extends StatelessWidget {
  final double? width;
  final double? height;
  final IconData icon;
  const HatchPlaceholder({super.key, this.width, this.height, this.icon = Icons.eco_outlined});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: width,
      height: height,
      color: c.surfaceAlt,
      child: CustomPaint(
        painter: _HatchPainter(c.border.withValues(alpha: 0.55)),
        child: Center(child: Icon(icon, color: c.textMuted, size: 22)),
      ),
    );
  }
}

class _HatchPainter extends CustomPainter {
  final Color color;
  _HatchPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 5;
    for (double x = -size.height; x < size.width; x += 12) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
  }

  @override
  bool shouldRepaint(covariant _HatchPainter old) => old.color != color;
}

/// عنوان شاشة كبير بخط العناوين.
class ScreenTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  const ScreenTitle(this.title, {super.key, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                    fontFamily: displayFont,
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    color: c.ink,
                  )),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: TextStyle(fontSize: 13.5, color: c.textMuted)),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
