import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/translations.dart';
import '../utils/image_compress.dart';
import '../utils/image_picker_web.dart';
import '../config/theme.dart';

/// بيانات البلاغ المُجمّعة من الحوار.
class ReportInput {
  final String reason;
  final String? note;
  final Uint8List? imageBytes;
  final Future<Uint8List>? compressedFuture;
  final String? imageName;
  const ReportInput({
    required this.reason,
    this.note,
    this.imageBytes,
    this.compressedFuture,
    this.imageName,
  });
}

const _reasons = [
  ('withered', 'report.withered', Icons.local_florist_outlined, Color(0xFF8D6E63)),
  ('dead', 'report.dead', Icons.heart_broken_outlined, Color(0xFFD32F2F)),
  ('needs_water', 'report.needsWater', Icons.water_drop_outlined, Color(0xFF1976D2)),
  ('vandalism', 'report.vandalism', Icons.dangerous_outlined, Color(0xFFF57C00)),
  ('wrong_location', 'report.wrongLocation', Icons.wrong_location_outlined, Color(0xFF7B1FA2)),
  ('other', 'report.other', Icons.more_horiz, Color(0xFF546E7A)),
];

/// يعرض حواراً احترافياً للإبلاغ ويُرجع بيانات البلاغ أو null عند الإلغاء.
Future<ReportInput?> showReportDialog(BuildContext context) {
  return showDialog<ReportInput>(
    context: context,
    builder: (_) => const _ReportDialog(),
  );
}

class _ReportDialog extends ConsumerStatefulWidget {
  const _ReportDialog();

  @override
  ConsumerState<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends ConsumerState<_ReportDialog> {
  String? _reason;
  final _noteCtrl = TextEditingController();
  Uint8List? _imageBytes;
  Future<Uint8List>? _compressedFuture;
  String? _imageName;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: context.c.surface,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // الترويسة
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: context.c.ink, width: 2)),
              ),
              child: Row(
                children: [
                  Icon(Icons.flag_outlined, color: context.c.warning, size: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(ref.t('report.title'),
                            style: TextStyle(fontFamily: displayFont, fontSize: 20, fontWeight: FontWeight.w700, color: context.c.ink)),
                        const SizedBox(height: 2),
                        Text(ref.t('report.pickReason'), style: TextStyle(fontSize: 13, color: context.c.textMuted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 2.6,
                      children: _reasons.map(_reasonCard).toList(),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _noteCtrl,
                      maxLines: 2,
                      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
                      decoration: InputDecoration(hintText: ref.t('report.notesOpt')),
                    ),
                    const SizedBox(height: 12),
                    _imageArea(),
                  ],
                ),
              ),
            ),
            // الأزرار
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        side: BorderSide(color: context.c.border),
                        foregroundColor: context.c.textMuted,
                      ),
                      child: Text(ref.t('common.cancel')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _reason == null
                          ? null
                          : () {
                              FocusManager.instance.primaryFocus?.unfocus();
                              Navigator.pop(
                                context,
                                ReportInput(
                                  reason: _reason!,
                                  note: _noteCtrl.text.isNotEmpty ? _noteCtrl.text : null,
                                  imageBytes: _imageBytes,
                                  compressedFuture: _compressedFuture,
                                  imageName: _imageName,
                                ),
                              );
                            },
                      icon: const Icon(Icons.send, size: 18),
                      label: Text(ref.t('report.submit')),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFF57C00),
                        disabledBackgroundColor: context.c.border,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reasonCard((String, String, IconData, Color) r) {
    final selected = _reason == r.$1;
    return InkWell(
      onTap: () => setState(() => _reason = r.$1),
      borderRadius: BorderRadius.circular(kRadius),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? context.c.ink : Colors.transparent,
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: selected ? context.c.ink : context.c.border, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(r.$3, size: 20, color: selected ? context.c.pageBg : r.$4),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                ref.t(r.$2),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  color: selected ? context.c.pageBg : context.c.ink,
                ),
              ),
            ),
            if (selected) Icon(Icons.check, size: 17, color: context.c.pageBg),
          ],
        ),
      ),
    );
  }

  Widget _imageArea() {
    if (_imageBytes != null) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(kRadius),
            child: Image.memory(_imageBytes!, height: 120, width: double.infinity, fit: BoxFit.cover),
          ),
          Positioned(
            top: 6, left: 6,
            child: GestureDetector(
              onTap: () => setState(() { _imageBytes = null; _imageName = null; }),
              child: const CircleAvatar(
                radius: 15,
                backgroundColor: Colors.black54,
                child: Icon(Icons.close, size: 17, color: Colors.white),
              ),
            ),
          ),
        ],
      );
    }
    return InkWell(
      onTap: () async {
        FocusManager.instance.primaryFocus?.unfocus();
        final picked = await pickImage();
        if (picked != null && mounted) {
          setState(() {
            _imageBytes = picked.bytes;
            _imageName = picked.name;
            _compressedFuture = compressImage(picked.bytes);
          });
        }
      },
      borderRadius: BorderRadius.circular(kRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: context.c.border),
          color: context.c.surfaceAlt,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_a_photo_outlined, size: 20, color: context.c.ink),
            const SizedBox(width: 8),
            Text(ref.t('report.addImageOpt'), style: TextStyle(color: context.c.textMuted, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
