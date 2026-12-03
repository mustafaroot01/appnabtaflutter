import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/locale_provider.dart';
import '../../l10n/translations.dart';
import '../../models/user.dart';
import '../../utils/image_picker_web.dart';
import '../../services/content_service.dart';
import '../../services/account_service.dart';
import '../../services/app_config_service.dart';
import '../../services/reminder_service.dart';
import '../../config/theme.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/ui.dart';
import '../../config/api.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final ContentService _contentService = ContentService();
  final AccountService _accountService = AccountService();
  bool _editing = false;
  bool _saving = false;
  late TextEditingController _nameCtrl;
  late TextEditingController _emailCtrl;
  Uint8List? _avatarBytes;
  String? _error;
  AppConfig? _appConfig = AppConfigService.instance.cached;
  bool _reminderOn = true;

  @override
  void initState() {
    super.initState();
    ReminderService.instance.isEnabled().then((on) {
      if (mounted) setState(() => _reminderOn = on);
    });
    AppConfigService.instance.config(forceRefresh: true).then((cfg) {
      if (mounted && cfg != null) setState(() => _appConfig = cfg);
    });
    final user = ref.read(authProvider).user;
    _nameCtrl = TextEditingController(text: user?.name ?? '');
    _emailCtrl = TextEditingController(text: user?.email ?? '');
  }

  Future<void> _pickAvatar() async {
    final picked = await pickImage();
    if (picked != null && mounted) {
      setState(() => _avatarBytes = picked.bytes);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    setState(() { _saving = true; _error = null; });
    try {
      await ref.read(authProvider.notifier).updateProfile(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
        avatarBytes: _avatarBytes,
      );
      if (mounted) {
        setState(() {
          _editing = false;
          _saving = false;
          _avatarBytes = null;
        });
        // تنبيه عائم يختفي تلقائياً (كان شريطاً ثابتاً في الصفحة لا يختفي)
        HapticFeedback.lightImpact();
        AppToast.success(context, ref.t('profile.updated'));
      }
    } on DioException catch (e) {
      if (mounted) {
        final msg = (e.response?.data is Map && e.response?.data['message'] != null)
            ? e.response?.data['message'].toString()
            : ref.t('profile.updateFailed');
        setState(() { _error = msg; _saving = false; });
      }
    } catch (_) {
      if (mounted) setState(() { _error = ref.t('profile.updateFailed'); _saving = false; });
    }
  }

  // تدفّق حذف الحساب (امتثال لسياسات المتاجر)
  Future<void> _handleDeleteAccount() async {
    final (hasPending, _) = await _accountService.deletionStatus();
    if (!mounted) return;
    if (hasPending) {
      _showPendingDeletionSheet();
    } else {
      _showDeleteAccountSheet();
    }
  }

  void _showPendingDeletionSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(left: 20, right: 20, top: 18, bottom: MediaQuery.of(ctx).viewPadding.bottom + kNavBarHeight + 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.hourglass_top, color: context.c.warning),
              const SizedBox(width: 8),
              Expanded(child: Text(ref.t('account.pendingTitle'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
            ]),
            const SizedBox(height: 12),
            Text(ref.t('account.pendingBody'), style: TextStyle(color: context.c.textMuted, height: 1.6)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: () async {
                  try {
                    await _accountService.cancelDeletion();
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      AppToast.success(context, ref.t('account.cancelled'));
                    }
                  } catch (_) {}
                },
                icon: const Icon(Icons.undo),
                label: Text(ref.t('account.cancelRequest')),
                style: OutlinedButton.styleFrom(foregroundColor: context.scheme.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteAccountSheet() {
    final passCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    bool busy = false;
    String? error;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(left: 20, right: 20, top: 16, bottom: MediaQuery.of(ctx).viewPadding.bottom + kNavBarHeight + 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(width: 44, height: 4,
                      decoration: BoxDecoration(color: context.c.border, borderRadius: BorderRadius.circular(2))),
                ),
                const SizedBox(height: 16),
                Row(children: [
                  Icon(Icons.warning_amber_rounded, color: context.c.danger),
                  const SizedBox(width: 8),
                  Expanded(child: Text(ref.t('account.deleteTitle'),
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.c.danger))),
                ]),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.c.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(kRadius),
                    border: Border.all(color: context.c.danger.withValues(alpha: 0.3)),
                  ),
                  child: Text(ref.t('account.deleteWarning'),
                      style: TextStyle(color: context.c.textMuted, height: 1.6, fontSize: 13)),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: ref.t('account.deleteReason'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: ref.t('account.confirmPassword'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    errorText: error,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius)),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: busy ? null : () async {
                      if (passCtrl.text.isEmpty) {
                        setSheet(() => error = ref.t('common.required'));
                        return;
                      }
                      setSheet(() { busy = true; error = null; });
                      try {
                        final msg = await _accountService.requestDeletion(
                          password: passCtrl.text, reason: reasonCtrl.text.trim());
                        if (ctx.mounted) Navigator.pop(ctx);
                        // بعد إرسال طلب الحذف تنتهي الجلسة ويُسجَّل الخروج
                        await ref.read(authProvider.notifier).logout();
                        if (mounted) {
                          AppToast.success(context, msg);
                          context.go('/');
                        }
                      } on DioException catch (e) {
                        final m = (e.response?.data is Map) ? e.response?.data['message']?.toString() : null;
                        setSheet(() { busy = false; error = m ?? ref.t('profile.updateFailed'); });
                      } catch (_) {
                        setSheet(() { busy = false; error = ref.t('profile.updateFailed'); });
                      }
                    },
                    icon: busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.person_remove),
                    label: Text(ref.t('account.sendRequest')),
                    style: FilledButton.styleFrom(backgroundColor: context.c.danger),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showChangePasswordDialog() {
    final currentPassCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    String? dialogError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(ref.t('auth.changePassword')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dialogError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(dialogError!, style: TextStyle(color: Colors.red.shade700, fontSize: 13)),
                ),
              TextField(
                controller: currentPassCtrl,
                obscureText: true,
                decoration: InputDecoration(labelText: ref.t('auth.currentPassword')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: newPassCtrl,
                obscureText: true,
                decoration: InputDecoration(labelText: ref.t('auth.newPassword')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmPassCtrl,
                obscureText: true,
                decoration: InputDecoration(labelText: ref.t('auth.confirmPassword')),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ref.t('common.cancel'))),
            FilledButton(
              onPressed: () async {
                if (newPassCtrl.text.length < 6) {
                  setDialogState(() => dialogError = ref.t('auth.newPassMin6'));
                  return;
                }
                if (newPassCtrl.text != confirmPassCtrl.text) {
                  setDialogState(() => dialogError = ref.t('auth.passMismatch'));
                  return;
                }
                try {
                  final dio = createDio();
                  await dio.put('/citizen/profile/password', data: {
                    'current_password': currentPassCtrl.text,
                    'password': newPassCtrl.text,
                    'password_confirmation': confirmPassCtrl.text,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    AppToast.success(context, ref.t('auth.passChanged'));
                  }
                } on DioException catch (e) {
                  final msg = (e.response?.data is Map && e.response?.data['message'] != null)
                      ? e.response?.data['message']
                      : ref.t('auth.changePassFailed');
                  setDialogState(() => dialogError = msg);
                } catch (_) {
                  setDialogState(() => dialogError = ref.t('auth.changePassFailed'));
                }
              },
              child: Text(ref.t('add.change')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;

    return Scaffold(
      backgroundColor: context.c.pageBg,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              children: [
                if (user != null) ...[
                  _buildHeader(user),
                  const SizedBox(height: 24),
                  if (_error != null) _banner(_error!, isError: true),
                  if (_editing) _buildEditCard() else _buildInfoCard(user),
                  const SizedBox(height: 24),
                ] else ...[
                  _guestCard(context),
                  const SizedBox(height: 24),
                ],
                _buildActions(context, user),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// بطاقة دعوة لتسجيل الدخول تظهر للزائر أعلى الإعدادات.
  Widget _guestCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: deepGreen,
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ref.t('auth.welcome'),
            style: TextStyle(fontFamily: displayFont, color: const Color(0xFFF7F6F2), fontSize: 24, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(ref.t('profile.loginToManage'), style: const TextStyle(color: Color(0xFFCFE0D3), fontSize: 13.5)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () => context.go('/login'),
                  style: ElevatedButton.styleFrom(minimumSize: const Size(0, 48)),
                  child: Text(ref.t('auth.login')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => context.go('/register'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFF7F6F2),
                    side: const BorderSide(color: Color(0xFFF7F6F2), width: 1.5),
                    minimumSize: const Size(0, 48),
                  ),
                  child: Text(ref.t('profile.newAccount')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(User user) {
    final c = context.c;
    final verified = user.status == 'active';
    return Row(
      children: [
        Semantics(
          button: _editing,
          label: ref.t('profile.tapPhoto'),
          child: GestureDetector(
            onTap: _editing ? _pickAvatar : null,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: c.surfaceAlt,
                  backgroundImage: _avatarBytes != null
                      ? MemoryImage(_avatarBytes!)
                      : (user.avatar != null ? NetworkImage(user.avatar!) : null) as ImageProvider?,
                  child: (_avatarBytes == null && user.avatar == null)
                      ? Text(
                          user.name.isNotEmpty ? user.name[0] : '?',
                          style: TextStyle(fontFamily: displayFont, fontSize: 30, color: c.ink),
                        )
                      : null,
                ),
                if (_editing)
                  PositionedDirectional(
                    bottom: -2,
                    end: -2,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(color: accentColor, shape: BoxShape.circle),
                      child: const Icon(Icons.photo_camera_outlined, size: 16, color: inkColor),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.35, color: c.ink),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  StatusChip(
                    status: verified ? 'approved' : 'rejected',
                    label: verified ? ref.t('profile.active') : ref.t('profile.banned'),
                  ),
                  if (user.accountType != null) OutlineTag(user.accountType!['name'] ?? ''),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _banner(String text, {required bool isError}) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isError ? c.dangerTint : c.successTint,
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: isError ? c.danger : c.success),
        ),
        child: Text(text, style: TextStyle(color: c.ink, fontSize: 13.5)),
      ),
    );
  }

  Widget _buildInfoCard(User user) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(ref.t('profile.personalInfo'), onEdit: () => setState(() { _editing = true; _error = null; })),
        InfoLine(label: ref.t('auth.name'), value: user.name),
        InfoLine(label: ref.t('auth.phoneLabel'), value: user.phone, ltr: true),
        if (user.email != null && user.email!.isNotEmpty)
          InfoLine(label: ref.t('auth.email'), value: user.email!, ltr: true),
        if (user.accountType != null)
          InfoLine(label: ref.t('auth.accountType'), value: user.accountType!['name'] ?? ''),
        if (user.governorate != null)
          InfoLine(label: ref.t('auth.governorate'), value: user.governorate!['name'] ?? ''),
        if (user.district != null)
          InfoLine(label: ref.t('auth.district'), value: user.district!['name'] ?? ''),
      ],
    );
  }

  Widget _sectionTitle(String title, {VoidCallback? onEdit}) {
    return SectionHeader(
      title,
      action: onEdit == null
          ? null
          : InkWell(
              onTap: onEdit,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.edit_outlined, size: 16, color: context.scheme.primary),
                    const SizedBox(width: 4),
                    Text(ref.t('common.edit'),
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.scheme.primary)),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildEditCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(ref.t('profile.editInfo')),
        const SizedBox(height: 12),
        TextField(
          controller: _nameCtrl,
          decoration: InputDecoration(labelText: ref.t('auth.name')),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: ref.t('auth.emailOpt')),
        ),
        const SizedBox(height: 10),
        Text(ref.t('profile.tapPhoto'), style: TextStyle(fontSize: 12.5, color: context.c.textMuted)),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: _saving ? null : _saveProfile,
                child: _saving
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF7F6F2)))
                    : Text(ref.t('profile.saveChanges')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : () => setState(() { _editing = false; _error = null; _avatarBytes = null; }),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 54)),
                child: Text(ref.t('common.cancel')),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActions(BuildContext context, User? user) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(ref.t('settings.settings')),
        _themeTile(context),
        _languageTile(context),
        if (user != null && ReminderService.instance.supported) _reminderTile(),
        _actionTile(icon: Icons.privacy_tip_outlined, label: ref.t('settings.privacy'), color: c.ink, onTap: _showPrivacyPolicy),
        _actionTile(icon: Icons.info_outline, label: ref.t('settings.about'), color: c.ink, onTap: _showAbout),
        if ((_appConfig?.social ?? const {}).isNotEmpty) ...[
          const SizedBox(height: 24),
          SectionHeader(ref.t('settings.followUs')),
          for (final e in _appConfig!.social.entries) _socialTile(e.key, e.value),
        ],
        if (user != null) ...[
          const SizedBox(height: 24),
          SectionHeader(ref.t('settings.account')),
          _actionTile(
            icon: Icons.lock_outline,
            label: ref.t('auth.changePassword'),
            color: c.ink,
            onTap: _showChangePasswordDialog,
          ),
          _actionTile(
            icon: Icons.logout,
            label: ref.t('auth.logout'),
            color: c.ink,
            bold: true,
            onTap: () async {
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) context.go('/');
            },
          ),
          _actionTile(
            icon: Icons.person_remove_outlined,
            label: ref.t('account.delete'),
            color: c.danger,
            last: true,
            onTap: _handleDeleteAccount,
          ),
        ],
        const SizedBox(height: 20),
        Center(
          child: Text('${ref.t('app.name')} · 1.0.0', style: TextStyle(fontSize: 12, color: c.textMuted)),
        ),
      ],
    );
  }


  // المحتوى الافتراضي (يُستخدم عند تعذّر الجلب من الخادم)
  static const List<(String, String)> _privacyDefaults = [
    ('المعلومات التي نجمعها',
        'نجمع المعلومات التي تزوّدنا بها عند إنشاء حسابك (الاسم، رقم الهاتف، البريد الإلكتروني، المحافظة والقضاء)، إضافةً إلى بيانات النباتات التي تضيفها (الموقع الجغرافي، الصور، الوصف).'),
    ('كيف نستخدم معلوماتك',
        'نستخدم بياناتك لتشغيل خدمات التطبيق: توثيق النباتات وعرضها على الخريطة، متابعة الري والبلاغات، والتواصل معك عبر رمز التحقق. لا نبيع بياناتك الشخصية لأي طرف ثالث.'),
    ('الموقع الجغرافي',
        'نطلب إذن الوصول لموقعك فقط عند إضافة نبتة لتحديد مكانها بدقة. يمكنك رفض الإذن وإدخال الموقع يدويًا أو اختياره من الخريطة.'),
    ('الصور',
        'الصور التي ترفعها تُستخدم لعرض النباتات داخل التطبيق ولوحة الإدارة. تأكّد من عدم رفع صور تحتوي على بيانات شخصية حسّاسة.'),
    ('أمان البيانات',
        'نتّخذ إجراءات معقولة لحماية بياناتك. تُرسل كلمات المرور مُعمّاة ولا تُخزَّن كنص صريح.'),
    ('حقوقك',
        'يمكنك تعديل بيانات حسابك أو حذف نباتاتك في أي وقت من داخل التطبيق. للتواصل بخصوص الخصوصية، راجع إدارة المنصة.'),
  ];

  static const List<(String, String)> _aboutDefaults = [
    ('شجرة وأثر',
        'منصّة مجتمعية لتوثيق ومتابعة الغطاء النباتي في مدينتك. سجّل نباتاتك، تابع نموّها على الخريطة، وساهم مع مجتمعك في بيئة أكثر خضرة.'),
    ('الإصدار', '1.0.0'),
  ];

  // يجلب المحتوى من الخادم (قابل للتعديل من لوحة التحكم) ويعرضه، مع التراجع للافتراضي
  Future<void> _showRemoteContent({
    required String key,
    required String fallbackTitle,
    required IconData icon,
    required List<(String, String)> fallbackSections,
  }) async {
    final fetched = await _contentService.fetch(key);
    if (!mounted) return;
    final title = fetched?.$1.isNotEmpty == true ? fetched!.$1 : fallbackTitle;
    final sections = (fetched != null && fetched.$2.isNotEmpty) ? fetched.$2 : fallbackSections;
    _showInfoSheet(title: title, icon: icon, sections: sections);
  }

  void _showPrivacyPolicy() => _showRemoteContent(
        key: 'privacy_policy',
        fallbackTitle: ref.t('settings.privacy'),
        icon: Icons.privacy_tip_outlined,
        fallbackSections: _privacyDefaults,
      );

  void _showAbout() => _showRemoteContent(
        key: 'about',
        fallbackTitle: ref.t('settings.about'),
        icon: Icons.eco,
        fallbackSections: _aboutDefaults,
      );

  void _showInfoSheet({
    required String title,
    required IconData icon,
    required List<(String, String)> sections,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        minChildSize: 0.5,
        builder: (ctx, scroll) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 44, height: 4,
              decoration: BoxDecoration(color: ctx.c.border, borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ctx.scheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(kRadius),
                    ),
                    child: Icon(icon, color: ctx.scheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                controller: scroll,
                padding: const EdgeInsets.all(20),
                itemCount: sections.length,
                separatorBuilder: (_, __) => const SizedBox(height: 18),
                itemBuilder: (_, i) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sections[i].$1,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: ctx.scheme.primary)),
                    const SizedBox(height: 6),
                    Text(sections[i].$2,
                        style: TextStyle(fontSize: 13.5, height: 1.7, color: ctx.c.textMuted)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// مجموعة أزرار متلاصقة (أسلوب التصميم) للاختيار بين خيارات قليلة.
  Widget _segmented<T>({
    required String semanticsLabel,
    required List<(T, String)> options,
    required T selected,
    required ValueChanged<T> onSelect,
  }) {
    final c = context.c;
    return Semantics(
      label: semanticsLabel,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: c.ink),
          borderRadius: BorderRadius.circular(kRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < options.length; i++)
              Semantics(
                button: true,
                selected: options[i].$1 == selected,
                child: InkWell(
                  onTap: () => onSelect(options[i].$1),
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 52, minHeight: 40),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: options[i].$1 == selected ? c.ink : Colors.transparent,
                      border: i > 0 ? BorderDirectional(start: BorderSide(color: c.border)) : null,
                    ),
                    child: Text(
                      options[i].$2,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: options[i].$1 == selected ? FontWeight.w600 : FontWeight.w400,
                        color: options[i].$1 == selected ? c.pageBg : c.ink,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// تذكير السقي: مفتاح تشغيل + وصف + زر تجربة.
  Widget _reminderTile() {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.water_drop_outlined, size: 20, color: c.ink),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ref.t('settings.wateringReminder'), style: TextStyle(fontSize: 16, color: c.ink)),
                    const SizedBox(height: 2),
                    Text(ref.t('settings.wateringReminderSub'),
                        style: TextStyle(fontSize: 12.5, height: 1.5, color: c.textMuted)),
                  ],
                ),
              ),
              Switch(
                value: _reminderOn,
                onChanged: (v) async {
                  setState(() => _reminderOn = v);
                  final ok = await ReminderService.instance.setEnabled(v);
                  if (!mounted) return;
                  if (v && !ok) {
                    setState(() => _reminderOn = false);
                    AppToast.warning(context, ref.t('settings.reminderDenied'));
                  }
                },
              ),
            ],
          ),
          if (_reminderOn)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 32),
              child: TextButton.icon(
                onPressed: () => ReminderService.instance.showTest(),
                icon: const Icon(Icons.notifications_active_outlined, size: 18),
                label: Text(ref.t('settings.reminderTest')),
              ),
            ),
        ],
      ),
    );
  }

  Widget _settingRow(String label, Widget control) {
    final c = context.c;
    return Container(
      constraints: const BoxConstraints(minHeight: 62),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 16, color: c.ink))),
          control,
        ],
      ),
    );
  }

  Widget _languageTile(BuildContext context) {
    final lang = ref.watch(localeProvider);
    return _settingRow(
      tr('settings.language', lang),
      _segmented<AppLanguage>(
        semanticsLabel: tr('settings.language', lang),
        options: [for (final l in AppLanguage.values) (l, l.label)],
        selected: lang,
        onSelect: (l) => ref.read(localeProvider.notifier).set(l),
      ),
    );
  }

  /// مُبدّل وضع العرض: فاتح / داكن / تلقائي.
  Widget _themeTile(BuildContext context) {
    final mode = ref.watch(themeModeProvider);
    return _settingRow(
      ref.t('settings.displayMode'),
      _segmented<ThemeMode>(
        semanticsLabel: ref.t('settings.displayMode'),
        options: [
          (ThemeMode.light, ref.t('settings.light')),
          (ThemeMode.dark, ref.t('settings.dark')),
          (ThemeMode.system, ref.t('settings.system')),
        ],
        selected: mode,
        onSelect: (m) => ref.read(themeModeProvider.notifier).set(m),
      ),
    );
  }

  /// صف رابط تواصل اجتماعي (يفتح خارج التطبيق).
  Widget _socialTile(String network, String url) {
    final c = context.c;
    final (IconData icon, Color color) = switch (network) {
      'instagram' => (Icons.camera_alt_outlined, const Color(0xFFD62976)),
      'facebook' => (Icons.facebook_rounded, const Color(0xFF1877F2)),
      'whatsapp' => (Icons.chat_rounded, const Color(0xFF25D366)),
      _ => (Icons.music_note_rounded, context.isDark ? const Color(0xFFF7F6F2) : inkColor),
    };
    return InkWell(
      onTap: () async {
        final ok = await openExternal(url);
        if (!ok && mounted) AppToast.error(context, ref.t('blog.linkFailed'));
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(kRadius),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(ref.t('social.$network'), style: TextStyle(fontSize: 16, color: c.ink)),
            ),
            Icon(Icons.open_in_new_rounded, color: c.textMuted, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool bold = false,
    bool last = false,
  }) {
    final c = context.c;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 16, fontWeight: bold ? FontWeight.w600 : FontWeight.w400, color: color),
              ),
            ),
            Icon(Icons.chevron_left, color: c.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}
