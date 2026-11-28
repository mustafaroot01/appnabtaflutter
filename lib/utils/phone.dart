/// توحيد رقم الهاتف العراقي قبل إرساله للخادم.
///
/// يقبل الرقم بأي صيغة يكتبها المستخدم:
/// `07701234567` أو `7701234567` (بدون صفر) أو `+9647701234567` أو `009647701234567`،
/// وبالأرقام العربية (٠٧٧…) أو الفارسية (۰۷۷…)، مع مسافات أو شرطات.
/// ويُرجع دائماً الصيغة الدولية: `+9647701234567`.
String normalizePhone(String input, {String countryCode = '964'}) {
  var s = input.trim();

  // تحويل الأرقام العربية-الهندية والفارسية إلى أرقام لاتينية
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final buf = StringBuffer();
  for (final ch in s.split('')) {
    final a = arabic.indexOf(ch);
    final p = persian.indexOf(ch);
    if (a >= 0) {
      buf.write(a);
    } else if (p >= 0) {
      buf.write(p);
    } else {
      buf.write(ch);
    }
  }
  s = buf.toString();

  final hadPlus = s.startsWith('+');
  var digits = s.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return input.trim();

  if (hadPlus) return '+$digits';
  if (digits.startsWith('00')) return '+${digits.substring(2)}';
  if (digits.startsWith(countryCode) && digits.length >= 12) return '+$digits';

  // رقم محلي: نحذف الأصفار البادئة (إن وُجدت) ونضيف رمز الدولة
  digits = digits.replaceFirst(RegExp(r'^0+'), '');
  return '+$countryCode$digits';
}

/// تحقق بسيط: رقم عراقي محمول بعد التوحيد (+964 ثم 10 أرقام تبدأ بـ 7).
bool isValidIraqiMobile(String input) =>
    RegExp(r'^\+9647\d{9}$').hasMatch(normalizePhone(input));
