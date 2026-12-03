import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/api.dart';
import '../l10n/translations.dart';

/// يعرض تنبيه "تم حظر حسابك" مرة واحدة عندما تحظر الإدارة الحساب أثناء الجلسة،
/// ثم يرجع المستخدم للرئيسية كزائر (تسجيل الخروج يتم في AuthNotifier).
class AccountBlockedListener extends ConsumerStatefulWidget {
  final GoRouter router;
  final Widget child;
  const AccountBlockedListener({super.key, required this.router, required this.child});

  @override
  ConsumerState<AccountBlockedListener> createState() => _AccountBlockedListenerState();
}

class _AccountBlockedListenerState extends ConsumerState<AccountBlockedListener> {
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    accountBlockedSignal.addListener(_onBlocked);
  }

  @override
  void dispose() {
    accountBlockedSignal.removeListener(_onBlocked);
    super.dispose();
  }

  Future<void> _onBlocked() async {
    final message = accountBlockedSignal.value;
    if (message == null || _showing) return;
    final ctx = widget.router.routerDelegate.navigatorKey.currentContext;
    if (ctx == null) return;
    _showing = true;
    await showDialog<void>(
      context: ctx,
      barrierDismissible: false,
      builder: (dCtx) => AlertDialog(
        icon: const Icon(Icons.block_rounded, color: Colors.red, size: 36),
        title: Text(ref.t('banned.title'), textAlign: TextAlign.center),
        content: Text(
          message.isNotEmpty ? message : ref.t('banned.body'),
          textAlign: TextAlign.center,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dCtx).pop(),
            child: Text(ref.t('banned.ok')),
          ),
        ],
      ),
    );
    _showing = false;
    accountBlockedSignal.value = null;
    widget.router.go('/home');
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
