import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../services/app_cache.dart';
import '../../services/lookup_service.dart';
import '../../services/plant_service.dart';
import '../../utils/geolocation.dart';
import '../../utils/image_compress.dart';
import '../../utils/image_picker_web.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/ui.dart';

class AddPlantScreen extends ConsumerStatefulWidget {
  final double? initialLat;
  final double? initialLng;
  final int? campaignId;
  final String? campaignTitle;
  const AddPlantScreen({
    super.key,
    this.initialLat,
    this.initialLng,
    this.campaignId,
    this.campaignTitle,
  });

  @override
  ConsumerState<AddPlantScreen> createState() => _AddPlantScreenState();
}

class _AddPlantScreenState extends ConsumerState<AddPlantScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _typeCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  final PlantService _service = PlantService();
  final LookupService _lookup = LookupService();

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _governorates = [];
  List<Map<String, dynamic>> _districts = [];
  int? _selectedCategory;
  int? _selectedGovernorate;
  int? _selectedDistrict;
  DateTime? _plantingDate;
  bool _submitting = false;
  bool _locatingGps = false;
  bool _gpsLocated = false;
  bool _manualLocationEdit = false;
  String? _error;
  Uint8List? _imageBytes;
  Future<Uint8List>? _compressedImageFuture;
  String? _imageName;

  bool get _hasLocation =>
      ((widget.initialLat != null && widget.initialLng != null) ||
          _gpsLocated) &&
      !_manualLocationEdit;

  void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  void initState() {
    super.initState();
    final cache = AppCache.instance;
    if (cache.categories != null) _categories = cache.categories!;
    if (cache.governorates != null) _governorates = cache.governorates!;

    if (widget.initialLat != null && widget.initialLng != null) {
      _latCtrl.text = widget.initialLat!.toStringAsFixed(6);
      _lngCtrl.text = widget.initialLng!.toStringAsFixed(6);
    } else {
      if (cache.lastLocation != null) {
        _latCtrl.text = cache.lastLocation!.lat.toStringAsFixed(6);
        _lngCtrl.text = cache.lastLocation!.lng.toStringAsFixed(6);
        _gpsLocated = true;
      }
      _useCurrentGps(silent: true);
    }

    _loadData();
  }

  Future<void> _loadData({bool retry = true}) async {
    try {
      final results = await Future.wait([
        _service.categories(),
        _lookup.governorates(),
      ]);
      if (mounted) {
        setState(() {
          _categories = results[0];
          _governorates = results[1];
        });
      }
    } catch (_) {
      // فشل مؤقت: نعيد المحاولة مرة بعد ثانيتين
      if (retry && mounted) {
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) await _loadData(retry: false);
      }
    }
  }

  Future<void> _loadDistricts(int govId) async {
    setState(() {
      _selectedDistrict = null;
      _districts = AppCache.instance.districtsByGov[govId] ?? [];
    });
    try {
      final d = await _lookup.districts(governorateId: govId);
      if (mounted) setState(() => _districts = d);
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _typeCtrl.dispose();
    _descCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    _unfocus();
    final picked = await pickImage();
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _unfocus());
    if (picked != null) {
      setState(() {
        _imageBytes = picked.bytes;
        _imageName = picked.name;
        _compressedImageFuture = compressImage(picked.bytes);
      });
    }
  }

  Future<void> _pickDate() async {
    _unfocus();
    final picked = await showDatePicker(
      context: context,
      initialDate: _plantingDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      locale: const Locale('ar'),
    );
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _unfocus());
    if (picked != null) setState(() => _plantingDate = picked);
  }

  Future<void> _useCurrentGps({bool silent = false}) async {
    if (!silent) _unfocus();
    if (mounted) setState(() => _locatingGps = true);
    final loc = await getCurrentLocation();
    if (!mounted) return;
    setState(() => _locatingGps = false);
    if (loc != null) {
      AppCache.instance.lastLocation = loc;
      setState(() {
        _latCtrl.text = loc.lat.toStringAsFixed(6);
        _lngCtrl.text = loc.lng.toStringAsFixed(6);
        _gpsLocated = true;
        _manualLocationEdit = false;
      });
    } else if (!silent) {
      AppToast.warning(context, ref.t('campaign.locateFailed'));
    }
  }

  Future<void> _submit() async {
    _unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategory == null) {
      setState(() => _error = ref.t('add.pickCategory'));
      return;
    }
    final lat = double.tryParse(_latCtrl.text.trim());
    final lng = double.tryParse(_lngCtrl.text.trim());
    if (lat == null || lng == null) {
      setState(() {
        _manualLocationEdit = true;
        _error = ref.t('common.required');
      });
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final preCompressed = _compressedImageFuture != null
          ? await _compressedImageFuture
          : null;
      await _service.store(
        categoryId: _selectedCategory!,
        name: _nameCtrl.text.trim(),
        latitude: lat,
        longitude: lng,
        type: _typeCtrl.text.isNotEmpty ? _typeCtrl.text.trim() : null,
        plantingDate: _plantingDate != null
            ? '${_plantingDate!.year}-${_plantingDate!.month.toString().padLeft(2, '0')}-${_plantingDate!.day.toString().padLeft(2, '0')}'
            : null,
        description: _descCtrl.text.isNotEmpty ? _descCtrl.text.trim() : null,
        governorateId: _selectedGovernorate,
        districtId: _selectedDistrict,
        campaignId: widget.campaignId,
        imageBytes: _imageBytes,
        preCompressedBytes: preCompressed,
        imageFileName: _imageName,
      );
      if (!mounted) return;
      final successMsg = ref.t('add.success');
      AppToast.success(context, successMsg);
      if (context.canPop()) context.pop();
      context.go('/my-plants');
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      String msg = ref.t('add.failed');
      if (data is Map && data['errors'] != null) {
        msg = (data['errors'] as Map)
            .values
            .expand((v) => v is List ? v : [v])
            .join('\n');
      } else if (data is Map && data['message'] != null) {
        msg = data['message'].toString();
      }
      setState(() {
        _error = msg;
        _submitting = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '${ref.t('add.failed')}: $e';
          _submitting = false;
        });
      }
    }
  }

  Color _parseColor(String? hex) {
    if (hex == null) return primaryColor;
    final h = hex.replaceAll('#', '');
    final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
    return v == null ? primaryColor : Color(v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bottomPad = MediaQuery.of(context).viewPadding.bottom;

    return Scaffold(
      backgroundColor: c.pageBg,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _unfocus,
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: _formKey,
                child: ListView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(20, 8, 20, bottomPad + 28),
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: IconButton(
                        tooltip: ref.t('common.close'),
                        onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
                        icon: Icon(Icons.close_rounded, color: c.ink),
                        style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
                      ),
                    ),
                    Text(
                      ref.t('add.title'),
                      style: TextStyle(
                        fontFamily: displayFont,
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: c.ink,
                      ),
                    ),
                    if (widget.campaignId != null && widget.campaignTitle != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: inkColor,
                          borderRadius: BorderRadius.circular(kRadius),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.groups_outlined, color: accentColor, size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${ref.t('add.withinCampaign')}: ${widget.campaignTitle}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Color(0xFFF7F6F2), fontSize: 13.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (_error != null) ...[
                      _errorBanner(),
                      const SizedBox(height: 16),
                    ],

                    // ١. المعلومات الأساسية
                    SectionHeader(ref.t('add.basicInfo')),
                    const SizedBox(height: 16),
                    _imagePicker(),
                    const SizedBox(height: 18),
                    _field(controller: _nameCtrl, label: ref.t('add.plantNameReq'), required: true),
                    const SizedBox(height: 18),
                    _dropdown<int>(
                      value: _selectedCategory,
                      label: ref.t('add.categoryReq'),
                      hint: ref.t('add.pickCategory'),
                      items: _categories
                          .map((cat) => _SheetOption(
                                cat['id'] as int,
                                (cat['name'] ?? '') as String,
                                dotColor: _parseColor(cat['color'] as String?),
                              ))
                          .toList(),
                      onChanged: (v) => setState(() => _selectedCategory = v),
                      required: true,
                      onReload: _loadData,
                    ),
                    const SizedBox(height: 18),
                    _field(controller: _typeCtrl, label: ref.t('add.typeOpt'), hint: ref.t('add.typeHint')),
                    const SizedBox(height: 22),

                    // ٢. الموقع
                    _fieldLabel(ref.t('plant.location')),
                    const SizedBox(height: 8),
                    if (_hasLocation) _locationConfirmed() else _locationManual(),
                    const SizedBox(height: 28),

                    // ٣. تفاصيل إضافية
                    SectionHeader(ref.t('add.extraDetails')),
                    const SizedBox(height: 16),
                    _dateTile(),
                    const SizedBox(height: 16),
                    _dropdown<int>(
                      value: _selectedGovernorate,
                      label: ref.t('add.govOpt'),
                      items: _governorates
                          .map((g) => _SheetOption(g['id'] as int, (g['name'] ?? '') as String))
                          .toList(),
                      onChanged: (v) {
                        setState(() => _selectedGovernorate = v);
                        if (v != null) _loadDistricts(v);
                      },
                      onReload: _loadData,
                    ),
                    if (_districts.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _dropdown<int>(
                        value: _selectedDistrict,
                        label: ref.t('add.distOpt'),
                        items: _districts
                            .map((d) => _SheetOption(d['id'] as int, (d['name'] ?? '') as String))
                            .toList(),
                        onChanged: (v) => setState(() => _selectedDistrict = v),
                      ),
                    ],
                    const SizedBox(height: 16),
                    _field(controller: _descCtrl, label: ref.t('add.descOpt'), maxLines: 3),
                    const SizedBox(height: 28),

                    // ٤. زر الإرسال
                    ElevatedButton(
                      onPressed: _submitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 56),
                        disabledBackgroundColor: accentColor.withValues(alpha: 0.6),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: inkColor),
                            )
                          : Text(ref.t('add.submit')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fieldLabel(String text) => Text(
        text,
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.c.ink),
      );

  BoxDecoration _boxDeco({bool error = false}) => BoxDecoration(
        color: context.c.surface,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: error ? context.c.danger : context.c.ink, width: 1.5),
      );

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    bool required = false,
    int maxLines = 1,
  }) {
    // التسمية فوق الحقل (مثل القوائم المنسدلة) حتى تكون كل الحقول بنفس الشكل.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          textInputAction: maxLines > 1 ? TextInputAction.newline : TextInputAction.done,
          onTapOutside: (_) => _unfocus(),
          onEditingComplete: _unfocus,
          style: TextStyle(fontSize: 17, color: context.c.ink),
          decoration: InputDecoration(hintText: hint, isDense: true),
          validator: required
              ? (v) => (v == null || v.isEmpty) ? ref.t('common.required') : null
              : null,
        ),
      ],
    );
  }

  /// قائمة اختيار: صندوق ثابت الارتفاع، والخيارات تفتح من الأسفل
  /// فلا تتأثر الصفحة بعدد العناصر.
  Widget _dropdown<T>({
    required T? value,
    required String label,
    String? hint,
    required List<_SheetOption<T>> items,
    required ValueChanged<T?> onChanged,
    bool required = false,
    Future<void> Function()? onReload,
  }) {
    _SheetOption<T>? selectedOpt;
    for (final e in items) {
      if (e.value == value) {
        selectedOpt = e;
        break;
      }
    }
    return FormField<T>(
      initialValue: value,
      validator: required ? (v) => v == null ? ref.t('common.required') : null : null,
      builder: (state) {
        final c = context.c;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _fieldLabel(label),
            const SizedBox(height: 6),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(kRadius),
                onTap: () async {
                  _unfocus();
                  // القائمة فارغة (فشل التحميل الأول): نعيد التحميل قبل الفتح
                  if (items.isEmpty) {
                    if (onReload != null) await onReload();
                    if (!mounted) return;
                    // نجح التحميل: القائمة تتحدث ويضغط المستخدم مجدداً؛ وإلا نبلّغه
                    if (_categories.isEmpty || _governorates.isEmpty) {
                      AppToast.error(context, ref.t('select.loadFailed'));
                    }
                    return;
                  }
                  final picked = await showModalBottomSheet<T>(
                    context: context,
                    useRootNavigator: true,
                    backgroundColor: Colors.transparent,
                    isScrollControlled: true,
                    builder: (_) => _PickerSheet<T>(title: label, items: items, selected: value),
                  );
                  if (!mounted) return;
                  WidgetsBinding.instance.addPostFrameCallback((_) => _unfocus());
                  if (picked != null) {
                    onChanged(picked);
                    state.didChange(picked);
                  }
                },
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: _boxDeco(error: state.hasError),
                  child: Row(
                    children: [
                      if (selectedOpt?.dotColor != null) ...[
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: selectedOpt!.dotColor, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Text(
                          selectedOpt?.label ?? hint ?? '—',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: selectedOpt != null ? FontWeight.w600 : FontWeight.w400,
                            color: selectedOpt != null ? c.ink : c.textMuted,
                          ),
                        ),
                      ),
                      Icon(Icons.keyboard_arrow_down_rounded, color: c.ink, size: 24),
                    ],
                  ),
                ),
              ),
            ),
            if (state.hasError)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 6),
                child: Text(state.errorText!, style: TextStyle(color: c.danger, fontSize: 12)),
              ),
          ],
        );
      },
    );
  }

  Widget _dateTile() {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(ref.t('add.dateOpt')),
        const SizedBox(height: 6),
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(kRadius),
            onTap: _pickDate,
            child: Container(
              height: 50,
              padding: const EdgeInsetsDirectional.only(start: 14, end: 4),
              decoration: _boxDeco(),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _plantingDate != null
                          ? '${_plantingDate!.year}/${_plantingDate!.month.toString().padLeft(2, '0')}/${_plantingDate!.day.toString().padLeft(2, '0')}'
                          : ref.t('add.today'),
                      textDirection: _plantingDate != null ? TextDirection.ltr : null,
                      textAlign: TextAlign.start,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: _plantingDate != null ? c.ink : c.textMuted,
                      ),
                    ),
                  ),
                  if (_plantingDate != null)
                    IconButton(
                      tooltip: ref.t('common.cancel'),
                      onPressed: () {
                        _unfocus();
                        setState(() => _plantingDate = null);
                      },
                      icon: Icon(Icons.close_rounded, size: 20, color: c.textMuted),
                    )
                  else
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 10),
                      child: Icon(Icons.calendar_today_outlined, size: 18, color: c.ink),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _errorBanner() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.c.dangerTint,
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: context.c.danger),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: context.c.danger, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(_error!, style: TextStyle(color: context.c.ink, fontSize: 13.5))),
          ],
        ),
      );

  void _viewImage() {
    if (_imageBytes == null) return;
    final bytes = _imageBytes!;
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        pageBuilder: (_, _, _) => Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
              Positioned(
                top: MediaQuery.of(context).padding.top + 8,
                right: 12,
                child: IconButton(
                  onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                  style: IconButton.styleFrom(backgroundColor: Colors.black45),
                ),
              ),
            ],
          ),
        ),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  Widget _imagePicker() {
    final c = context.c;
    if (_imageBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(kRadius),
        child: Stack(
          children: [
            GestureDetector(
              onTap: _viewImage,
              child: SizedBox(
                height: 200,
                width: double.infinity,
                child: Image.memory(_imageBytes!, fit: BoxFit.cover),
              ),
            ),
            PositionedDirectional(
              top: 10,
              end: 10,
              child: _squareBtn(
                Icons.close_rounded,
                ref.t('common.delete'),
                () => setState(() {
                  _imageBytes = null;
                  _imageName = null;
                  _compressedImageFuture = null;
                }),
              ),
            ),
            PositionedDirectional(
              top: 10,
              start: 10,
              child: _squareBtn(Icons.zoom_out_map_rounded, ref.t('add.addImage'), _viewImage),
            ),
            PositionedDirectional(
              bottom: 10,
              end: 10,
              child: Material(
                color: inkColor,
                borderRadius: BorderRadius.circular(kRadius),
                child: InkWell(
                  onTap: _pickImage,
                  borderRadius: BorderRadius.circular(kRadius),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.photo_camera_outlined, size: 16, color: Color(0xFFF7F6F2)),
                        const SizedBox(width: 6),
                        Text(ref.t('add.change'),
                            style: const TextStyle(color: Color(0xFFF7F6F2), fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(kRadius),
      child: InkWell(
        onTap: _pickImage,
        borderRadius: BorderRadius.circular(kRadius),
        child: Container(
          height: 120,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(kRadius),
            border: Border.all(color: c.ink, width: 1.5),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_a_photo_outlined, size: 28, color: c.ink),
              const SizedBox(height: 8),
              Text(ref.t('add.addImage'),
                  style: TextStyle(fontWeight: FontWeight.w700, color: c.ink, fontSize: 14.5)),
              Text(ref.t('add.tapToPick'), style: TextStyle(color: c.textMuted, fontSize: 12.5)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _squareBtn(IconData icon, String label, VoidCallback onTap) => Tooltip(
        message: label,
        child: Material(
          color: inkColor.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(kRadius),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(kRadius),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, size: 20, color: const Color(0xFFF7F6F2)),
            ),
          ),
        ),
      );

  Widget _locationConfirmed() {
    final c = context.c;
    return Container(
      padding: const EdgeInsetsDirectional.only(start: 14, top: 8, bottom: 8, end: 4),
      decoration: _boxDeco(),
      child: Row(
        children: [
          _locatingGps
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: c.success),
                )
              : Icon(Icons.check_circle_outline_rounded, color: c.success, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ref.t('plant.locationSet'),
                    style: TextStyle(fontWeight: FontWeight.w700, color: c.ink, fontSize: 14.5)),
                Text(
                  '${_latCtrl.text}, ${_lngCtrl.text}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: c.textMuted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: ref.t('home.locating'),
            onPressed: _locatingGps ? null : () => _useCurrentGps(),
            icon: Icon(Icons.my_location_rounded, size: 20, color: c.ink),
          ),
          IconButton(
            tooltip: ref.t('common.edit'),
            onPressed: () {
              _unfocus();
              setState(() => _manualLocationEdit = true);
            },
            icon: Icon(Icons.edit_outlined, size: 20, color: c.ink),
          ),
        ],
      ),
    );
  }

  Widget _coordField(TextEditingController ctrl, String label) => TextFormField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        textDirection: TextDirection.ltr,
        onTapOutside: (_) => _unfocus(),
        style: TextStyle(fontSize: 15, color: context.c.ink),
        decoration: InputDecoration(labelText: label),
        validator: (v) {
          if (v == null || v.isEmpty) return ref.t('common.required');
          if (double.tryParse(v) == null) return ref.t('common.invalid');
          return null;
        },
      );

  Widget _locationManual() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _locatingGps ? null : () => _useCurrentGps(),
                  icon: _locatingGps
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFF7F6F2)),
                        )
                      : const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                    _locatingGps ? ref.t('home.locating') : _plainLabel(ref.t('home.plantHereBtn')),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    _unfocus();
                    if (context.canPop()) context.pop();
                    context.go(widget.campaignId != null
                        ? '/map?campaign_id=${widget.campaignId}&campaign_title=${Uri.encodeComponent(widget.campaignTitle ?? '')}'
                        : '/map');
                  },
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  child: Text(ref.t('plant.pickFromMap'), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _coordField(_latCtrl, ref.t('add.latReq'))),
              const SizedBox(width: 12),
              Expanded(child: _coordField(_lngCtrl, ref.t('add.lngReq'))),
            ],
          ),
        ],
      );

  /// يحذف الرموز التعبيرية من النص (الهوية الجديدة بلا إيموجي).
  String _plainLabel(String s) =>
      s.replaceAll(RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true), '').trim();
}

class _SheetOption<T> {
  final T value;
  final String label;
  final Color? dotColor;
  const _SheetOption(this.value, this.label, {this.dotColor});
}

class _PickerSheet<T> extends StatelessWidget {
  final String title;
  final List<_SheetOption<T>> items;
  final T? selected;
  const _PickerSheet({
    super.key,
    required this.title,
    required this.items,
    this.selected,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.ink, width: 2)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Text(
              title.replaceAll('*', '').trim(),
              style: TextStyle(fontFamily: displayFont, fontSize: 22, fontWeight: FontWeight.w700, color: c.ink),
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.fromLTRB(20, 0, 20, bottomInset + 16),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final item = items[i];
                final isSelected = item.value == selected;
                return InkWell(
                  onTap: () => Navigator.pop(context, item.value),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    decoration: BoxDecoration(
                      border: Border(
                        top: i == 0 ? BorderSide(color: c.border) : BorderSide.none,
                        bottom: BorderSide(color: c.border),
                      ),
                    ),
                    child: Row(
                      children: [
                        if (item.dotColor != null) ...[
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(color: item.dotColor, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                              color: c.ink,
                            ),
                          ),
                        ),
                        if (isSelected) Icon(Icons.check_rounded, color: context.scheme.primary, size: 22),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
