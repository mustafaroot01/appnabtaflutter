import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../providers/auth_provider.dart';
import '../../services/lookup_service.dart';
import '../../utils/digit_input_formatter.dart';
import '../../utils/phone.dart';
import '../../utils/image_picker_web.dart';
import '../../widgets/auth_scaffold.dart';
import '../../widgets/otp_field.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  /// عند تمريره نفتح خطوة رمز التحقق مباشرة لهذا الرقم
  /// (حساب سجّل سابقاً ولم يُفعَّل — يأتي من شاشة تسجيل الدخول).
  final String? verifyPhone;
  const RegisterScreen({super.key, this.verifyPhone});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  String? _error;
  bool _otpSent = false;
  Uint8List? _avatarBytes;
  String _otpCode = '';

  final LookupService _lookup = LookupService();
  List<Map<String, dynamic>> _accountTypes = [];
  List<Map<String, dynamic>> _governorates = [];
  List<Map<String, dynamic>> _districts = [];
  int? _selectedAccountType;
  int? _selectedGovernorate;
  int? _selectedDistrict;

  @override
  void initState() {
    super.initState();
    if (widget.verifyPhone != null && widget.verifyPhone!.isNotEmpty) {
      _phoneCtrl.text = widget.verifyPhone!;
      _otpSent = true;
    }
    _loadLookups();
  }

  Future<void> _pickAvatar() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await pickImage();
    if (picked != null && mounted) {
      setState(() => _avatarBytes = picked.bytes);
    }
  }

  Future<void> _loadLookups() async {
    try {
      final results = await Future.wait([
        _lookup.accountTypes(),
        _lookup.governorates(),
      ]);
      if (mounted) {
        setState(() {
          _accountTypes = results[0];
          _governorates = results[1];
        });
      }
    } catch (_) {}
  }

  Future<void> _loadDistricts(int govId) async {
    setState(() {
      _selectedDistrict = null;
      _districts = [];
    });
    try {
      final d = await _lookup.districts(governorateId: govId);
      if (mounted) setState(() => _districts = d);
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (_selectedAccountType == null ||
        _selectedGovernorate == null ||
        _selectedDistrict == null) {
      setState(() => _error = ref.t('auth.allRequired'));
      return;
    }
    setState(() => _error = null);
    try {
      await ref.read(authProvider.notifier).register(
            name: _nameCtrl.text.trim(),
            phone: _phoneCtrl.text.trim(),
            password: _passCtrl.text,
            accountTypeId: _selectedAccountType!,
            governorateId: _selectedGovernorate!,
            districtId: _selectedDistrict!,
            avatarBytes: _avatarBytes,
          );
      setState(() => _otpSent = true);
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      if (data is Map && data['errors'] != null) {
        final errors = data['errors'] as Map;
        final msgs =
            errors.values.expand((v) => v is List ? v : [v]).join('\n');
        setState(() => _error = msgs);
      } else if (data is Map && data['message'] != null) {
        setState(() => _error = data['message']);
      } else {
        setState(() => _error = ref.t('auth.registerFailed'));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = ref.t('auth.registerFailed'));
    }
  }

  Future<void> _verify() async {
    if (_otpCode.length < 4) return;
    setState(() => _error = null);
    try {
      await ref.read(authProvider.notifier).verifyOtp(
            _phoneCtrl.text.trim(),
            _otpCode.trim(),
          );
      if (mounted) context.go('/home');
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        setState(() => _error = data['message']);
      } else {
        setState(() => _error = ref.t('auth.otpInvalid'));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = ref.t('auth.otpInvalid'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(authProvider).isLoading;

    return AuthScaffold(
      title: _otpSent ? ref.t('auth.verifyPhone') : ref.t('auth.registerCta'),
      subtitle:
          _otpSent ? ref.t('auth.enterOtpSent') : ref.t('auth.registerTagline'),
      onBack: () => _otpSent
          ? setState(() => _otpSent = false)
          : context.go('/login'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _stepIndicator(),
          const SizedBox(height: 18),
          _otpSent ? _buildOtpForm(isLoading) : _buildRegisterForm(isLoading),
        ],
      ),
    );
  }

  Widget _stepIndicator() {
    return Row(
      children: [
        _stepPill(1, ref.t('add.basicInfo'), !_otpSent),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Icon(Icons.chevron_left, size: 18, color: context.c.textMuted),
        ),
        _stepPill(2, ref.t('auth.verifyPhone'), _otpSent),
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

  Widget _buildRegisterForm(bool isLoading) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _pickAvatar,
                  child: Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: context.c.ink,
                              width: 2),
                        ),
                        child: CircleAvatar(
                          radius: 42,
                          backgroundColor: context.c.surface,
                          backgroundImage: _avatarBytes != null
                              ? MemoryImage(_avatarBytes!)
                              : null,
                          child: _avatarBytes == null
                              ? Icon(Icons.person_outline_rounded,
                                  size: 40, color: context.c.ink)
                              : null,
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        child: CircleAvatar(
                          radius: 14,
                          backgroundColor: accentColor,
                          child: const Icon(Icons.camera_alt_outlined,
                              size: 14, color: inkColor),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(ref.t('auth.avatar'),
                    style:
                        TextStyle(color: context.c.textMuted, fontSize: 11.5)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (_error != null) AuthBanner(_error!),

          TextFormField(
            controller: _nameCtrl,
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            decoration: authInputDecoration(
              context,
              label: ref.t('auth.fullName'),
              icon: Icons.person_outline_rounded,
            ),
            validator: (v) =>
                (v == null || v.isEmpty) ? ref.t('common.required') : null,
          ),
          const SizedBox(height: 12),

          TextFormField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            inputFormatters: [EnglishDigitsFormatter()],
            textDirection: TextDirection.ltr,
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            decoration: authInputDecoration(
              context,
              label: ref.t('auth.phone'),
              hint: '07XX XXX XXXX',
              icon: Icons.phone_outlined,
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) return ref.t('common.required');
              if (!isValidIraqiMobile(v)) return ref.t('common.invalid');
              return null;
            },
          ),
          const SizedBox(height: 12),

          TextFormField(
            controller: _passCtrl,
            obscureText: _obscure,
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            decoration: authInputDecoration(
              context,
              label: ref.t('auth.password'),
              icon: Icons.lock_outline_rounded,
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
            validator: (v) =>
                (v != null && v.length < 6) ? ref.t('auth.min6') : null,
          ),
          const SizedBox(height: 12),

          DropdownButtonFormField<int>(
            initialValue: _selectedAccountType,
            isExpanded: true,
            decoration: authInputDecoration(
              context,
              label: ref.t('auth.accountType'),
              icon: Icons.badge_outlined,
            ),
            items: _accountTypes
                .map((t) => DropdownMenuItem(
                    value: t['id'] as int, child: Text(t['name'] ?? '')))
                .toList(),
            onChanged: (v) => setState(() => _selectedAccountType = v),
            validator: (v) => v == null ? ref.t('common.required') : null,
          ),
          const SizedBox(height: 12),

          DropdownButtonFormField<int>(
            initialValue: _selectedGovernorate,
            isExpanded: true,
            decoration: authInputDecoration(
              context,
              label: ref.t('auth.governorate'),
              icon: Icons.location_city_outlined,
            ),
            items: _governorates
                .map((g) => DropdownMenuItem(
                    value: g['id'] as int, child: Text(g['name'] ?? '')))
                .toList(),
            onChanged: (v) {
              setState(() => _selectedGovernorate = v);
              if (v != null) _loadDistricts(v);
            },
            validator: (v) => v == null ? ref.t('common.required') : null,
          ),
          const SizedBox(height: 12),

          DropdownButtonFormField<int>(
            initialValue: _selectedDistrict,
            isExpanded: true,
            decoration: authInputDecoration(
              context,
              label: ref.t('auth.district'),
              icon: Icons.location_on_outlined,
            ),
            items: _districts
                .map((d) => DropdownMenuItem(
                    value: d['id'] as int, child: Text(d['name'] ?? '')))
                .toList(),
            onChanged: (v) => setState(() => _selectedDistrict = v),
            validator: (v) => v == null ? ref.t('common.required') : null,
          ),
          const SizedBox(height: 20),

          SizedBox(
            height: 54,
            child: FilledButton(
              onPressed: isLoading ? null : _register,
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(kRadius)),
              ),
              child: isLoading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.5, color: Colors.white),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.person_add_alt_1_rounded, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          ref.t('auth.register2'),
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: context.c.surfaceAlt,
              borderRadius: BorderRadius.circular(kRadius),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(ref.t('auth.hasAccount'),
                    style:
                        TextStyle(color: context.c.textMuted, fontSize: 13)),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => context.go('/login'),
                  child: Text(
                    ref.t('auth.login'),
                    style: const TextStyle(
                      color: primaryColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOtpForm(bool isLoading) {
    return Column(
      children: [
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
        const SizedBox(height: 20),
        if (_error != null) AuthBanner(_error!),
        OtpField(
          length: 4,
          onChanged: (v) => _otpCode = v,
          onCompleted: (_) => _verify(),
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: isLoading ? null : _verify,
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadius)),
            ),
            child: isLoading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: Colors.white),
                  )
                : Text(
                    ref.t('common.confirm'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: isLoading ? null : () => setState(() => _otpSent = false),
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: Text(ref.t('common.back')),
        ),
      ],
    );
  }
}
