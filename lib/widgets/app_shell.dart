import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../l10n/translations.dart';

const double kNavBarHeight = 72;

/// وقت آخر ضغطة رجوع على الصفحة الرئيسية — للخروج بضغطتين متتاليتين.
DateTime? _lastBackPress;

/// ألوان الشريط السفلي (ثابتة في الوضعين: الشريط دائماً بلون الحبر).
const Color _navBg = inkColor;
const Color _navActive = Color(0xFFF7F6F2);
const Color _navIdle = Color(0xFFA9B2AA);

class AppShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;
  const AppShell({super.key, required this.navigationShell});

  int _navBarIndex() {
    final branch = navigationShell.currentIndex;
    if (branch >= 2) return branch + 1;
    return branch;
  }

  void _onTap(BuildContext context, int navIndex) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (navIndex == 2) {
      context.push('/plants/add');
      return;
    }
    final branch = navIndex > 2 ? navIndex - 1 : navIndex;
    // الضغط على تبويب يفتح دائماً صفحته الأساسية (مثلاً الرئيسية نفسها، لا آخر
    // صفحة فرعية فُتحت داخلها كالأبطال أو الحملات).
    navigationShell.goBranch(branch, initialLocation: true);
  }

  /// زر الرجوع من صفحات التبويبات الرئيسية:
  /// - من أي تبويب غير الرئيسية → نرجع للرئيسية.
  /// - من الرئيسية → أول ضغطة تُظهر تنبيه "اضغط مرة أخرى للخروج" مع اهتزاز خفيف،
  ///   والثانية خلال ثانيتين تُغلق التطبيق.
  /// الصفحة الأساسية لكل تبويب (بالترتيب نفسه لفروع الـ shell).
  static const _branchRoots = ['/home', '/blog', '/map', '/profile'];

  void _handleBack(BuildContext context, WidgetRef ref) {
    // داخل تبويب لكن على صفحة فرعية (مثل الأبطال أو تفاصيل نبتة) → نرجع لأساس التبويب.
    final path = GoRouter.of(context).routerDelegate.currentConfiguration.uri.path;
    final branch = navigationShell.currentIndex;
    final root = branch < _branchRoots.length ? _branchRoots[branch] : '/home';
    if (path != root) {
      HapticFeedback.selectionClick();
      context.go(root);
      return;
    }
    if (navigationShell.currentIndex != 0) {
      HapticFeedback.selectionClick();
      navigationShell.goBranch(0);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPress != null && now.difference(_lastBackPress!) < const Duration(seconds: 2)) {
      HapticFeedback.heavyImpact();
      SystemNavigator.pop();
      return;
    }
    _lastBackPress = now;
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        margin: const EdgeInsets.fromLTRB(40, 0, 40, 16),
        content: Row(
          children: [
            const Icon(Icons.exit_to_app_rounded, color: accentColor, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(ref.t('app.pressBackAgain'))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = _navBarIndex();

    Widget item(int index, IconData icon, IconData activeIcon, String label) {
      final selected = current == index;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            onTap: () => _onTap(context, index),
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: selected ? secondaryColor : Colors.transparent,
                    width: 3,
                  ),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(selected ? activeIcon : icon,
                      size: 23, color: selected ? _navActive : _navIdle),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? _navActive : _navIdle,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final addLabel = ref.t('home.addPlant');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack(context, ref);
      },
      child: Scaffold(
      body: navigationShell,
      backgroundColor: context.c.pageBg,
      bottomNavigationBar: Material(
        color: _navBg,
        // خط علوي رفيع يفصل الشريط عن الصفحات ذات الخلفية الداكنة (مثل الأبطال).
        shape: const Border(top: BorderSide(color: Color(0xFF3A463D))),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: kNavBarHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  item(0, Icons.home_outlined, Icons.home_rounded, ref.t('nav.home')),
                  item(1, Icons.article_outlined, Icons.article_rounded, ref.t('nav.blog')),
                  SizedBox(
                    width: 72,
                    child: Center(
                      child: Tooltip(
                        message: addLabel,
                        child: Semantics(
                          button: true,
                          label: addLabel,
                          excludeSemantics: true,
                          child: Material(
                            color: secondaryColor,
                            borderRadius: BorderRadius.circular(kRadius),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(kRadius),
                              onTap: () => _onTap(context, 2),
                              child: const SizedBox(
                                width: 54,
                                height: 54,
                                child: Icon(Icons.add_rounded, color: deepGreen, size: 30),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  item(3, Icons.map_outlined, Icons.map_rounded, ref.t('nav.map')),
                  item(4, Icons.person_outline_rounded, Icons.person_rounded, ref.t('nav.profile')),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }
}
