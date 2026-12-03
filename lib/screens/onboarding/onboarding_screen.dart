import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageCtrl = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _finish(String route) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_completed', true);
    if (mounted) context.go(route);
  }

  void _next() {
    if (_page == 0) {
      _pageCtrl.animateToPage(
        1,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finish('/home');
    }
  }

  // ألوان شاشة الترحيب (ثابتة في الوضعين: خلفية خضراء داكنة).
  static const _bg = deepGreen;
  static const _fg = Color(0xFFF7F6F2);

  String _plain(String s) =>
      s.replaceAll(RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true), '').trim();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Center(
          // على الآيباد: عرض وارتفاع محدودان حتى يتوسط المحتوى الشاشة بدل فراغ كبير
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540, maxHeight: 920),
            child: Column(
              children: [
                // الشريط العلوي
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 12, 0),
                  child: Row(
                    children: [
                      Text(
                        ref.t('app.name'),
                        style: TextStyle(fontFamily: displayFont, fontSize: 20, fontWeight: FontWeight.w600, color: _fg),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => _finish('/home'),
                        style: TextButton.styleFrom(foregroundColor: _fg, minimumSize: const Size(48, 44)),
                        child: Text(ref.t('onboard.skip'), style: const TextStyle(fontSize: 15)),
                      ),
                    ],
                  ),
                ),

                // الصفحات الترحيبية (صفحتان)
                Expanded(
                  child: PageView(
                    controller: _pageCtrl,
                    onPageChanged: (i) => setState(() => _page = i),
                    children: [
                      _WelcomeSlide(
                        visual: const _SlideArt(kind: 0),
                        title: _plain(ref.t('onboard.title1')),
                        body: ref.t('onboard.body1'),
                        pills: [
                          (Icons.my_location_rounded, ref.t('onboard.pill1a')),
                          (Icons.map_outlined, ref.t('onboard.pill1b')),
                          (Icons.photo_camera_outlined, ref.t('onboard.pill1c')),
                        ],
                      ),
                      _WelcomeSlide(
                        visual: const _SlideArt(kind: 1),
                        title: _plain(ref.t('onboard.title2')),
                        body: ref.t('onboard.body2'),
                        pills: [
                          (Icons.forest_outlined, ref.t('onboard.pill2a')),
                          (Icons.emoji_events_outlined, ref.t('onboard.pill2b')),
                          (Icons.groups_outlined, ref.t('onboard.pill2c')),
                        ],
                      ),
                    ],
                  ),
                ),

                // المؤشرات + الأزرار السفلية
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        label: '${_page + 1} / 2',
                        child: Row(
                          children: List.generate(2, (i) {
                            final active = i == _page;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 240),
                              margin: const EdgeInsetsDirectional.only(end: 6),
                              width: active ? 28 : 12,
                              height: 4,
                              color: active ? accentColor : const Color(0xFF5E8A6C),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _next,
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 56),
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(_page == 0 ? ref.t('onboard.next') : ref.t('onboard.start')),
                            ),
                            const Icon(Icons.chevron_left, size: 24),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 44,
                        width: double.infinity,
                        child: TextButton(
                          onPressed: () => _finish('/login'),
                          style: TextButton.styleFrom(foregroundColor: _fg),
                          child: Text(
                            ref.t('onboard.haveAccountLogin'),
                            style: const TextStyle(
                              fontSize: 14.5,
                              decoration: TextDecoration.underline,
                              decorationColor: _fg,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// رسم بسيط لكل شريحة: نبتة تنمو (١) أو منصّة الأبطال (٢).
class _SlideArt extends StatelessWidget {
  final int kind;
  const _SlideArt({required this.kind});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 230,
      width: double.infinity,
      child: CustomPaint(painter: _ArtPainter(kind)),
    );
  }
}

class _ArtPainter extends CustomPainter {
  final int kind;
  _ArtPainter(this.kind);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final ground = size.height - 20;
    final line = Paint()
      ..color = const Color(0xFF5E8A6C)
      ..strokeWidth = 1.5;
    // الأرض
    canvas.drawLine(Offset(cx - 150, ground), Offset(cx + 150, ground), line);
    canvas.drawLine(Offset(cx - 120, ground + 12), Offset(cx - 70, ground + 12), line);
    canvas.drawLine(Offset(cx - 40, ground + 12), Offset(cx + 50, ground + 12), line);
    canvas.drawLine(Offset(cx + 80, ground + 12), Offset(cx + 130, ground + 12), line);
    // الشمس
    canvas.drawCircle(Offset(cx + 110, 34), 22, Paint()..color = accentColor);

    final leafFill = Paint()..color = primaryColor;
    final leafStroke = Paint()
      ..color = secondaryColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    if (kind == 0) {
      // الساق
      canvas.drawLine(
        Offset(cx, ground),
        Offset(cx, 60),
        Paint()
          ..color = secondaryColor
          ..strokeWidth = 3,
      );
      // ورقة يسار
      final l = Path()
        ..moveTo(cx, 150)
        ..cubicTo(cx - 45, 146, cx - 82, 118, cx - 94, 70)
        ..cubicTo(cx - 45, 72, cx - 9, 100, cx, 150)
        ..close();
      // ورقة يمين
      final r = Path()
        ..moveTo(cx, 116)
        ..cubicTo(cx + 45, 112, cx + 84, 84, cx + 94, 30)
        ..cubicTo(cx + 42, 34, cx + 7, 64, cx, 116)
        ..close();
      for (final p in [l, r]) {
        canvas.drawPath(p, leafFill);
        canvas.drawPath(p, leafStroke);
      }
      // البرعم
      final bud = Path()
        ..moveTo(cx, 64)
        ..cubicTo(cx - 13, 44, cx - 11, 20, cx, 2)
        ..cubicTo(cx + 11, 20, cx + 13, 44, cx, 64)
        ..close();
      canvas.drawPath(bud, Paint()..color = secondaryColor);
    } else {
      // منصّة بثلاث درجات
      const slab = Color(0xFF1E4A2F);
      final w = 70.0;
      final heights = [70.0, 110.0, 52.0];
      final colors = [const Color(0xFFF7F6F2), accentColor, secondaryColor];
      for (var i = 0; i < 3; i++) {
        final left = cx - w * 1.5 - 6 + i * (w + 6);
        final rect = Rect.fromLTWH(left, ground - heights[i], w, heights[i]);
        canvas.drawRect(rect, Paint()..color = slab);
        canvas.drawLine(rect.topLeft, rect.topRight,
            Paint()
              ..color = colors[i]
              ..strokeWidth = 3);
        canvas.drawCircle(Offset(rect.center.dx, rect.top - 26), i == 1 ? 18 : 14, Paint()..color = colors[i]);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ArtPainter old) => old.kind != kind;
}

class _WelcomeSlide extends StatelessWidget {
  final Widget visual;
  final String title;
  final String body;
  final List<(IconData, String)> pills;
  const _WelcomeSlide({
    required this.visual,
    required this.title,
    required this.body,
    required this.pills,
  });

  @override
  Widget build(BuildContext context) {
    const fg = Color(0xFFF7F6F2);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          visual,
          const SizedBox(height: 20),
          Text(
            title,
            style: TextStyle(fontFamily: displayFont, fontSize: 32, fontWeight: FontWeight.w700, height: 1.3, color: fg),
          ),
          const SizedBox(height: 10),
          Text(body, style: const TextStyle(color: Color(0xFFCFE0D3), fontSize: 15, height: 1.7)),
          const SizedBox(height: 16),
          Container(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFF2F5E40)))),
            child: Column(
              children: [
                for (final p in pills)
                  Container(
                    constraints: const BoxConstraints(minHeight: 42),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFF2F5E40)))),
                    child: Row(
                      children: [
                        Icon(p.$1, size: 18, color: secondaryColor),
                        const SizedBox(width: 10),
                        Expanded(child: Text(p.$2, style: const TextStyle(fontSize: 14, color: fg))),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
