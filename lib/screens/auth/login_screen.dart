import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../providers/auth_provider.dart';
import '../../services/auth_service.dart';
import '../../utils/digit_input_formatter.dart';
import '../../utils/phone.dart';
import '../../widgets/auth_scaffold.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _error = null);
    try {
      // الرقم يُوحَّد داخل AuthService — يقبل مع الصفر أو بدونه.
      await ref.read(authProvider.notifier).login(_phoneCtrl.text.trim(), _passCtrl.text);
      if (mounted) context.go('/home');
    } on DioException catch (e) {
      if (!mounted) return;
      // حساب غير مفعّل: الخادم أرسل رمز تحقق — ننقل المستخدم لإدخاله مباشرة.
      final data = e.response?.data;
      if (e.response?.statusCode == 403 && data is Map && data['requires_otp'] == true) {
        final phone = (data['phone'] ?? _phoneCtrl.text.trim()).toString();
        context.go(Uri(path: '/register', queryParameters: {'verify': phone}).toString());
        return;
      }
      // نعرض رسالة الخادم الحقيقية بدل رسالة عامة.
      setState(() => _error = AuthService.serverMessage(e) ?? ref.t('auth.loginError'));
    } catch (e) {
      if (mounted) setState(() => _error = ref.t('auth.loginError'));
    }
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.c.ink)),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final isLoading = ref.watch(authProvider).isLoading;

    return AuthScaffold(
      title: ref.t('auth.welcome'),
      subtitle: ref.t('auth.loginPrompt'),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) AuthBanner(_error!),

            _label(ref.t('auth.phone')),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              inputFormatters: [EnglishDigitsFormatter()],
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.telephoneNumber],
              onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
              style: TextStyle(fontSize: 17, letterSpacing: 1, color: c.ink),
              decoration: authInputDecoration(
                context,
                hint: '07XX XXX XXXX',
                icon: Icons.phone_outlined,
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return ref.t('common.required');
                if (!isValidIraqiMobile(v)) return ref.t('common.invalid');
                return null;
              },
            ),

            const SizedBox(height: 22),

            _label(ref.t('auth.password')),
            TextFormField(
              controller: _passCtrl,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.password],
              onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
              onFieldSubmitted: (_) => _submit(),
              style: TextStyle(fontSize: 17, color: c.ink),
              decoration: authInputDecoration(
                context,
                hint: '••••••••',
                icon: Icons.lock_outline,
                suffixIcon: IconButton(
                  tooltip: ref.t('auth.password'),
                  icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                  color: c.ink,
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) => (v == null || v.isEmpty) ? ref.t('common.required') : null,
            ),

            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => context.go('/forgot-password'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  minimumSize: const Size(0, 44),
                ),
                child: Text(ref.t('auth.forgotPassword'), style: const TextStyle(fontSize: 14)),
              ),
            ),

            const SizedBox(height: 16),

            FilledButton(
              onPressed: isLoading ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 56),
                padding: const EdgeInsets.symmetric(horizontal: 20),
              ),
              child: isLoading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFFF7F6F2)),
                    )
                  : Row(
                      children: [
                        Expanded(child: Text(ref.t('auth.login'))),
                        const Icon(Icons.chevron_left, size: 24),
                      ],
                    ),
            ),

            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: Divider(color: c.border)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(ref.t('auth.noAccount'), style: TextStyle(color: c.textMuted, fontSize: 13)),
                ),
                Expanded(child: Divider(color: c.border)),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () => context.go('/register'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
              child: Text(ref.t('auth.register')),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => context.go('/home'),
              style: TextButton.styleFrom(foregroundColor: c.ink, minimumSize: const Size(0, 44)),
              child: Text(
                ref.t('auth.browseGuest'),
                style: TextStyle(fontSize: 14.5, decoration: TextDecoration.underline, decorationColor: c.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
