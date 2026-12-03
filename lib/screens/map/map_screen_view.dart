import 'dart:async';
import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import '../../utils/cached_tile_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../../config/api.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../providers/auth_provider.dart';
import '../../services/app_cache.dart';
import '../../services/disk_cache.dart';
import '../../services/campaign_service.dart';
import '../../services/lookup_service.dart';
import '../../services/plant_service.dart';
import '../../utils/geolocation.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/share_cards.dart';
import '../../widgets/image_carousel.dart';
import '../../widgets/report_dialog.dart';
import 'plant_groups.dart';

class MapScreen extends ConsumerStatefulWidget {
  final int? campaignId;
  final String? campaignTitle;
  const MapScreen({super.key, this.campaignId, this.campaignTitle});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final MapController _mapController = MapController();
  final Dio _dio = createDio();
  final PlantService _plantService = PlantService();
  final LookupService _lookup = LookupService();
  final CampaignService _campaignService = CampaignService();

  bool _pickMode = false;
  bool _mapReady = false;
  LatLng? _pendingCenter;
  double _pendingZoom = 15.0;

  LatLng? _myLocation;
  bool _locatingUser = false;

  final TextEditingController _searchCtrl = TextEditingController();
  int? _fCategoryId;
  int? _fGovernorateId;
  int? _fCampaignId;
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _governorates = [];
  List<dynamic> _campaigns = [];

  int get _activeFilterCount {
    int count = 0;
    if (_searchCtrl.text.trim().isNotEmpty) count++;
    if (_fCategoryId != null) count++;
    if (_fGovernorateId != null) count++;
    if (_fCampaignId != null) count++;
    return count;
  }

  bool get _hasActiveFilter => _activeFilterCount > 0;

  double? _pickedLat;
  double? _pickedLng;

  /// أثناء سحب دبوس الاختيار بالإصبع (يرتفع قليلاً حتى يُفلت).
  bool _draggingPin = false;

  /// الفرق بين نقطة الإصبع وطرف الدبوس عند بدء السحب — حتى لا "يقفز" الدبوس.
  Offset _grabDelta = Offset.zero;

  /// حركة انزلاق الدبوس عند الضغط على مكان في الخريطة.
  late final AnimationController _pinAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  LatLng? _pinFrom;
  LatLng? _pinTo;

  /// حركة الكاميرا الناعمة (زر موقعي).
  late final AnimationController _camAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  VoidCallback? _camListener;

  /// طلب الموقع الجاري (مشترك بين فتح الخريطة وزر موقعي حتى لا يتعطل الزر).
  Future<({double lat, double lng})?>? _locating;
  List<Map<String, dynamic>> _plants = [];

  /// تحديث دوري لنقاط الخريطة حتى تظهر النباتات المعتمدة حديثاً دون إعادة
  /// فتح التطبيق (الشاشة تبقى حيّة في التنقل السفلي فلا يُعاد initState).
  Timer? _refreshTimer;
  static const Duration _refreshEvery = Duration(seconds: 45);

  /// تجميع النباتات المتقاربة (ضمن 5 أمتار) — يُعاد حسابه فقط عند تغيّر القائمة.
  List<Map<String, dynamic>>? _groupedFrom;
  List<PlantGroup> _groupsCache = const [];
  List<PlantGroup> get _groups {
    if (!identical(_groupedFrom, _plants)) {
      _groupedFrom = _plants;
      _groupsCache = groupPlants(_plants);
      _displayKey = null;
    }
    return _groupsCache;
  }

  /// الدبابيس المعروضة: مجموعات الـ 5 أمتار + دمج ما يتداخل منها على الشاشة
  /// عند التكبير الحالي. يُعاد حسابها فقط عند تغيّر التكبير أو القائمة.
  double _zoom = 15;
  double? _displayKey;
  List<PlantGroup> _displayCache = const [];
  List<PlantGroup> get _displayGroups {
    final groups = _groups;
    if (!_mapReady) return groups;
    final key = (_zoom * 10).roundToDouble();
    if (_displayKey != key) {
      _displayKey = key;
      final camera = _mapController.camera;
      _displayCache = mergeOverlapping(groups, (ll) => camera.project(ll, _zoom));
    }
    return _displayCache;
  }

  /// الضغط على دبوس مجموعة: يعرض قائمة كل النباتات المجمّعة فيه مباشرة.
  void _onGroupTap(PlantGroup g) => _showGroupSheet(g);

  @override
  void initState() {
    super.initState();
    final cache = AppCache.instance;
    if (widget.campaignId != null) {
      _fCampaignId = widget.campaignId;
    } else if (cache.defaultMapPlants != null) {
      _plants = cache.defaultMapPlants!;
    }
    if (cache.categories != null) _categories = cache.categories!;
    if (cache.governorates != null) _governorates = cache.governorates!;
    if (cache.activeCampaigns != null) _campaigns = cache.activeCampaigns!;
    if (cache.lastLocation != null) {
      _myLocation = LatLng(cache.lastLocation!.lat, cache.lastLocation!.lng);
    }
    cache.addListener(_onCacheUpdated);
    WidgetsBinding.instance.addObserver(this);
    _loadFilterOptions();
    _loadPlants();
    _initUserLocation();
    // تحديث دوري خفيف لجلب النباتات المعتمدة حديثاً (يُتخطّى أثناء وضع الزراعة).
    _refreshTimer = Timer.periodic(_refreshEvery, (_) {
      if (mounted && !_pickMode) _loadPlants();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // عند العودة إلى تبويب المتصفح/التطبيق نعيد الجلب فوراً حتى تظهر
    // أي نباتات اعتُمدت في اللوحة بينما كان المستخدم بعيداً.
    if (state == AppLifecycleState.resumed && mounted && !_pickMode) {
      _loadPlants();
    }
  }

  void _onCacheUpdated() {
    if (!mounted) return;
    if (!_hasActiveFilter && AppCache.instance.defaultMapPlants != null) {
      setState(() => _plants = AppCache.instance.defaultMapPlants!);
    }
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.campaignId != oldWidget.campaignId && widget.campaignId != null) {
      setState(() => _fCampaignId = widget.campaignId);
      _loadPlants();
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    AppCache.instance.removeListener(_onCacheUpdated);
    _searchCtrl.dispose();
    _pinAnim.dispose();
    _camAnim.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _moveMap(LatLng target, double zoom) {
    if (!mounted) return;
    if (_mapReady) {
      _mapController.move(target, zoom);
    } else {
      _pendingCenter = target;
      _pendingZoom = zoom;
    }
  }

  Future<void> _initUserLocation() async {
    try {
      // آخر موقع محفوظ بالجهاز — للهاتف فقط (المتصفح لا يدعم getLastKnownPosition
      // وكان يرمي خطأ يُوقف تحديد الموقع كله على الويب).
      final perm = kIsWeb ? LocationPermission.denied : await Geolocator.checkPermission();
      if (perm == LocationPermission.whileInUse ||
          perm == LocationPermission.always) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null && mounted) {
          final pos = LatLng(last.latitude, last.longitude);
          setState(() => _myLocation = pos);
          _moveMap(pos, 14.5);
        }
      }

      final hadLocation = _myLocation != null;
      final loc = await _freshLocation();
      if (!mounted) return;
      if (loc != null && !hadLocation) _moveMap(LatLng(loc.lat, loc.lng), 15.0);
    } catch (_) {
      if (mounted) setState(() => _locatingUser = false);
    }
  }

  /// يطلب موقعاً حديثاً مرة واحدة؛ الطلبات المتزامنة تنتظر نفس النتيجة.
  Future<({double lat, double lng})?> _freshLocation() {
    final running = _locating;
    if (running != null) return running;
    if (mounted) setState(() => _locatingUser = true);
    final f = getCurrentLocation().then((loc) {
      if (mounted) {
        setState(() {
          _locatingUser = false;
          if (loc != null) _myLocation = LatLng(loc.lat, loc.lng);
        });
      }
      if (loc != null) {
        AppCache.instance.lastLocation = loc;
        DiskCache.saveLastLocation(loc);
      }
      return loc;
    }).whenComplete(() => _locating = null);
    _locating = f;
    return f;
  }

  /// انتقال ناعم للكاميرا (المركز + التكبير معاً).
  void _flyTo(LatLng target, double zoom) {
    if (!_mapReady) {
      _moveMap(target, zoom);
      return;
    }
    final cam = _mapController.camera;
    final from = cam.center, fromZoom = cam.zoom;
    if (_camListener != null) _camAnim.removeListener(_camListener!);
    _camListener = () {
      final t = Curves.easeInOutCubic.transform(_camAnim.value);
      _mapController.move(
        LatLng(
          from.latitude + (target.latitude - from.latitude) * t,
          from.longitude + (target.longitude - from.longitude) * t,
        ),
        fromZoom + (zoom - fromZoom) * t,
      );
    };
    _camAnim
      ..addListener(_camListener!)
      ..forward(from: 0);
  }

  /// تكبير مناسب لاختيار مكان الزراعة (مستوى الشارع).
  static const double _myLocationZoom = 18;

  /// زر موقعي: ينتقل فوراً لآخر موقع معروف بتكبير الشارع، ثم يصحّح الموقع
  /// عند وصول قراءة GPS حديثة. في وضع الإضافة ينقل دبوس الاختيار أيضاً.
  Future<void> _centerOnMyLocation() async {
    HapticFeedback.selectionClick();
    void go(LatLng pos) {
      _flyTo(pos, _myLocationZoom);
      if (_pickMode) _glidePinTo(pos);
    }

    final known = _myLocation;
    if (known != null) go(known);

    final loc = await _freshLocation();
    if (!mounted) return;
    if (loc == null) {
      if (known == null) AppToast.warning(context, ref.t('campaign.locateFailed'));
      return;
    }
    final fresh = LatLng(loc.lat, loc.lng);
    // نتحرك مرة ثانية فقط إن تغيّر الموقع فعلاً (أكثر من 8 أمتار) أو لم يكن معروفاً
    if (known == null || const Distance().as(LengthUnit.Meter, known, fresh) > 8) go(fresh);
  }

  Map<String, dynamic>? _buildMapQuery() {
    final params = <String, dynamic>{};
    final q = _searchCtrl.text.trim();
    if (q.isNotEmpty) params['q'] = q;
    if (_fCategoryId != null) params['category_id'] = _fCategoryId;
    if (_fGovernorateId != null) params['governorate_id'] = _fGovernorateId;
    if (_fCampaignId != null) params['campaign_id'] = _fCampaignId;
    return params.isEmpty ? null : params;
  }

  Future<void> _loadPlants() async {
    try {
      final resp = await _dio.get(
        '/plants/map',
        queryParameters: _buildMapQuery(),
      );
      final data = resp.data as Map<String, dynamic>;
      final features = (data['features'] as List?) ?? [];
      final list = features
          .map((f) => {
                ...((f['properties'] as Map<String, dynamic>?) ?? {}),
                'lat': (f['geometry']?['coordinates']?[1] as num?)
                        ?.toDouble() ??
                    0.0,
                'lng': (f['geometry']?['coordinates']?[0] as num?)
                        ?.toDouble() ??
                    0.0,
              })
          .toList();
      if (!_hasActiveFilter) {
        AppCache.instance.defaultMapPlants = list;
      }
      if (mounted) {
        setState(() => _plants = list);
      }
    } catch (_) {}
  }

  Future<void> _loadFilterOptions() async {
    try {
      final results = await Future.wait([
        _plantService.categories(),
        _lookup.governorates(),
        _campaignService.active(),
      ]);
      if (mounted) {
        setState(() {
          _categories = results[0] as List<Map<String, dynamic>>;
          _governorates = results[1] as List<Map<String, dynamic>>;
          _campaigns = results[2];
        });
      }
    } catch (_) {}
  }

  void _applyFilters() {
    setState(() {});
    _loadPlants();
  }

  void _clearFilters() {
    setState(() {
      _searchCtrl.clear();
      _fCategoryId = null;
      _fGovernorateId = null;
      _fCampaignId = null;
    });
    _loadPlants();
  }

  bool _requireAuth(String actionKey) {
    if (ref.read(authProvider).isLoggedIn) return true;
    AppToast.warning(
      context,
      '${ref.t('map.loginTo')} ${ref.t(actionKey)}',
      actionLabel: ref.t('auth.login'),
      onAction: () => context.go('/login'),
    );
    return false;
  }

  void _enterPickMode() {
    if (!_requireAuth('map.toAddPlant')) return;
    // يبدأ الدبوس من موقعي (أو منتصف الخريطة)، ثم يُسحب أو يُنقل بالضغط.
    final center = _mapReady ? _mapController.camera.center : _myLocation;
    setState(() {
      _pickMode = true;
      _draggingPin = false;
      _pickedLat = _myLocation?.latitude ?? center?.latitude;
      _pickedLng = _myLocation?.longitude ?? center?.longitude;
    });
    if (_myLocation != null) {
      final currentZoom = _mapReady ? _mapController.camera.zoom : 14.0;
      _flyTo(_myLocation!, currentZoom < 17 ? 17.5 : currentZoom);
    }
  }

  void _cancelPickMode() {
    setState(() {
      _pickMode = false;
      _pickedLat = null;
      _pickedLng = null;
    });
  }

  void _confirmAndNavigate() {
    final extra = (widget.campaignId != null)
        ? '&campaign_id=${widget.campaignId}&campaign_title=${Uri.encodeComponent(widget.campaignTitle ?? '')}'
        : '';
    _cancelPickMode();
    context.push('/plants/add?lat=$_pickedLat&lng=$_pickedLng$extra');
  }

  Color _parseColor(String? hex) {
    if (hex == null) return primaryColor;
    final h = hex.replaceAll('#', '');
    final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
    return v == null ? primaryColor : Color(v);
  }

  void _showPlantSheet(Map<String, dynamic> p) {
    final color = _parseColor(p['color'] as String?);
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: context.c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius)),
      ),
      builder: (ctx) {
        return _PlantSheet(
          data: p,
          accent: color,
          onReport: () {
            Navigator.pop(ctx);
            if (!_requireAuth('map.toReport')) return;
            _openReportDialog((p['id'] as num).toInt());
          },
        );
      },
    );
  }

  /// عدة نباتات في نفس المكان: قائمة بتفاصيلها، واختيار نبتة يفتح بطاقتها.
  void _showGroupSheet(PlantGroup group) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: context.c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius)),
      ),
      builder: (ctx) => PlantGroupSheet(
        group: group,
        colorOf: _parseColor,
        onSelect: (p) {
          Navigator.pop(ctx);
          _showPlantSheet(p);
        },
      ),
    );
  }

  Future<void> _openReportDialog(int plantId) async {
    final input = await showReportDialog(context);
    if (input == null || !mounted) return;
    final sentMsg = ref.t('report.sent');
    final failedMsg = ref.t('report.failed');
    AppToast.success(context, sentMsg);
    () async {
      try {
        final pre = input.compressedFuture != null
            ? await input.compressedFuture
            : null;
        await _plantService.report(
          plantId,
          input.reason,
          reasonNote: input.note,
          imageBytes: input.imageBytes,
          preCompressedBytes: pre,
          imageFileName: input.imageName,
        );
      } catch (_) {
        if (mounted) AppToast.error(context, failedMsg);
      }
    }();
  }

  String? _selectedCategoryName() {
    for (final c in _categories) {
      if (c['id'] == _fCategoryId) return c['name'] as String?;
    }
    return null;
  }

  Color? _selectedCategoryColor() {
    for (final c in _categories) {
      if (c['id'] == _fCategoryId) return _parseColor(c['color'] as String?);
    }
    return null;
  }

  String? _selectedGovernorateName() {
    for (final g in _governorates) {
      if (g['id'] == _fGovernorateId) return g['name'] as String?;
    }
    return null;
  }

  String? _selectedCampaignTitle() {
    for (final c in _campaigns) {
      if (c.id == _fCampaignId) return c.title as String?;
    }
    return null;
  }

  Future<void> _pickCategoryDirect() async {
    final res = await _showSearchablePicker<int>(
      title: ref.t('filter.category'),
      selected: _fCategoryId,
      options: _categories
          .map((c) => _FilterOption<int>(
                c['id'] as int,
                (c['name'] ?? '') as String,
                dotColor: _parseColor(c['color'] as String?),
              ))
          .toList(),
    );
    if (res != null && mounted) {
      setState(() => _fCategoryId = res.value);
      _loadPlants();
    }
  }

  Future<void> _pickGovernorateDirect() async {
    final res = await _showSearchablePicker<int>(
      title: ref.t('filter.governorate'),
      selected: _fGovernorateId,
      options: _governorates
          .map((g) => _FilterOption<int>(
                g['id'] as int,
                (g['name'] ?? '') as String,
                icon: Icons.location_city_rounded,
              ))
          .toList(),
    );
    if (res != null && mounted) {
      setState(() => _fGovernorateId = res.value);
      _loadPlants();
    }
  }

  Future<void> _pickCampaignDirect() async {
    final res = await _showSearchablePicker<int>(
      title: ref.t('filter.campaign'),
      selected: _fCampaignId,
      options: _campaigns
          .map((c) => _FilterOption<int>(
                c.id as int,
                c.title as String,
                icon: Icons.forest_rounded,
              ))
          .toList(),
    );
    if (res != null && mounted) {
      setState(() => _fCampaignId = res.value);
      _loadPlants();
    }
  }

  Future<_PickerResult<T>?> _showSearchablePicker<T>({
    required String title,
    required T? selected,
    required List<_FilterOption<T>> options,
  }) {
    FocusManager.instance.primaryFocus?.unfocus();
    return showModalBottomSheet<_PickerResult<T>>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius)),
      ),
      builder: (_) => _SearchablePickerSheet<T>(
        title: title,
        allLabel: ref.t('filter.all'),
        searchHint: ref.t('common.search'),
        emptyLabel: ref.t('filter.noResults'),
        selected: selected,
        options: options,
      ),
    );
  }

  void _openFilterSheet() {
    FocusManager.instance.primaryFocus?.unfocus();
    int? draftCat = _fCategoryId;
    int? draftGov = _fGovernorateId;
    int? draftCamp = _fCampaignId;

    String? findName(List<Map<String, dynamic>> list, int? id, String key) {
      for (final item in list) {
        if (item['id'] == id) return item[key] as String?;
      }
      return null;
    }

    Color? findCatColor(int? id) {
      for (final item in _categories) {
        if (item['id'] == id) return _parseColor(item['color'] as String?);
      }
      return null;
    }

    String? findCampTitle(int? id) {
      for (final c in _campaigns) {
        if (c.id == id) return c.title as String?;
      }
      return null;
    }

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final bottomInset = MediaQuery.of(ctx).viewPadding.bottom;
          final keyboardInset = MediaQuery.of(ctx).viewInsets.bottom;
          final maxH = MediaQuery.of(ctx).size.height * 0.8;

          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: Padding(
              padding: EdgeInsets.only(bottom: keyboardInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.c.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: context.scheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(kRadius),
                          ),
                          child: Icon(Icons.tune_rounded,
                              color: context.scheme.primary, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          ref.t('filter.title'),
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        const Spacer(),
                        if (_searchCtrl.text.trim().isNotEmpty ||
                            draftCat != null ||
                            draftGov != null ||
                            draftCamp != null)
                          TextButton(
                            onPressed: () {
                              setSheet(() {
                                _searchCtrl.clear();
                                draftCat = null;
                                draftGov = null;
                                draftCamp = null;
                              });
                            },
                            child: Text(ref.t('filter.clear')),
                          ),
                      ],
                    ),
                  ),
                  Divider(
                      height: 1,
                      color: context.c.border.withValues(alpha: 0.5)),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _searchCtrl,
                            onTapOutside: (_) =>
                                FocusManager.instance.primaryFocus?.unfocus(),
                            decoration: InputDecoration(
                              hintText: ref.t('filter.search'),
                              prefixIcon: const Icon(Icons.search_rounded),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.close_rounded,
                                          size: 18),
                                      onPressed: () =>
                                          setSheet(() => _searchCtrl.clear()),
                                    )
                                  : null,
                              filled: true,
                              fillColor: context.c.surfaceAlt,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(kRadius),
                                borderSide: BorderSide(color: context.c.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(kRadius),
                                borderSide: BorderSide(color: context.c.border),
                              ),
                            ),
                            onChanged: (_) => setSheet(() {}),
                          ),
                          const SizedBox(height: 14),
                          _filterSelectorTile(
                            icon: Icons.eco_rounded,
                            label: ref.t('filter.category'),
                            valueText: findName(_categories, draftCat, 'name'),
                            dotColor: findCatColor(draftCat),
                            count: _categories.length,
                            onClear: draftCat != null
                                ? () => setSheet(() => draftCat = null)
                                : null,
                            onTap: () async {
                              final res = await _showSearchablePicker<int>(
                                title: ref.t('filter.category'),
                                selected: draftCat,
                                options: _categories
                                    .map((c) => _FilterOption<int>(
                                          c['id'] as int,
                                          (c['name'] ?? '') as String,
                                          dotColor:
                                              _parseColor(c['color'] as String?),
                                        ))
                                    .toList(),
                              );
                              if (res != null) {
                                setSheet(() => draftCat = res.value);
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                          _filterSelectorTile(
                            icon: Icons.location_city_rounded,
                            label: ref.t('filter.governorate'),
                            valueText:
                                findName(_governorates, draftGov, 'name'),
                            count: _governorates.length,
                            onClear: draftGov != null
                                ? () => setSheet(() => draftGov = null)
                                : null,
                            onTap: () async {
                              final res = await _showSearchablePicker<int>(
                                title: ref.t('filter.governorate'),
                                selected: draftGov,
                                options: _governorates
                                    .map((g) => _FilterOption<int>(
                                          g['id'] as int,
                                          (g['name'] ?? '') as String,
                                          icon: Icons.location_city_rounded,
                                        ))
                                    .toList(),
                              );
                              if (res != null) {
                                setSheet(() => draftGov = res.value);
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                          _filterSelectorTile(
                            icon: Icons.forest_rounded,
                            label: ref.t('filter.campaign'),
                            valueText: findCampTitle(draftCamp),
                            count: _campaigns.length,
                            onClear: draftCamp != null
                                ? () => setSheet(() => draftCamp = null)
                                : null,
                            onTap: () async {
                              final res = await _showSearchablePicker<int>(
                                title: ref.t('filter.campaign'),
                                selected: draftCamp,
                                options: _campaigns
                                    .map((c) => _FilterOption<int>(
                                          c.id as int,
                                          c.title as String,
                                          icon: Icons.forest_rounded,
                                        ))
                                    .toList(),
                              );
                              if (res != null) {
                                setSheet(() => draftCamp = res.value);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        EdgeInsets.fromLTRB(18, 12, 18, bottomInset + 14),
                    decoration: BoxDecoration(
                      color: context.c.surface,
                      border: Border(
                        top: BorderSide(
                            color: context.c.border.withValues(alpha: 0.5)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _clearFilters();
                            },
                            child: Text(ref.t('filter.clear')),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: () {
                              FocusManager.instance.primaryFocus?.unfocus();
                              _fCategoryId = draftCat;
                              _fGovernorateId = draftGov;
                              _fCampaignId = draftCamp;
                              Navigator.pop(ctx);
                              _applyFilters();
                            },
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: Text(ref.t('filter.apply')),
                            style: FilledButton.styleFrom(
                                backgroundColor: context.scheme.primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _filterSelectorTile({
    required IconData icon,
    required String label,
    required String? valueText,
    required int count,
    required VoidCallback onTap,
    VoidCallback? onClear,
    Color? dotColor,
  }) {
    final hasValue = valueText != null && valueText.isNotEmpty;
    return Material(
      color: hasValue
          ? context.scheme.primary.withValues(alpha: 0.07)
          : context.c.surfaceAlt,
      borderRadius: BorderRadius.circular(kRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(kRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(kRadius),
            border: Border.all(
              color: hasValue
                  ? context.scheme.primary.withValues(alpha: 0.45)
                  : context.c.border,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (dotColor ??
                          (hasValue
                              ? context.scheme.primary
                              : context.c.textMuted))
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(kRadius),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: dotColor ??
                      (hasValue
                          ? context.scheme.primary
                          : context.c.textMuted),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.c.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (count > 0) ...[
                          const SizedBox(width: 6),
                          Text(
                            '($count)',
                            style: TextStyle(
                                fontSize: 11, color: context.c.textMuted),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasValue ? valueText : ref.t('filter.all'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: hasValue ? FontWeight.w800 : FontWeight.w600,
                        color: hasValue
                            ? context.scheme.onSurface
                            : context.c.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (onClear != null)
                IconButton(
                  onPressed: onClear,
                  icon: Icon(Icons.close_rounded,
                      size: 18, color: context.c.textMuted),
                  visualDensity: VisualDensity.compact,
                )
              else
                Icon(Icons.keyboard_arrow_down_rounded,
                    color: context.c.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickFilterBar() {
    final catName = _selectedCategoryName();
    final catColor = _selectedCategoryColor();
    final govName = _selectedGovernorateName();
    final campTitle = _selectedCampaignTitle();

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          _floatingChip(
            icon: Icons.tune_rounded,
            label: _activeFilterCount > 0
                ? '${ref.t('filter.title')} ($_activeFilterCount)'
                : ref.t('filter.title'),
            selected: _hasActiveFilter,
            onTap: _openFilterSheet,
          ),
          if (_campaigns.isNotEmpty) ...[
            const SizedBox(width: 8),
            _floatingChip(
              icon: Icons.forest_rounded,
              label: campTitle ?? ref.t('filter.campaign'),
              selected: campTitle != null,
              hasArrow: true,
              onTap: _pickCampaignDirect,
            ),
          ],
          if (_categories.isNotEmpty) ...[
            const SizedBox(width: 8),
            _floatingChip(
              icon: catColor == null ? Icons.eco_rounded : null,
              dotColor: catColor,
              label: catName ?? ref.t('filter.category'),
              selected: catName != null,
              tint: catColor,
              hasArrow: true,
              onTap: _pickCategoryDirect,
            ),
          ],
          if (_governorates.isNotEmpty) ...[
            const SizedBox(width: 8),
            _floatingChip(
              icon: Icons.location_city_rounded,
              label: govName ?? ref.t('filter.governorate'),
              selected: govName != null,
              hasArrow: true,
              onTap: _pickGovernorateDirect,
            ),
          ],
          if (_hasActiveFilter) ...[
            const SizedBox(width: 8),
            _floatingChip(
              icon: Icons.close_rounded,
              label: ref.t('filter.clear'),
              selected: false,
              tint: context.c.danger,
              onTap: _clearFilters,
            ),
          ],
        ],
      ),
    );
  }

  Widget _floatingChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
    Color? dotColor,
    Color? tint,
    bool hasArrow = false,
  }) {
    // رقاقات الخريطة: المحدد بلون الحبر، وغير المحدد بسطح فاتح وحدّ حبري.
    final ink = context.c.ink;
    final onInk = context.c.pageBg;
    return Material(
      color: selected ? ink : context.c.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 190, minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: ink, width: selected ? 1.5 : 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: selected ? onInk : (tint ?? ink)),
                const SizedBox(width: 5),
              ] else if (dotColor != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: selected ? onInk : Colors.transparent),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? onInk : (tint ?? ink),
                  ),
                ),
              ),
              if (hasArrow) ...[
                const SizedBox(width: 3),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: selected ? onInk : context.c.textMuted,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── دبوس الاختيار ──────────────────────────────────────────────
  // أبعاد العلامة (_PickMarker): عرض 56، ومركز النقطة على بُعد 76 من أعلاها.
  static const double _pinW = 56;
  static const double _pinTipY = 76;

  Offset _toScreen(LatLng p) {
    final pt = _mapController.camera.latLngToScreenPoint(p);
    return Offset(pt.x, pt.y);
  }

  LatLng _toLatLng(Offset o) => _mapController.camera.pointToLatLng(math.Point(o.dx, o.dy));

  void _setPin(LatLng p) {
    _pickedLat = p.latitude;
    _pickedLng = p.longitude;
  }

  /// نقل الدبوس إلى مكان الضغط بانزلاق ناعم (بدل القفز).
  void _glidePinTo(LatLng target) {
    if (_pickedLat == null || _pickedLng == null) {
      setState(() => _setPin(target));
      return;
    }
    _pinFrom = LatLng(_pickedLat!, _pickedLng!);
    _pinTo = target;
    _pinAnim
      ..removeListener(_onPinAnim)
      ..addListener(_onPinAnim)
      ..forward(from: 0);
    HapticFeedback.selectionClick();
  }

  void _onPinAnim() {
    final from = _pinFrom, to = _pinTo;
    if (from == null || to == null) return;
    final t = Curves.easeOutCubic.transform(_pinAnim.value);
    setState(() => _setPin(LatLng(
          from.latitude + (to.latitude - from.latitude) * t,
          from.longitude + (to.longitude - from.longitude) * t,
        )));
  }

  Widget _buildDraggablePin() {
    final tip = _toScreen(LatLng(_pickedLat!, _pickedLng!));
    return Positioned(
      left: tip.dx - _pinW / 2,
      top: tip.dy - _pinTipY,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) {
          _pinAnim.stop();
          // نحفظ بُعد الإصبع عن الطرف حتى يتحرك الدبوس مع الإصبع بالضبط.
          _grabDelta = d.localPosition - const Offset(_pinW / 2, _pinTipY);
          setState(() => _draggingPin = true);
          HapticFeedback.lightImpact();
        },
        onPanUpdate: (d) {
          // موضع الإصبع داخل منطقة الخريطة (تحت شريط العنوان).
          final mapBox = _mapAreaKey.currentContext?.findRenderObject() as RenderBox?;
          if (mapBox == null) return;
          final local = mapBox.globalToLocal(d.globalPosition) - _grabDelta;
          setState(() => _setPin(_toLatLng(local)));
        },
        onPanEnd: (_) {
          setState(() => _draggingPin = false);
          HapticFeedback.selectionClick();
        },
        child: SizedBox(
          width: _pinW,
          height: 82,
          child: _PickMarker(lifted: _draggingPin),
        ),
      ),
    );
  }

  final GlobalKey _mapAreaKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_pickMode ? ref.t('map.pickLocation') : ref.t('nav.map')),
        actions: _pickMode
            ? [
                TextButton(
                  onPressed: _cancelPickMode,
                  child: Text(ref.t('common.cancel'),
                      style: TextStyle(color: context.c.danger)),
                ),
              ]
            : [
                if (_plants.isNotEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: context.c.ink,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Text(
                          '${_plants.length}',
                          style: TextStyle(
                            color: context.c.pageBg,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
      ),
      body: Stack(
        key: _mapAreaKey,
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              // نبدأ من آخر موقع معروف (محفوظ على الجهاز)، وإلا من العراق كله
              initialCenter: _myLocation ??
                  (AppCache.instance.lastLocation != null
                      ? LatLng(AppCache.instance.lastLocation!.lat, AppCache.instance.lastLocation!.lng)
                      : const LatLng(33.3, 44.3)),
              initialZoom: (_myLocation != null || AppCache.instance.lastLocation != null) ? 15.0 : 6.0,
              minZoom: 5,
              maxZoom: 19,
              onMapReady: () {
                _mapReady = true;
                _zoom = _mapController.camera.zoom;
                _displayKey = null;
                if (_pendingCenter != null) {
                  _mapController.move(_pendingCenter!, _pendingZoom);
                  _pendingCenter = null;
                }
                // إعادة الرسم حتى تُحسب الدبابيس المدموجة بعد جاهزية الخريطة
                if (mounted) setState(() {});
              },
              // وضع اختيار الموقع: الضغط على مكان ينقل الدبوس إليه بانزلاق ناعم.
              onTap: _pickMode ? (_, latLng) => _glidePinTo(latLng) : null,
              // الدبوس طبقة فوق الخريطة: نعيد رسمه عند تحريك الخريطة حتى يبقى على موقعه.
              onPositionChanged: (camera, _) {
                final zoomChanged = (camera.zoom - _zoom).abs() > 0.05;
                if (zoomChanged) _zoom = camera.zoom;
                if (_pickMode || zoomChanged) setState(() {});
              },
            ),
            children: [
              TileLayer(
                // على الجوال: CachedTileProvider يجرّب عدة خوادم مجانية بالترتيب
                // (HOT ← OSM ألمانيا ← OSM الرئيسي) مع حفظ المربعات على الجهاز،
                // فلا تتوقف الخريطة إذا تعطّل خادم. القيم أدناه للويب فقط.
                // مهم: openstreetmap.fr يرفض UA الافتراضي "flutter_map" لذا نرسل اسم التطبيق.
                urlTemplate: 'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
                subdomains: const ['a', 'b', 'c'],
                fallbackUrl: 'https://tile.openstreetmap.de/{z}/{x}/{y}.png',
                tileProvider: kIsWeb
                    ? null
                    : CachedTileProvider(
                        headers: {'User-Agent': 'ShajraWaAthar/1.0 (com.shajraawather.app)'},
                      ),
                // نحمّل مربعات إضافية حول الشاشة حتى يكون التحريك سلساً
                panBuffer: 1,
                keepBuffer: 4,
                maxNativeZoom: 19,
              ),
              MarkerLayer(
                markers: [
                  if (_myLocation != null)
                    Marker(
                      point: _myLocation!,
                      width: 28,
                      height: 28,
                      child: IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E88E5)
                                .withValues(alpha: 0.22),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E88E5),
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: Colors.white, width: 2.5),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.25),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ..._displayGroups.map((g) {
                    if (g.isSingle) {
                      final p = g.first;
                      return Marker(
                        point: g.center,
                        width: 44,
                        height: 44,
                        child: RepaintBoundary(
                          child: GestureDetector(
                            onTap: () => _showPlantSheet(p),
                            child: _PlantPin(color: _parseColor(p['color'] as String?)),
                          ),
                        ),
                      );
                    }
                    // عدة نباتات متقاربة: دبوس واحد فقط مع عددها
                    final colors = g.plants.map((p) => _parseColor(p['color'] as String?)).toSet();
                    final pinColor = colors.length == 1 ? colors.first : primaryColor;
                    return Marker(
                      point: g.center,
                      width: 52,
                      height: 52,
                      child: RepaintBoundary(
                        child: GestureDetector(
                          onTap: () => _onGroupTap(g),
                          child: PlantGroupPin(color: pinColor, count: g.plants.length),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ],
          ),
          // دبوس الاختيار: يُسحب بالإصبع بسلاسة، وطرفه السفلي (النقطة) هو الموقع.
          if (_pickMode && _mapReady && _pickedLat != null && _pickedLng != null)
            _buildDraggablePin(),
          if (!_pickMode)
            Positioned(
              top: 10,
              left: 0,
              right: 0,
              child: _quickFilterBar(),
            ),
          if (!_pickMode)
            PositionedDirectional(
              bottom: 84,
              end: 16,
              child: FloatingActionButton.small(
                heroTag: 'locateMeBtn',
                onPressed: _centerOnMyLocation,
                tooltip: ref.t('home.locating'),
                backgroundColor: context.c.surface,
                foregroundColor: context.c.ink,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadius),
                  side: BorderSide(color: context.c.ink, width: 1.5),
                ),
                child: _locatingUser
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location_rounded, size: 20),
              ),
            ),
          if (_pickMode && _pickedLat == null)
            Positioned(
              bottom: 24,
              left: 16,
              right: 16,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: context.c.surface,
                  borderRadius: BorderRadius.circular(kRadius),
                  border: Border.all(color: context.c.ink, width: 1.5),
                ),
                child: Row(
                  children: [
                    Icon(Icons.pan_tool_outlined, color: context.c.ink),
                    const SizedBox(width: 12),
                    Expanded(child: Text(ref.t('map.tapToPick'))),
                  ],
                ),
              ),
            ),
          if (_pickMode && _pickedLat != null)
            Positioned(
              bottom: 24,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.c.surface,
                  border: Border(top: BorderSide(color: context.c.ink, width: 2)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ref.t('map.tapToPick'),
                      style: TextStyle(fontSize: 13, color: context.c.textMuted),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.location_on, color: accentColor),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_pickedLat!.toStringAsFixed(6)}, ${_pickedLng!.toStringAsFixed(6)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                            textDirection: TextDirection.ltr,
                          ),
                        ),
                        IconButton(
                          onPressed: _centerOnMyLocation,
                          icon: Icon(Icons.my_location_rounded,
                              size: 20, color: context.c.ink),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _confirmAndNavigate,
                        icon: const Icon(Icons.check),
                        label: Text(ref.t('map.confirmAdd')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: _pickMode
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FloatingActionButton.extended(
                heroTag: 'addPlantMapFab',
                onPressed: _enterPickMode,
                icon: const Icon(Icons.add_rounded),
                label: Text(ref.t('home.addPlant')),
              ),
            ),
    );
  }
}

/// دبوس النبتة: دائرة بلون التصنيف مع حلقة فاتحة وحدّ حبري رفيع،
/// وأيقونة ورقة صغيرة. مركز الدائرة هو موقع النبتة بالضبط.
class _PlantPin extends StatelessWidget {
  final Color color;
  const _PlantPin({required this.color});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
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
    );
  }
}

/// علامة الموقع المختار عند إضافة نبتة: لافتة شمسية بإطار حبري،
/// وساق تنتهي بنقطة على الموقع بالضبط (نفس أسلوب التصميم).
class _PickMarker extends StatelessWidget {
  /// أثناء سحب الخريطة ترتفع اللافتة قليلاً وتطول الساق (إحساس بالحمل)،
  /// وعند التوقف تنزل بسلاسة إلى مكانها.
  final bool lifted;
  const _PickMarker({this.lifted = false});

  @override
  Widget build(BuildContext context) {
    const dur = Duration(milliseconds: 160);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: dur,
          curve: Curves.easeOut,
          height: lifted ? 0 : 10,
        ),
        Container(
          width: 44,
          height: 40,
          decoration: BoxDecoration(
            color: accentColor,
            borderRadius: BorderRadius.circular(kRadius),
            border: Border.all(color: inkColor, width: 2),
          ),
          child: const Icon(Icons.eco_outlined, color: inkColor, size: 22),
        ),
        AnimatedContainer(
          duration: dur,
          curve: Curves.easeOut,
          width: 2,
          height: lifted ? 30 : 20,
          color: inkColor,
        ),
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: inkColor,
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFF7F6F2), width: 2),
          ),
        ),
      ],
    );
  }
}

class _PlantSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> data;
  final Color accent;
  final VoidCallback onReport;

  /// null = لا يظهر زر الحظر (نبتتي أو نبتة للإدارة).
  const _PlantSheet({
    required this.data,
    required this.accent,
    required this.onReport,
  });

  @override
  ConsumerState<_PlantSheet> createState() => _PlantSheetState();
}

class _PlantSheetState extends ConsumerState<_PlantSheet> {
  final PlantService _service = PlantService();
  late bool _liked;
  late int _likesCount;
  bool _likeBusy = false;

  @override
  void initState() {
    super.initState();
    _liked = (widget.data['is_liked'] ?? false) as bool;
    _likesCount = (widget.data['likes_count'] ?? 0) as int;
  }

  Future<void> _toggleLike() async {
    if (!ref.read(authProvider).isLoggedIn) {
      AppToast.warning(
        context,
        ref.t('like.loginToLike'),
        actionLabel: ref.t('auth.login'),
        onAction: () => context.go('/login'),
      );
      return;
    }
    setState(() => _likeBusy = true);
    final prevLiked = _liked, prevCount = _likesCount;
    setState(() {
      _liked = !_liked;
      _likesCount += _liked ? 1 : -1;
    });
    try {
      final (liked, count) =
          await _service.toggleLike(widget.data['id'] as int);
      // نحدّث بيانات النبتة نفسها في قائمة الخريطة، حتى تبقى الحالة صحيحة
      // عند إغلاق اللوحة وفتحها من جديد.
      widget.data['is_liked'] = liked;
      widget.data['likes_count'] = count;
      if (mounted) {
        setState(() {
          _liked = liked;
          _likesCount = count;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _liked = prevLiked;
          _likesCount = prevCount;
        });
        AppToast.error(context, ref.t('campaign.opFailed'));
      }
    } finally {
      if (mounted) setState(() => _likeBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final data = widget.data;
    final images =
        ((data['images'] as List?)?.map((e) => e.toString()).toList()) ??
            [if (data['image'] != null) data['image'].toString()];
    final name = (data['name'] ?? '') as String;
    final category = data['category'] as String?;
    final type = data['type'] as String?;
    final age = data['age_label'] as String?;
    final date = data['planting_date'] as String?;
    final description = data['description'] as String?;
    final owner = data['owner'] as String?;
    final ownerAvatar = data['owner_avatar'] as String?;
    final campaign = data['campaign'] as String?;
    final maxH = MediaQuery.of(context).size.height * 0.6;

    final facts = <(String, String, bool)>[
      if (age != null) (ref.t('plant.age'), age, false),
      if (type != null) (ref.t('plant.type'), type, false),
      if (date != null) (ref.t('plant.plantingDate'), date, true),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 520, maxHeight: maxH),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(context).viewPadding.bottom + 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 84,
                  height: 84,
                  child: ImageCarousel(
                    images: images,
                    height: 84,
                    allowFullScreen: true,
                    accent: widget.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (category != null)
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(color: widget.accent, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12.5, color: c.textMuted)),
                            ),
                          ],
                        ),
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.35, color: c.ink),
                      ),
                      if (owner != null && owner.isNotEmpty)
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 9,
                              backgroundColor: c.surfaceAlt,
                              backgroundImage: ownerAvatar != null ? CachedNetworkImageProvider(ownerAvatar) : null,
                              child: ownerAvatar == null
                                  ? Text(owner[0], style: TextStyle(fontSize: 9, color: c.ink))
                                  : null,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${ref.t('misc.addedBy')} $owner',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: c.textMuted),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),

            if (campaign != null && campaign.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.groups_outlined, size: 16, color: c.ink),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('${ref.t('campaign.within')}: $campaign',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.ink)),
                  ),
                ],
              ),
            ],

            if (facts.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.border), bottom: BorderSide(color: c.border)),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < facts.length; i++) ...[
                        if (i > 0) VerticalDivider(width: 1, color: c.border),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 10, top: 8, bottom: 8, end: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(facts[i].$1, style: TextStyle(fontSize: 11.5, color: c.textMuted)),
                                Text(
                                  facts[i].$2,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: facts[i].$3 ? TextDirection.ltr : null,
                                  textAlign: TextAlign.start,
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.ink),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],

            if (description != null && description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textMuted, fontSize: 13.5, height: 1.6),
              ),
            ],

            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _likeButton(context)),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => showSharePreview(
                    context,
                    cardSize: PlantShareCard.size,
                    buttonLabel: ref.t('share.share'),
                    card: PlantShareCard(
                      name: name,
                      imageUrl: images.isNotEmpty ? images.first : null,
                      category: category,
                      age: age,
                      plantedOn: date,
                      ownerName: owner,
                      ownerAvatarUrl: ownerAvatar,
                    ),
                    onShare: (ctx, key) => sharePngCard(
                      ctx,
                      key,
                      fileName: 'nabtah-plant-${data['id']}',
                      text: '$name — #شجرة_وأثر',
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: EdgeInsets.zero,
                  ),
                  child: Tooltip(
                    message: ref.t('share.plant'),
                    child: const Icon(Icons.ios_share_rounded, size: 20),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.onReport,
                    icon: const Icon(Icons.flag_outlined, size: 18),
                    label: Text(ref.t('plant.reportShort'), maxLines: 1, overflow: TextOverflow.ellipsis),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// زر الإعجاب: بعد الإعجاب يصبح أصفر (لون الفعل) مع قلب ممتلئ،
  /// وقبله إطار حبري. لا يتعطّل أثناء الإرسال (نتجاهل الضغط المكرر فقط).
  Widget _likeButton(BuildContext context) {
    final c = context.c;
    final label = '${ref.t('like.count')} · $_likesCount';
    return Semantics(
      button: true,
      toggled: _liked,
      child: Material(
        color: _liked ? accentColor : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadius),
          side: BorderSide(color: _liked ? accentColor : c.ink, width: 1.5),
        ),
        child: InkWell(
          onTap: () {
            if (!_likeBusy) _toggleLike();
          },
          borderRadius: BorderRadius.circular(kRadius),
          child: SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                  child: Icon(
                    _liked ? Icons.favorite : Icons.favorite_border,
                    key: ValueKey(_liked),
                    size: 20,
                    color: _liked ? inkColor : c.ink,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _liked ? inkColor : c.ink,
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


class _FilterOption<T> {
  final T value;
  final String label;
  final Color? dotColor;
  final IconData? icon;
  const _FilterOption(this.value, this.label, {this.dotColor, this.icon});
}

class _PickerResult<T> {
  final T? value;
  const _PickerResult(this.value);
}

class _SearchablePickerSheet<T> extends StatefulWidget {
  final String title;
  final String allLabel;
  final String searchHint;
  final String emptyLabel;
  final T? selected;
  final List<_FilterOption<T>> options;

  const _SearchablePickerSheet({
    required this.title,
    required this.allLabel,
    required this.searchHint,
    required this.emptyLabel,
    required this.selected,
    required this.options,
  });

  @override
  State<_SearchablePickerSheet<T>> createState() =>
      _SearchablePickerSheetState<T>();
}

class _SearchablePickerSheetState<T> extends State<_SearchablePickerSheet<T>> {
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _ctrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.options
        : widget.options
            .where((o) => o.label.toLowerCase().contains(q))
            .toList();
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;
    final maxH = MediaQuery.of(context).size.height * 0.78;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.c.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
              child: Row(
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: context.scheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(kRadius),
                    ),
                    child: Text(
                      '${widget.options.length}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: context.scheme.primary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              child: TextField(
                controller: _ctrl,
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _ctrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() => _ctrl.clear()),
                        )
                      : null,
                  filled: true,
                  fillColor: context.c.surfaceAlt,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(kRadius),
                    borderSide: BorderSide(color: context.c.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(kRadius),
                    borderSide: BorderSide(color: context.c.border),
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Divider(
                height: 1, color: context.c.border.withValues(alpha: 0.5)),
            Flexible(
              child: filtered.isEmpty && q.isNotEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(28),
                      child: Text(
                        widget.emptyLabel,
                        style: TextStyle(color: context.c.textMuted),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.only(bottom: bottomInset + 14),
                      itemCount: filtered.length + 1,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        indent: 18,
                        endIndent: 18,
                        color: context.c.border.withValues(alpha: 0.3),
                      ),
                      itemBuilder: (_, i) {
                        if (i == 0) {
                          final isAll = widget.selected == null;
                          return ListTile(
                            leading: Icon(
                              Icons.select_all_rounded,
                              size: 20,
                              color: isAll
                                  ? context.scheme.primary
                                  : context.c.textMuted,
                            ),
                            title: Text(
                              widget.allLabel,
                              style: TextStyle(
                                fontWeight:
                                    isAll ? FontWeight.w800 : FontWeight.w500,
                                color: isAll
                                    ? context.scheme.primary
                                    : context.scheme.onSurface,
                              ),
                            ),
                            trailing: isAll
                                ? Icon(Icons.check_circle_rounded,
                                    color: context.scheme.primary, size: 20)
                                : null,
                            onTap: () => Navigator.pop(
                                context, _PickerResult<T>(null)),
                          );
                        }
                        final item = filtered[i - 1];
                        final isSel = item.value == widget.selected;
                        return ListTile(
                          leading: item.dotColor != null
                              ? Container(
                                  width: 12,
                                  height: 12,
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 4),
                                  decoration: BoxDecoration(
                                    color: item.dotColor,
                                    shape: BoxShape.circle,
                                  ),
                                )
                              : item.icon != null
                                  ? Icon(
                                      item.icon,
                                      size: 20,
                                      color: isSel
                                          ? context.scheme.primary
                                          : context.c.textMuted,
                                    )
                                  : null,
                          title: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight:
                                  isSel ? FontWeight.w800 : FontWeight.w500,
                              color: isSel
                                  ? context.scheme.primary
                                  : context.scheme.onSurface,
                            ),
                          ),
                          trailing: isSel
                              ? Icon(Icons.check_circle_rounded,
                                  color: context.scheme.primary, size: 20)
                              : null,
                          onTap: () => Navigator.pop(
                              context, _PickerResult<T>(item.value)),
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
