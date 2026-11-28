import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../services/plant_service.dart';
import '../../providers/auth_provider.dart';
import '../../models/plant.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/report_dialog.dart';
import '../../widgets/image_carousel.dart';
import '../../widgets/ui.dart';
import '../../widgets/share_cards.dart';
import '../../l10n/translations.dart';
import '../../config/theme.dart';

class PlantDetailScreen extends ConsumerStatefulWidget {
  final int id;
  const PlantDetailScreen({super.key, required this.id});

  @override
  ConsumerState<PlantDetailScreen> createState() => _PlantDetailScreenState();
}

class _PlantDetailScreenState extends ConsumerState<PlantDetailScreen> {
  final PlantService _service = PlantService();
  Plant? _plant;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final plant = await _service.show(widget.id);
      if (mounted) setState(() { _plant = plant; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _water() async {
    try {
      await _service.water(widget.id);
      if (mounted) {
        AppToast.success(context, ref.t('plant.watered'));
        _load();
      }
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      // رسالة السيرفر الحقيقية (مثل منع السقي قبل مرور 24 ساعة)
      String msg = ref.t('plant.water');
      final isCooldown = e.response?.statusCode == 422;
      if (data is Map && data['message'] != null) {
        msg = data['message'].toString();
      }
      if (isCooldown) {
        AppToast.warning(context, msg);
      } else {
        AppToast.error(context, msg);
      }
    } catch (_) {
      if (mounted) AppToast.error(context, ref.t('plant.water'));
    }
  }

  Future<void> _delete() async {
    final c = context.c;
    final confirm = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 24, 20, MediaQuery.of(ctx).viewPadding.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.delete_outline_rounded, color: c.danger, size: 30),
            const SizedBox(height: 12),
            Text(
              ref.t('detail.deletePlant'),
              style: TextStyle(fontFamily: displayFont, fontSize: 24, fontWeight: FontWeight.w700, color: c.ink),
            ),
            const SizedBox(height: 6),
            Text(ref.t('plant.deleteConfirm'), style: TextStyle(color: c.textMuted, fontSize: 14)),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(ref.t('common.cancel')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(ref.t('common.delete')),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.danger,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 50),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (confirm == true && mounted) {
      final deletedMsg = ref.t('detail.deleted');
      AppToast.success(context, deletedMsg);
      try {
        await _service.delete(widget.id);
      } catch (_) {
        if (mounted) AppToast.error(context, ref.t('campaign.opFailed'));
        return;
      }
      if (mounted) context.go('/my-plants');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_plant == null) {
      return Scaffold(appBar: AppBar(), body: Center(child: Text(ref.t('detail.notFound'))));
    }

    final c = context.c;
    final p = _plant!;
    final catName = p.category?['name'] as String?;

    return Scaffold(
      backgroundColor: c.pageBg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: ref.t('common.back'),
          onPressed: () => context.go('/my-plants'),
        ),
        titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: c.ink),
        title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share_rounded),
            tooltip: ref.t('share.plant'),
            onPressed: () => _share(p),
          ),
          IconButton(
            icon: Icon(Icons.delete_outline, color: c.danger),
            tooltip: ref.t('detail.deletePlant'),
            onPressed: _delete,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                // صور النبتة كعرض شرائح مع شارة الحالة
                Stack(
                  children: [
                    ImageCarousel(images: p.images, borderRadius: BorderRadius.circular(kRadius)),
                    PositionedDirectional(
                      top: 12,
                      start: 12,
                      child: StatusChip(status: p.status, label: p.statusLabel),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  p.name,
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.35, color: c.ink),
                ),
                if (catName != null && catName.isNotEmpty)
                  Text(catName, style: TextStyle(color: c.textMuted, fontSize: 14)),

                // شارة الحملة — تظهر فقط إذا كانت النبتة ضمن حملة
                if (p.campaign != null) ...[
                  const SizedBox(height: 14),
                  Material(
                    color: inkColor,
                    borderRadius: BorderRadius.circular(kRadius),
                    child: InkWell(
                      onTap: () => context.go('/campaigns/${p.campaign!['slug']}'),
                      borderRadius: BorderRadius.circular(kRadius),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            const Icon(Icons.groups_outlined, color: accentColor, size: 22),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(ref.t('campaign.within'),
                                      style: const TextStyle(fontSize: 11.5, color: Color(0xFFA9B2AA))),
                                  Text(
                                    p.campaign!['title'] ?? '',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Color(0xFFF7F6F2)),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_left, color: Color(0xFFF7F6F2)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 16),
                StatsRow(stats: [
                  BigStat(value: '${p.wateringsCount}', label: ref.t('plant.wateringCount'), color: c.info, size: 32),
                  BigStat(value: '${p.reportsCount}', label: ref.t('detail.reports'), color: c.warning, size: 32),
                  BigStat(value: p.ageLabel ?? '-', label: ref.t('plant.age'), color: context.scheme.primary, text: true),
                ]),

                if ((p.description != null && p.description!.isNotEmpty) ||
                    p.type != null ||
                    p.governorate != null ||
                    p.plantingDate != null) ...[
                  const SizedBox(height: 24),
                  SectionHeader(ref.t('plant.details')),
                  if (p.type != null) InfoLine(label: ref.t('plant.type'), value: p.type!),
                  if (p.plantingDate != null)
                    InfoLine(label: ref.t('plant.plantingDate'), value: p.plantingDate!, ltr: true),
                  if (p.governorate != null)
                    InfoLine(label: ref.t('auth.governorate'), value: p.governorate!['name'] ?? ''),
                  if (p.description != null && p.description!.isNotEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(ref.t('plant.description'), style: TextStyle(fontSize: 14, color: c.textMuted)),
                          const SizedBox(height: 4),
                          Text(p.description!, style: TextStyle(fontSize: 15, height: 1.6, color: c.ink)),
                        ],
                      ),
                    ),
                ],

                const SizedBox(height: 24),
                SectionHeader(ref.t('plant.location')),
                InfoLine(
                  label: ref.t('detail.coordinates'),
                  value: '${p.latitude.toStringAsFixed(6)}, ${p.longitude.toStringAsFixed(6)}',
                  ltr: true,
                ),

                const SizedBox(height: 24),
                if (p.status == 'rejected')
                  _rejectedBanner()
                else ...[
                  ElevatedButton.icon(
                    onPressed: p.status == 'approved' ? _water : null,
                    icon: const Icon(Icons.water_drop_outlined),
                    label: Text(ref.t('plant.water')),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 56),
                      disabledBackgroundColor: c.surfaceAlt,
                      disabledForegroundColor: c.textMuted,
                    ),
                  ),
                  if (p.status != 'approved') ...[
                    const SizedBox(height: 6),
                    Text(
                      ref.t('plant.waterAfterApproval'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: c.textMuted),
                    ),
                  ],
                  const SizedBox(height: 10),
                  _reportBox(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _share(Plant p) {
    final images = p.images;
    showSharePreview(
      context,
      cardSize: PlantShareCard.size,
      buttonLabel: ref.t('share.share'),
      card: PlantShareCard(
        name: p.name,
        imageUrl: images.isNotEmpty ? images.first : p.image,
        category: p.category?['name'] as String?,
        age: p.ageLabel,
        place: p.governorate?['name'] as String?,
        plantedOn: p.plantingDate,
        // الزارع: من بيانات النبتة، وإن غابت فالمستخدم الحالي (نباتاتي).
        ownerName: (p.owner?['name'] as String?) ?? ref.read(authProvider).user?.name,
        ownerAvatarUrl: p.owner != null ? p.owner!['avatar'] as String? : ref.read(authProvider).user?.avatar,
      ),
      onShare: (ctx, key) => sharePngCard(ctx, key, fileName: 'nabtah-plant-${p.id}', text: '${p.name} — #شجرة_وأثر'),
    );
  }

  Widget _rejectedBanner() {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.dangerTint,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: c.danger),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.block_rounded, color: c.danger, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ref.t('status.rejected'),
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: c.danger)),
                const SizedBox(height: 4),
                Text(ref.t('plant.rejectedNote'), style: TextStyle(fontSize: 13, color: c.ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _reportBox() {
    final c = context.c;
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadius),
        side: BorderSide(color: c.ink, width: 1.5),
      ),
      child: InkWell(
        onTap: _showReportDialog,
        borderRadius: BorderRadius.circular(kRadius),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.flag_outlined, color: c.warning, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ref.t('plant.report'),
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: c.ink)),
                    const SizedBox(height: 2),
                    Text(ref.t('detail.reportPrompt'), style: TextStyle(fontSize: 12.5, color: c.textMuted)),
                  ],
                ),
              ),
              Icon(Icons.chevron_left, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showReportDialog() async {
    final input = await showReportDialog(context);
    if (input == null || !mounted) return;
    final sentMsg = ref.t('report.sent');
    final failedMsg = ref.t('report.failed');
    // استجابة فورية سلسة للمستخدم ثم إرسال البلاغ بالخلفية
    AppToast.success(context, sentMsg);
    () async {
      try {
        final pre = input.compressedFuture != null ? await input.compressedFuture : null;
        await _service.report(
          widget.id,
          input.reason,
          reasonNote: input.note,
          imageBytes: input.imageBytes,
          preCompressedBytes: pre,
          imageFileName: input.imageName,
        );
        if (mounted && _plant != null) {
          _load();
        }
      } catch (_) {
        if (mounted) AppToast.error(context, failedMsg);
      }
    }();
  }
}
