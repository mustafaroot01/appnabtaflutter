import 'package:flutter/services.dart';

/// يحوّل أي أرقام عربية/فارسية (٠١٢٣٤٥٦٧٨٩ أو ۰۱۲۳۴۵۶۷۸۹) إلى أرقام إنكليزية
/// فوراً أثناء الكتابة، ويحذف أي رمز غير رقمي — لحقول أرقام الهاتف.
class EnglishDigitsFormatter extends TextInputFormatter {
  static const _arabicIndic = '٠١٢٣٤٥٦٧٨٩';
  static const _persian = '۰۱۲۳۴۵۶۷۸۹';

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final buffer = StringBuffer();
    for (final rune in newValue.text.runes) {
      final ch = String.fromCharCode(rune);
      final arabicIdx = _arabicIndic.indexOf(ch);
      final persianIdx = _persian.indexOf(ch);
      if (arabicIdx != -1) {
        buffer.write(arabicIdx.toString());
      } else if (persianIdx != -1) {
        buffer.write(persianIdx.toString());
      } else if (RegExp(r'[0-9]').hasMatch(ch)) {
        buffer.write(ch);
      }
      // أي رمز آخر (حروف، مسافات...) يُحذف بصمت
    }
    final text = buffer.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
