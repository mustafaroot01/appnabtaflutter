import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../l10n/translations.dart';
import 'app_toast.dart';

/// خانة اختيار (بديل القائمة المنسدلة): تفتح قائمة من الأسفل مع بحث.
/// إذا كانت الخيارات فارغة عند الضغط تُعيد تحميلها عبر [onReload] بدل أن تبقى فارغة.
class SelectField extends ConsumerStatefulWidget {
  final String label;
  final IconData icon;
  final List<Map<String, dynamic>> items;
  final int? value;
  final ValueChanged<int> onChanged;
  final Future<void> Function()? onReload;

  /// عند تمريره تكون الخانة معطّلة ويظهر هذا النص (مثل "اختر المحافظة أولاً").
  final String? disabledHint;
  final bool required;

  const SelectField({
    super.key,
    required this.label,
    required this.icon,
    required this.items,
    required this.value,
    required this.onChanged,
    this.onReload,
    this.disabledHint,
    this.required = true,
  });

  @override
  ConsumerState<SelectField> createState() => _SelectFieldState();
}

class _SelectFieldState extends ConsumerState<SelectField> {
  final _fieldKey = GlobalKey<FormFieldState<int>>();
  bool _loading = false;

  @override
  void didUpdateWidget(covariant SelectField old) {
    super.didUpdateWidget(old);
    // تغيير خارجي للقيمة (مثل تصفير القضاء عند تغيير المحافظة)
    if (old.value != widget.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final s = _fieldKey.currentState;
        if (s != null && s.value != widget.value) s.didChange(widget.value);
      });
    }
  }

  String? get _selectedName {
    for (final e in widget.items) {
      if (e['id'] == widget.value) return (e['name'] ?? '').toString();
    }
    return null;
  }

  Future<void> _open(FormFieldState<int> state) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.disabledHint != null || _loading) return;

    if (widget.items.isEmpty && widget.onReload != null) {
      setState(() => _loading = true);
      try {
        await widget.onReload!();
      } catch (_) {}
      if (!mounted) return;
      setState(() => _loading = false);
    }
    if (widget.items.isEmpty) {
      AppToast.error(context, ref.t('select.loadFailed'));
      return;
    }

    final picked = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SelectSheet(
        title: widget.label,
        icon: widget.icon,
        items: widget.items,
        selected: widget.value,
      ),
    );
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (picked != null) {
      state.didChange(picked);
      widget.onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final disabled = widget.disabledHint != null;
    return FormField<int>(
      key: _fieldKey,
      initialValue: widget.value,
      validator: widget.required ? (v) => v == null ? ref.t('common.required') : null : null,
      builder: (state) {
        final name = _selectedName;
        final hasError = state.hasError;
        final lineColor = hasError ? c.danger : (disabled ? c.border : c.ink);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => _open(state),
              child: Container(
                constraints: const BoxConstraints(minHeight: 64),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: lineColor, width: 2)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 36,
                      child: Icon(widget.icon, size: 20, color: disabled ? c.border : c.textMuted),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (name != null)
                            Text(widget.label, style: TextStyle(fontSize: 12.5, color: c.textMuted)),
                          Text(
                            name ?? (disabled ? widget.disabledHint! : widget.label),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: name != null ? FontWeight.w600 : FontWeight.w400,
                              color: name != null ? c.ink : (disabled ? c.border : c.textMuted),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_loading)
                      const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    else
                      Icon(Icons.unfold_more_rounded, size: 22, color: disabled ? c.border : c.textMuted),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            ),
            if (hasError)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 36, top: 6),
                child: Text(state.errorText!, style: TextStyle(fontSize: 12.5, color: c.danger)),
              ),
          ],
        );
      },
    );
  }
}

class _SelectSheet extends ConsumerStatefulWidget {
  final String title;
  final IconData icon;
  final List<Map<String, dynamic>> items;
  final int? selected;
  const _SelectSheet({required this.title, required this.icon, required this.items, this.selected});

  @override
  ConsumerState<_SelectSheet> createState() => _SelectSheetState();
}

class _SelectSheetState extends ConsumerState<_SelectSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final mq = MediaQuery.of(context);
    final showSearch = widget.items.length > 7;
    final q = _query.trim();
    final list = q.isEmpty
        ? widget.items
        : widget.items.where((e) => (e['name'] ?? '').toString().contains(q)).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: mq.size.height * 0.75),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: c.successTint, shape: BoxShape.circle),
                    child: Icon(widget.icon, size: 20, color: c.success),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(fontFamily: displayFont, fontSize: 21, fontWeight: FontWeight.w700, color: c.ink),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: c.textMuted),
                  ),
                ],
              ),
            ),
            if (showSearch)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: ref.t('select.search'),
                    prefixIcon: Icon(Icons.search_rounded, color: c.textMuted),
                    filled: true,
                    fillColor: c.surfaceAlt,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: c.success, width: 1.5),
                    ),
                  ),
                ),
              ),
            Flexible(
              child: list.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(ref.t('select.noResults'),
                          textAlign: TextAlign.center, style: TextStyle(color: c.textMuted, fontSize: 15)),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: EdgeInsets.fromLTRB(12, 0, 12, mq.viewPadding.bottom + 16),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final item = list[i];
                        final isSelected = item['id'] == widget.selected;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Material(
                            color: isSelected ? c.successTint : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => Navigator.pop(context, item['id'] as int),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        (item['name'] ?? '').toString(),
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                          color: isSelected ? c.success : c.ink,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      isSelected ? Icons.check_circle_rounded : Icons.circle_outlined,
                                      size: 22,
                                      color: isSelected ? c.success : c.border,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
