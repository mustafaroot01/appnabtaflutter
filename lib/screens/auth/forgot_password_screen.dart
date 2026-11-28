import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../providers/auth_provider.dart';
import '../../utils/digit_input_formatter.dart';
import '../../widgets/auth_scaffold.dart';
import '../../widgets/otp_field.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  int _step = 0;
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  String _code = '';
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  String _serverMsg(Object e, String fallback) {
    if (e is DioException && e.response?.data is Map) {
      final d = e.response!.data as Map;
      if (d['errors'] is Map) {
        return (d['errors'] as Map)
            .values
            .expand((v) => v is List ? v : [v])
            .join('\n');
      }
      if (d['message'] != null) return d['message'].toString();
    }
    return fallback;
  }

  Future<void> _sendCode() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_phoneCtrl.text.trim().isEmpty) {
      setState(() => _error = ref.t('auth.enterPhone'));
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(authProvider.notifier)
          .forgotPassword(_phoneCtrl.text.trim());
      if (mounted) {
        setState(() {
          _step = 1;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _serverMsg(e, ref.t('auth.sendCodeFailed'));
          _loading = false;
        });
      }
    }
  }

  Future<void> _reset() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_code.length < 4) {
      setState(() => _error = ref.t('auth.enterCode'));
      return;
    }
    if (_passCtrl.text.length < 6) {
      setState(() => _error = ref.t('auth.minPassword'));
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(authProvider.notifier)
          .resetPassword(_phoneCtrl.text.trim(), _code, _passCtrl.text);
      if (mounted) context.go('/home');
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _serverMsg(e, ref.t('auth.changePassFailed'));
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: ref.t('auth.resetPassword'),
      subtitle: _step == 0
          ? ref.t('auth.enterPhonePrompt')
          : ref.t('auth.enterCodeNewPass'),
      onBack: () =>
          _step == 1 ? setState(() => _step = 0) : context.go('/login'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _stepIndicator(),
          const SizedBox(height: 18),
          if (_error != null) AuthBanner(_error!),
          if (_step == 0) ..._phoneStep() else ..._resetStep(),
          const SizedBox(height: 14),
          Center(
            child: TextButton.icon(
              onPressed: () => context.go('/login'),
              icon: Icon(Icons.arrow_forward_rounded,
                  size: 18, color: context.c.textMuted),
              label: Text(
                ref.t('auth.backToLogin'),
                style: TextStyle(
                  color: context.c.textMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepIndicator() {
    return Row(
      children: [
        _stepPill(1, ref.t('auth.phone'), _step == 0),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Icon(Icons.chevron_left, size: 18, color: context.c.textMuted),
        ),
        _stepPill(2, ref.t('auth.newPassword'), _step == 1),
      ],
    );
  }

  Widget _stepPill(int num, String label, bool active) {
    final c = context.c;
    return Expanded(
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: active ? c.ink : Colors.transparent,
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: active ? c.ink : c.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$num',
              style: TextStyle(
                fontFamily: numberFont, fontVariations: kNumberVariations,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: active ? c.pageBg : c.textMuted,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: active ? c.pageBg : c.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _phoneStep() => [
        Text(
          ref.t('auth.phone'),
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: context.c.textMuted),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          inputFormatters: [EnglishDigitsFormatter()],
          textDirection: TextDirection.ltr,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          style: const TextStyle(fontSize: 15, letterSpacing: 1),
          decoration: authInputDecoration(
            context,
            hint: '07XX XXX XXXX',
            icon: Icons.phone_outlined,
          ),
        ),
        const SizedBox(height: 22),
        _primaryButton(ref.t('auth.sendCode'), _sendCode, Icons.send_rounded),
      ];

  List<Widget> _resetStep() => [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: context.c.surface,
            borderRadius: BorderRadius.circular(kRadius),
            border: Border.all(color: context.c.ink),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.sms_outlined, size: 17, color: context.c.ink),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${ref.t('auth.otpSentTo')} ${_phoneCtrl.text}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: primaryColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        OtpField(length: 4, onChanged: (v) => _code = v),
        const SizedBox(height: 18),
        Text(
          ref.t('auth.newPassword'),
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: context.c.textMuted),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _passCtrl,
          obscureText: _obscure,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          style: const TextStyle(fontSize: 15),
          decoration: authInputDecoration(
            context,
            hint: '••••••••',
            icon: Icons.lock_outline,
            suffixIcon: IconButton(
              icon: Icon(
                _obscure
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
              ),
              color: context.c.textMuted,
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        const SizedBox(height: 22),
        _primaryButton(
            ref.t('auth.changePassword'), _reset, Icons.check_circle_outline),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: _loading ? null : _sendCode,
            child: Text(ref.t('auth.resendCode'),
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ),
      ];

  Widget _primaryButton(String label, VoidCallback onTap, IconData icon) =>
      SizedBox(
        width: double.infinity,
        height: 54,
        child: FilledButton(
          onPressed: _loading ? null : onTap,
          style: FilledButton.styleFrom(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
          ),
          child: _loading
              ? const SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: Colors.white),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 20),
                    const SizedBox(width: 8),
                    Text(label,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                  ],
                ),
        ),
      );
}
