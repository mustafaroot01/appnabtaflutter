import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../config/theme.dart';

/// بطاقات المشاركة وشهادة المشاركة بهوية "شجرة وأثر".
/// تُرسم كـ Widgets عادية (حتى يكون تشكيل النص العربي صحيحاً)، ثم تُلتقط صورةً
/// وتُشارك (PNG) أو تُضمَّن في ملف PDF (الشهادة).

const _paper = Color(0xFFF7F6F2);
const _stone = Color(0xFFECEAE4);
const _muted = Color(0xFF545C55);
const _soft = Color(0xFFCFE0D3);

// ───────────────────────── الالتقاط والمشاركة ─────────────────────────

Future<Uint8List?> _capture(GlobalKey key, {double pixelRatio = 3}) async {
  final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) return null;
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data?.buffer.asUint8List();
}

Rect? _origin(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
}

/// يلتقط البطاقة صورة PNG ويفتح نافذة المشاركة (واتساب، إنستغرام…).
Future<void> sharePngCard(BuildContext context, GlobalKey key, {required String fileName, String? text}) async {
  final origin = _origin(context);
  final bytes = await _capture(key);
  if (bytes == null) return;
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: 'image/png', name: '$fileName.png')],
    text: text,
    sharePositionOrigin: origin,
  ));
}

/// يلتقط الشهادة ويضعها في صفحة PDF (A4 أفقي) ثم يشاركها.
Future<void> shareCertificatePdf(BuildContext context, GlobalKey key, {required String fileName}) async {
  final origin = _origin(context);
  final png = await _capture(key, pixelRatio: 4);
  if (png == null) return;
  final doc = pw.Document();
  final img = pw.MemoryImage(png);
  doc.addPage(pw.Page(
    pageFormat: pdf.PdfPageFormat.a4.landscape,
    margin: pw.EdgeInsets.zero,
    build: (_) => pw.FullPage(ignoreMargins: true, child: pw.Image(img, fit: pw.BoxFit.cover)),
  ));
  final bytes = await doc.save();
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: '$fileName.pdf')],
    sharePositionOrigin: origin,
  ));
}

/// نافذة معاينة من الأسفل: تعرض البطاقة كما ستُشارك، وزر للمشاركة.
Future<void> showSharePreview(
  BuildContext context, {
  required Widget card,
  required Size cardSize,
  required String buttonLabel,
  required Future<void> Function(BuildContext ctx, GlobalKey key) onShare,
}) {
  final key = GlobalKey();
  return showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (ctx) {
      var busy = false;
      return StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.6),
                  // FittedBox يصغّر العرض فقط؛ الالتقاط يتم بالحجم الحقيقي للبطاقة.
                  child: FittedBox(
                    child: RepaintBoundary(
                      key: key,
                      child: SizedBox.fromSize(size: cardSize, child: card),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Builder(
                  builder: (btnCtx) => ElevatedButton.icon(
                    onPressed: busy
                        ? null
                        : () async {
                            setSheet(() => busy = true);
                            try {
                              await onShare(btnCtx, key);
                            } finally {
                              if (ctx.mounted) setSheet(() => busy = false);
                            }
                          },
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: inkColor),
                          )
                        : const Icon(Icons.ios_share_rounded),
                    label: Text(buttonLabel),
                    style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 54)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

// ───────────────────────── عناصر مشتركة ─────────────────────────

class _Brand extends StatelessWidget {
  const _Brand();
  static const color = _paper;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(color: accentColor, shape: BoxShape.circle),
          child: const Icon(Icons.eco_outlined, size: 15, color: inkColor),
        ),
        const SizedBox(width: 8),
        Text(
          'شجرة وأثر',
          style: TextStyle(fontFamily: displayFont, fontSize: 15, fontWeight: FontWeight.w700, color: color),
        ),
      ],
    );
  }
}

Widget _photo(String? url, {double? height}) {
  final placeholder = Container(
    height: height,
    color: const Color(0xFF1E4A2F),
    child: const Center(child: Icon(Icons.eco_outlined, color: secondaryColor, size: 48)),
  );
  if (url == null) return placeholder;
  return CachedNetworkImage(
    imageUrl: url,
    height: height,
    width: double.infinity,
    fit: BoxFit.cover,
    placeholder: (_, _) => placeholder,
    errorWidget: (_, _, _) => placeholder,
  );
}

Widget _fact(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, color: _soft)),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _paper),
          ),
        ],
      ),
    );

// ───────────────────────── بطاقة النبتة ─────────────────────────

/// بطاقة مشاركة نبتة — 360×450 (تُلتقط ×3 = 1080×1350، مناسبة لإنستغرام).
class PlantShareCard extends StatelessWidget {
  static const size = Size(360, 450);

  final String name;
  final String? imageUrl;
  final String? category;
  final String? age;
  final String? place;
  final String? plantedOn;
  final String? ownerName;
  final String? ownerAvatarUrl;

  const PlantShareCard({
    super.key,
    required this.name,
    this.imageUrl,
    this.category,
    this.age,
    this.place,
    this.plantedOn,
    this.ownerName,
    this.ownerAvatarUrl,
  });

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: deepGreen,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Brand(),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadius),
              child: _photo(imageUrl, height: 210),
            ),
            const SizedBox(height: 14),
            if (category != null)
              Text(category!, style: const TextStyle(fontSize: 12, color: _soft)),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.3, color: _paper),
            ),
            const SizedBox(height: 10),
            Container(height: 1, color: const Color(0xFF2F5E40)),
            const SizedBox(height: 10),
            Row(
              children: [
                if (age != null) _fact('العمر', age!),
                if (place != null) _fact('المكان', place!),
                if (plantedOn != null) _fact('تاريخ الزراعة', plantedOn!),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                // الزارع: صورته واسمه
                if (ownerName != null) ...[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: accentColor, width: 2),
                    ),
                    child: ClipOval(
                      child: ownerAvatarUrl != null
                          ? CachedNetworkImage(
                              imageUrl: ownerAvatarUrl!,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => _initial(ownerName!),
                              placeholder: (_, _) => _initial(ownerName!),
                            )
                          : _initial(ownerName!),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: ownerName != null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('زرعها', style: TextStyle(fontSize: 10, color: _soft)),
                            Text(
                              ownerName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _paper),
                            ),
                          ],
                        )
                      : const Text(
                          'شاركنا في جعل مدينتنا أكثر خضرة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: _soft),
                        ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  color: accentColor,
                  child: const Text('#شجرة_وأثر',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: inkColor)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Widget _initial(String name) => Container(
      color: const Color(0xFF1E4A2F),
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name[0] : '؟',
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _paper),
      ),
    );

// ───────────────────────── بطاقة الحملة ─────────────────────────

class CampaignShareCard extends StatelessWidget {
  static const size = Size(360, 450);

  final String title;
  final String? coverUrl;
  final String? region;
  final int treesCount;
  final int goalTrees;
  final int progress;
  final int participants;
  final String? sponsorName;

  const CampaignShareCard({
    super.key,
    required this.title,
    this.coverUrl,
    this.region,
    required this.treesCount,
    required this.goalTrees,
    required this.progress,
    required this.participants,
    this.sponsorName,
  });

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: deepGreen,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Brand(),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadius),
              child: _photo(coverUrl, height: 170),
            ),
            const SizedBox(height: 14),
            const Text('حملة تشجير', style: TextStyle(fontSize: 12, color: _soft)),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.3, color: _paper),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progress / 100,
                minHeight: 8,
                backgroundColor: const Color(0xFF2F5E40),
                color: accentColor,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _fact('الأشجار', '$treesCount / $goalTrees'),
                _fact('المشاركون', '$participants'),
                if (region != null) _fact('المنطقة', region!),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    sponsorName != null ? 'برعاية $sponsorName' : 'انضم إلينا وازرع شجرة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _soft),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  color: accentColor,
                  child: const Text('#شجرة_وأثر',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: inkColor)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── شهادة المشاركة ─────────────────────────

/// شهادة مشاركة — نسبة A4 أفقي (842×595).
/// التخطيط: شريط جانبي أخضر (الهوية + ختم عدد الأشجار) ومساحة رئيسية ورقية
/// فيها العنوان والاسم ونص التقدير وجدول التفاصيل والتوقيع والراعي.
class CertificateCard extends StatelessWidget {
  static const size = Size(842, 595);

  final String participantName;
  final String campaignTitle;
  final int trees;
  final String? region;
  final String? endedOn;
  final String? sponsorName;
  final String? sponsorLogoUrl;

  const CertificateCard({
    super.key,
    required this.participantName,
    required this.campaignTitle,
    required this.trees,
    this.region,
    this.endedOn,
    this.sponsorName,
    this.sponsorLogoUrl,
  });

  // صياغة محايدة (بلا تذكير/تأنيث) + قواعد العدد: 3–10 أشجار، 11+ شجرة.
  String get _treesText => trees == 0
      ? 'للمشاركة الفاعلة'
      : trees == 1
          ? 'لزراعة شجرة واحدة'
          : trees == 2
              ? 'لزراعة شجرتين'
              : 'لزراعة $trees ${trees <= 10 ? 'أشجار' : 'شجرة'}';

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: _stone,
        padding: const EdgeInsets.all(14),
        child: Container(
          decoration: BoxDecoration(
            color: _paper,
            border: Border.all(color: inkColor, width: 2),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sideBand(),
              Expanded(child: _main()),
            ],
          ),
        ),
      ),
    );
  }

  /// الشريط الجانبي: الهوية بالأعلى، رسم ورقة، وختم عدد الأشجار بالأسفل.
  Widget _sideBand() {
    return Container(
      width: 190,
      color: deepGreen,
      padding: const EdgeInsets.fromLTRB(18, 26, 18, 26),
      child: Stack(
        children: [
          // رسم أوراق خفيف كخلفية
          Positioned.fill(child: CustomPaint(painter: _LeavesPainter())),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: _Brand()),
              const SizedBox(height: 6),
              const Text(
                'منصّة مجتمعية للتشجير',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10.5, color: _soft),
              ),
              const Spacer(),
              Center(
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _paper,
                    border: Border.all(color: accentColor, width: 4),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$trees',
                        style: const TextStyle(
                          fontFamily: numberFont,
                          fontVariations: kNumberVariations,
                          fontSize: 40,
                          height: 1.05,
                          color: deepGreen,
                        ),
                      ),
                      Text(
                        trees == 1 ? 'شجرة مزروعة' : (trees >= 3 && trees <= 10 ? 'أشجار مزروعة' : 'شجرة مزروعة'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _muted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                '#شجرة_وأثر',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: accentColor),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _main() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(44, 30, 40, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'شهادة مشاركة',
            style: TextStyle(fontFamily: displayFont, fontSize: 40, fontWeight: FontWeight.w700, height: 1.1, color: deepGreen),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(width: 56, height: 4, color: accentColor),
              const SizedBox(width: 6),
              Container(width: 18, height: 4, color: deepGreen),
            ],
          ),
          const SizedBox(height: 22),
          const Text('تُمنح هذه الشهادة إلى', style: TextStyle(fontSize: 14, color: _muted)),
          const SizedBox(height: 4),
          Text(
            participantName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, height: 1.35, color: inkColor),
          ),
          Container(height: 1.5, width: 300, color: inkColor),
          const SizedBox(height: 14),
          Text(
            // لا نكرّر كلمة "حملة" إن كان العنوان يبدأ بها.
            '$_treesText ضمن ${campaignTitle.trim().startsWith('حملة') ? '' : 'حملة '}«$campaignTitle»، تقديراً للمساهمة في زيادة الغطاء النباتي وجعل مدينتنا أكثر خضرة.',
            style: const TextStyle(fontSize: 16, height: 1.9, color: inkColor),
          ),
          const Spacer(),
          // جدول التفاصيل
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: inkColor, width: 2), bottom: BorderSide(color: Color(0xFFC2BFB4))),
            ),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                _detail('الحملة', campaignTitle, flex: 2),
                if (region != null) _detail('المنطقة', region!),
                if (endedOn != null) _detail('تاريخ الانتهاء', endedOn!, ltr: true),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // التوقيع
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(width: 170, height: 1.2, color: inkColor),
                  const SizedBox(height: 4),
                  const Text('إدارة منصّة شجرة وأثر',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: inkColor)),
                ],
              ),
              const Spacer(),
              if (sponsorName != null)
                Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('برعاية', style: TextStyle(fontSize: 11, color: _muted)),
                        Text(sponsorName!,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: inkColor)),
                      ],
                    ),
                    if (sponsorLogoUrl != null) ...[
                      const SizedBox(width: 10),
                      Container(
                        width: 52,
                        height: 52,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: const Color(0xFFC2BFB4)),
                        ),
                        child: CachedNetworkImage(imageUrl: sponsorLogoUrl!, fit: BoxFit.contain),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _detail(String label, String value, {int flex = 1, bool ltr = false}) => Expanded(
        flex: flex,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 11, color: _muted)),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: ltr ? TextDirection.ltr : null,
                textAlign: TextAlign.start,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: inkColor),
              ),
            ],
          ),
        ),
      );
}

/// أوراق خفيفة متناثرة على الشريط الأخضر (زخرفة).
class _LeavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = const Color(0xFF2F5E40)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    void leaf(Offset c, double s, double angle) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      final p = Path()
        ..moveTo(0, -s)
        ..quadraticBezierTo(s * 0.7, 0, 0, s)
        ..quadraticBezierTo(-s * 0.7, 0, 0, -s)
        ..moveTo(0, -s)
        ..lineTo(0, s);
      canvas.drawPath(p, stroke);
      canvas.restore();
    }

    leaf(Offset(size.width * 0.2, size.height * 0.32), 22, -0.5);
    leaf(Offset(size.width * 0.82, size.height * 0.40), 16, 0.6);
    leaf(Offset(size.width * 0.5, size.height * 0.50), 28, 0.2);
    leaf(Offset(size.width * 0.15, size.height * 0.62), 14, 0.9);
    leaf(Offset(size.width * 0.86, size.height * 0.20), 12, -0.8);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
