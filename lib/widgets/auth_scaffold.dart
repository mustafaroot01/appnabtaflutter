import 'package:flutter/material.dart';
import '../config/theme.dart';

/// قالب موحّد لصفحات المصادقة (تسجيل الدخول، إنشاء حساب، استعادة كلمة المرور).
/// ترويسة خضراء داكنة بعنوان كبير، ثم النموذج مباشرة على الصفحة بلا بطاقة.
class AuthScaffold extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final VoidCallback? onBack;

  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.onBack,
  });

  static const _light = Color(0xFFF7F6F2);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final topPad = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: c.pageBg,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // الترويسة
              Container(
                color: c.headerGradient.first,
                padding: EdgeInsets.fromLTRB(20, topPad + 8, 20, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 48,
                              child: onBack != null
                                  ? Align(
                                      alignment: AlignmentDirectional.centerStart,
                                      child: IconButton(
                                        onPressed: onBack,
                                        icon: const Icon(Icons.arrow_back, color: _light),
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 28),
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 96),
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontFamily: displayFont,
                                  fontSize: 30,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                  color: _light,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 96),
                              child: Text(
                                subtitle,
                                style: const TextStyle(color: Color(0xFFCFE0D3), fontSize: 14, height: 1.5),
                              ),
                            ),
                          ],
                        ),
                        // شعار دائري شمسي بورقة — عنصر هوية بدل الشعار المربّع.
                        PositionedDirectional(
                          end: 0,
                          bottom: -2,
                          child: Container(
                            width: 76,
                            height: 76,
                            decoration: const BoxDecoration(color: accentColor, shape: BoxShape.circle),
                            child: const Icon(Icons.eco_outlined, color: inkColor, size: 36),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // النموذج
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// تنسيق موحّد لحقول الإدخال في شاشات المصادقة (خط سفلي بلون الحبر).
InputDecoration authInputDecoration(
  BuildContext context, {
  String? label,
  String? hint,
  required IconData icon,
  Widget? suffixIcon,
}) {
  final c = context.c;
  return InputDecoration(
    labelText: label,
    hintText: hint,
    hintStyle: TextStyle(color: c.textMuted.withValues(alpha: 0.7)),
    prefixIcon: Icon(icon, size: 20, color: c.textMuted),
    prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 44),
    suffixIcon: suffixIcon,
  );
}

class AuthBanner extends StatelessWidget {
  final String text;
  final bool isError;
  const AuthBanner(this.text, {super.key, this.isError = true});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final color = isError ? c.danger : c.success;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isError ? c.dangerTint : c.successTint,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: color),
      ),
      child: Row(
        children: [
          Icon(isError ? Icons.error_outline : Icons.check_circle_outline, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: c.ink, fontSize: 13.5))),
        ],
      ),
    );
  }
}
