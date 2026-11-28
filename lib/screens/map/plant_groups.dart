import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../providers/locale_provider.dart';

/// نصف قطر التجميع: النباتات المزروعة ضمن هذه المسافة تظهر بدبوس واحد.
const double kGroupRadiusMeters = 5;

/// مجموعة نباتات متقاربة (نبتة واحدة = مجموعة بعنصر واحد).
class PlantGroup {
  final List<Map<String, dynamic>> plants;
  LatLng center;

  /// عدد مجموعات الـ 5 أمتار المدموجة هنا (أكثر من 1 = دُمجت لأنها تتداخل على الشاشة).
  int parts = 1;

  PlantGroup(Map<String, dynamic> first)
      : plants = [first],
        center = LatLng(first['lat'] as double, first['lng'] as double);

  /// كل النباتات هنا ضمن 5 أمتار (مجموعة واحدة حقيقية).
  bool get isTight => parts == 1;

  /// دمج مجموعة أخرى (للعرض فقط عند تداخل الدبابيس).
  void absorb(PlantGroup other) {
    final n1 = plants.length, n2 = other.plants.length;
    center = LatLng(
      (center.latitude * n1 + other.center.latitude * n2) / (n1 + n2),
      (center.longitude * n1 + other.center.longitude * n2) / (n1 + n2),
    );
    plants.addAll(other.plants);
    parts += other.parts;
  }

  bool get isSingle => plants.length == 1;
  Map<String, dynamic> get first => plants.first;

  void add(Map<String, dynamic> p) {
    plants.add(p);
    // المركز = متوسط المواقع، حتى يقع الدبوس وسط النباتات
    final n = plants.length;
    center = LatLng(
      center.latitude + ((p['lat'] as double) - center.latitude) / n,
      center.longitude + ((p['lng'] as double) - center.longitude) / n,
    );
  }
}

/// المسافة بالأمتار (تقريب مستوٍ دقيق جداً لمسافات بضعة أمتار).
double _meters(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  final x = (lng2 - lng1) * math.pi / 180 * math.cos((lat1 + lat2) * math.pi / 360);
  final y = (lat2 - lat1) * math.pi / 180;
  return math.sqrt(x * x + y * y) * r;
}

/// يجمع النباتات المتقاربة (ضمن [radius] متر) — بشبكة خلايا حتى يبقى سريعاً
/// مع آلاف النباتات (كل نبتة تُقارن فقط بالمجموعات في الخلايا المجاورة).
List<PlantGroup> groupPlants(List<Map<String, dynamic>> plants, {double radius = kGroupRadiusMeters}) {
  final cellLat = radius / 111320.0;
  final cells = <(int, int), List<PlantGroup>>{};
  final groups = <PlantGroup>[];

  (int, int) cellOf(double lat, double lng) {
    final cellLng = cellLat / math.max(0.2, math.cos(lat * math.pi / 180));
    return ((lat / cellLat).floor(), (lng / cellLng).floor());
  }

  for (final p in plants) {
    final lat = p['lat'] as double, lng = p['lng'] as double;
    final (cy, cx) = cellOf(lat, lng);
    PlantGroup? target;
    var best = double.infinity;
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        for (final g in cells[(cy + dy, cx + dx)] ?? const <PlantGroup>[]) {
          // نقيس من أول نبتة في المجموعة (المرساة) حتى لا تتمدد المجموعة بلا حد
          final d = _meters(lat, lng, g.first['lat'] as double, g.first['lng'] as double);
          if (d <= radius && d < best) {
            best = d;
            target = g;
          }
        }
      }
    }
    if (target != null) {
      target.add(p);
    } else {
      final g = PlantGroup(p);
      groups.add(g);
      (cells[(cy, cx)] ??= []).add(g);
    }
  }
  return groups;
}

/// دمج المجموعات التي تتداخل دبابيسها على الشاشة عند مستوى التكبير الحالي
/// (المسافة بين المراكز أقل من [minPx] بكسل) — حتى لا يغطي دبوس دبوساً آخر.
/// [project] يحوّل الموقع إلى بكسل عند التكبير الحالي.
List<PlantGroup> mergeOverlapping(
  List<PlantGroup> groups,
  math.Point<double> Function(LatLng) project, {
  double minPx = 34,
}) {
  final out = <PlantGroup>[];
  final pts = <math.Point<double>>[];
  final cells = <(int, int), List<int>>{};
  for (final g in groups) {
    // نسخة حتى لا نعدّل مجموعات الـ 5 أمتار المخزّنة
    final copy = PlantGroup(g.plants.first)
      ..plants.addAll(g.plants.skip(1))
      ..center = g.center
      ..parts = g.parts;
    final p = project(copy.center);
    final cx = (p.x / minPx).floor(), cy = (p.y / minPx).floor();
    int? hit;
    for (var dy = -1; dy <= 1 && hit == null; dy++) {
      for (var dx = -1; dx <= 1 && hit == null; dx++) {
        for (final i in cells[(cx + dx, cy + dy)] ?? const <int>[]) {
          if (pts[i].distanceTo(p) < minPx) {
            hit = i;
            break;
          }
        }
      }
    }
    if (hit != null) {
      out[hit].absorb(copy);
    } else {
      out.add(copy);
      pts.add(p);
      (cells[(cx, cy)] ??= []).add(out.length - 1);
    }
  }
  return out;
}

/// "نبتتان" / "٣ نباتات" / "١٢ نبتة" (عربي)، أو "3 plants".
String plantCountLabel(int n, AppLanguage lang) {
  switch (lang.code) {
    case 'en':
      return '$n plants';
    case 'ku':
      return '$n ڕووەک';
    default:
      if (n == 2) return 'نبتتان';
      if (n <= 10) return '$n نباتات';
      return '$n نبتة';
  }
}

/// دبوس المجموعة: نفس دبوس النبتة تماماً (دبوس واحد فقط)، مع شارة صغيرة
/// بعدد النباتات المضافة إليه.
class PlantGroupPin extends StatelessWidget {
  final Color color; // لون أول نبتة (أو الحبر إذا اختلفت التصنيفات)
  final int count;
  const PlantGroupPin({super.key, required this.color, required this.count});

  @override
  Widget build(BuildContext context) {
    // العدد الحقيقي بلا حد أعلى — الشارة تتّسع حسب عدد الأرقام
    final label = '$count';
    return SizedBox(
      width: 52,
      height: 52,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // الدبوس نفسه — مطابق لدبوس النبتة الواحدة
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: const Color(0xFFF7F6F2),
              shape: BoxShape.circle,
              border: Border.all(color: inkColor, width: 1),
            ),
            padding: const EdgeInsets.all(2.5),
            child: Container(
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: const Icon(Icons.eco, size: 13, color: Color(0xFFF7F6F2)),
            ),
          ),
          // شارة العدد على حافة الدبوس
          PositionedDirectional(
            top: 4,
            start: 4,
            child: Container(
              constraints: const BoxConstraints(minWidth: 18),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: inkColor,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: const Color(0xFFF7F6F2), width: 1.5),
              ),
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: numberFont,
                  fontVariations: kNumberVariations,
                  fontSize: 10.5,
                  height: 1.1,
                  color: Color(0xFFF7F6F2),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// ورقة سفلية تعرض كل نباتات المجموعة بتفاصيلها؛ اختيار نبتة يفتح بطاقتها.
class PlantGroupSheet extends ConsumerWidget {
  final PlantGroup group;
  final Color Function(String? hex) colorOf;
  final void Function(Map<String, dynamic> plant) onSelect;
  const PlantGroupSheet({
    super.key,
    required this.group,
    required this.colorOf,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final lang = ref.watch(localeProvider);
    final plants = group.plants;

    // ملخص التصنيفات: "زيتون ٢ · نخيل ١"
    final byCategory = <String, int>{};
    for (final p in plants) {
      final cat = (p['category'] as String?)?.trim();
      if (cat != null && cat.isNotEmpty) byCategory[cat] = (byCategory[cat] ?? 0) + 1;
    }

    // أكثر من 4 نباتات: الورقة تبدأ من منتصف الشاشة وتُسحب للأعلى
    final many = plants.length > 4;

    Widget content(ScrollController? controller) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // مقبض السحب
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 36,
              height: 4,
              decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          // الرأس
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: inkColor, borderRadius: BorderRadius.circular(kRadius)),
                  alignment: Alignment.center,
                  child: Text(
                    '${plants.length}',
                    style: const TextStyle(
                      fontFamily: numberFont,
                      fontVariations: kNumberVariations,
                      fontSize: 22,
                      color: secondaryColor,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${plantCountLabel(plants.length, lang)} ${ref.t('map.groupHere')}',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.35, color: c.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        ref.t(group.isTight ? 'map.groupWithin' : 'map.groupNearby'),
                        style: TextStyle(fontSize: 13, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (byCategory.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final e in byCategory.entries)
                    _CategoryTag(
                      label: e.key,
                      count: e.value,
                      color: colorOf(plants.firstWhere((p) => p['category'] == e.key)['color'] as String?),
                    ),
                ],
              ),
            ),
          Container(height: 2, margin: const EdgeInsets.symmetric(horizontal: 20), color: c.ink),
          Flexible(
            child: ListView.builder(
              controller: controller,
              shrinkWrap: !many,
              padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.paddingOf(context).bottom),
              itemCount: plants.length,
              itemBuilder: (_, i) => _GroupRow(
                plant: plants[i],
                color: colorOf(plants[i]['color'] as String?),
                last: i == plants.length - 1,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelect(plants[i]);
                },
              ),
            ),
          ),
        ],
      );
    }

    if (!many) return content(null);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (_, controller) => content(controller),
    );
  }
}

class _CategoryTag extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  const _CategoryTag({required this.label, required this.count, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: c.ink)),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: TextStyle(
              fontFamily: numberFont,
              fontVariations: kNumberVariations,
              fontSize: 12.5,
              color: c.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// صف نبتة داخل المجموعة: صورة، اسم، تصنيف، الزارع، تاريخ الزراعة.
class _GroupRow extends ConsumerWidget {
  final Map<String, dynamic> plant;
  final Color color;
  final bool last;
  final VoidCallback onTap;
  const _GroupRow({required this.plant, required this.color, required this.last, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final images = (plant['images'] as List?)?.map((e) => e.toString()).toList();
    final image = (images != null && images.isNotEmpty) ? images.first : plant['image'] as String?;
    final name = (plant['name'] ?? '') as String;
    final category = plant['category'] as String?;
    final owner = plant['owner'] as String?;
    final ownerAvatar = plant['owner_avatar'] as String?;
    final date = plant['planting_date'] as String?;
    final campaign = plant['campaign'] as String?;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            // الصورة مع شريط بلون التصنيف
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadius),
              child: SizedBox(
                width: 64,
                height: 64,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (image != null && image.isNotEmpty)
                      CachedNetworkImage(
                        imageUrl: image,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => Container(color: c.surfaceAlt),
                        errorWidget: (_, _, _) => _noImage(c),
                      )
                    else
                      _noImage(c),
                    PositionedDirectional(
                      start: 0,
                      top: 0,
                      bottom: 0,
                      child: Container(width: 4, color: color),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: c.ink),
                        ),
                      ),
                      if (category != null && category.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(2),
                          ),
                          child: Text(
                            category,
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: context.isDark ? c.ink : Color.lerp(color, inkColor, 0.45)),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 9,
                        backgroundColor: c.surfaceAlt,
                        backgroundImage: (ownerAvatar != null && ownerAvatar.isNotEmpty)
                            ? CachedNetworkImageProvider(ownerAvatar)
                            : null,
                        child: (ownerAvatar == null || ownerAvatar.isEmpty)
                            ? Icon(Icons.person, size: 12, color: c.textMuted)
                            : null,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          owner ?? '—',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: c.textMuted),
                        ),
                      ),
                      if (date != null && date.isNotEmpty) ...[
                        Text('  ·  ', style: TextStyle(fontSize: 13, color: c.textMuted)),
                        Text(
                          date.length >= 10 ? date.substring(0, 10) : date,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(fontSize: 12.5, color: c.textMuted),
                        ),
                      ],
                    ],
                  ),
                  if (campaign != null && campaign.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.park_outlined, size: 14, color: context.isDark ? secondaryColor : primaryColor),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            campaign,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: context.isDark ? secondaryColor : primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_left, color: c.textMuted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _noImage(AppColors c) => Container(
        color: c.surfaceAlt,
        child: Icon(Icons.eco_outlined, color: c.textMuted, size: 24),
      );
}
