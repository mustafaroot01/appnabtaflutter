import 'dart:ui_web' as ui_web;
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web/web.dart' as web;
import 'package:go_router/go_router.dart';
import 'dart:js_interop';
import '../../config/api.dart';
import '../../l10n/translations.dart';
import '../../config/theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/plant_service.dart';
import '../../services/lookup_service.dart';
import '../../services/campaign_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/report_dialog.dart';
import '../../widgets/image_carousel.dart';

@JS('window._pickedLat')
external double? get _jsPickedLat;

@JS('window._pickedLng')
external double? get _jsPickedLng;

@JS('window._pickMode')
external set _jsPickMode(bool v);

@JS('window._selectedPlant')
external String? get _jsSelectedPlant;

class MapScreen extends ConsumerStatefulWidget {
  final int? campaignId;
  final String? campaignTitle;
  const MapScreen({super.key, this.campaignId, this.campaignTitle});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final String _viewId = 'maplibre-map-${DateTime.now().millisecondsSinceEpoch}';
  final PlantService _plantService = PlantService();
  final LookupService _lookup = LookupService();
  final CampaignService _campaignService = CampaignService();
  bool _pickMode = false;

  // الفلترة والبحث
  final TextEditingController _searchCtrl = TextEditingController();
  int? _fCategoryId;
  int? _fGovernorateId;
  int? _fCampaignId;
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _governorates = [];
  List<dynamic> _campaigns = [];
  int _resultCount = 0;
  bool get _hasActiveFilter =>
      _searchCtrl.text.trim().isNotEmpty || _fCategoryId != null || _fGovernorateId != null || _fCampaignId != null;
  double? _pickedLat;
  double? _pickedLng;
  Timer? _pollTimer;
  Timer? _reportTimer;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    _registerView();
    _loadFilterOptions();
    _setAuthHeader();
    // استماع للنقر على نبتة بالخريطة لعرض بطاقة تفاصيلها
    _reportTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      final data = _jsSelectedPlant;
      if (data != null && !_sheetOpen) {
        _evalJS('window._selectedPlant = null;');
        try {
          _showPlantSheet(jsonDecode(data) as Map<String, dynamic>);
        } catch (_) {}
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _reportTimer?.cancel();
    super.dispose();
  }

  /// معالجة لونية تحوّل خريطة النهار إلى مظهر ليلي مع الحفاظ على كل التفاصيل.
  /// تُطبَّق على كانفس الخريطة فقط — فتبقى دبابيس النباتات بألوانها الأصلية.
  static const _darkFilter =
      'invert(1) hue-rotate(180deg) brightness(0.92) contrast(0.95) saturate(0.8)';

  bool? _lastDark;

  void _syncMapTheme() {
    final dark = context.isDark;
    if (_lastDark == dark) return;
    _lastDark = dark;
    _evalJS(
      "window._mapDark = $dark;"
      "if (window._applyMapTheme) window._applyMapTheme();",
    );
  }

  void _registerView() {
    ui_web.platformViewRegistry.registerViewFactory(_viewId, (int viewId) {
      final div = web.document.createElement('div') as web.HTMLDivElement;
      div.id = 'map-$viewId';
      div.style.width = '100%';
      div.style.height = '100%';

      Future.delayed(const Duration(milliseconds: 300), () {
        _initMap(div.id);
      });

      return div;
    });
  }

  void _initMap(String containerId) {
    final geojsonUrl = '$baseUrl/plants/map';
    final startDark = _lastDark ?? false;
    final jsCode = '''
(function() {
  window._pickedLat = null;
  window._pickedLng = null;
  window._pickMode = false;
  window._mapMarker = null;

  // دعم تشكيل النص العربي على الخريطة (بدونه تظهر الأسماء معكوسة)
  if (!window._rtlPluginSet) {
    try {
      maplibregl.setRTLTextPlugin(
        'https://unpkg.com/@mapbox/mapbox-gl-rtl-text@0.2.3/mapbox-gl-rtl-text.min.js',
        null,
        true
      );
      window._rtlPluginSet = true;
    } catch (e) {}
  }

  var map = new maplibregl.Map({
    container: '$containerId',
    style: 'https://tiles.openfreemap.org/styles/liberty',
    center: [44.3, 33.3],
    zoom: 6,
    minZoom: 5,
    maxZoom: 19,
    maxBounds: [[38.5, 28.5], [50.0, 38.0]],
    attributionControl: false
  });

  window._mapInstance = map;

  // المظهر الليلي: معالجة لونية على الكانفس فقط (الدبابيس تبقى بألوانها)
  window._mapDark = $startDark;
  window._applyMapTheme = function () {
    if (!window._mapInstance) return;
    var cv = window._mapInstance.getCanvas();
    if (!cv) return;
    cv.style.filter = window._mapDark ? '$_darkFilter' : '';
    var box = cv.parentElement;
    if (box) box.style.background = window._mapDark ? '#0A1210' : '';
  };
  map.on('load', function () { window._applyMapTheme(); });
  window._applyMapTheme();

  map.addControl(new maplibregl.NavigationControl(), 'top-left');
  map.addControl(new maplibregl.GeolocateControl({
    positionOptions: { enableHighAccuracy: true },
    trackUserLocation: true
  }), 'top-left');

  // دبّوس نبتة احترافي (قطرة + ورقة) ملوّن حسب التصنيف
  window._makePlantPin = function(color) {
    var wrap = document.createElement('div');
    wrap.style.cursor = 'pointer';
    wrap.style.width = '38px';
    wrap.style.height = '46px';
    wrap.innerHTML =
      '<svg width="38" height="46" viewBox="0 0 38 46" xmlns="http://www.w3.org/2000/svg">' +
      '<defs><filter id="sh" x="-30%" y="-20%" width="160%" height="150%">' +
      '<feDropShadow dx="0" dy="2" stdDeviation="2" flood-opacity="0.35"/></filter></defs>' +
      '<path filter="url(#sh)" d="M19 1C10.2 1 3 8.2 3 17c0 11 16 27 16 27s16-16 16-27C35 8.2 27.8 1 19 1Z" fill="' + color + '"/>' +
      '<circle cx="19" cy="17" r="11" fill="#ffffff"/>' +
      '<path d="M19 24c0-4 0-6 2-8M19 24c0-4 0-6-2-8" stroke="' + color + '" stroke-width="1.5" fill="none" stroke-linecap="round"/>' +
      '<path d="M21 13c2 0 3.4-1.4 3.4-3.4-2 0-3.4 1.4-3.4 3.4ZM17 13c-2 0-3.4-1.4-3.4-3.4 2 0 3.4 1.4 3.4 3.4Z" fill="' + color + '"/>' +
      '</svg>';
    return wrap;
  };

  window._renderPlants = function(data) {
    if (window._plantMarkers) {
      window._plantMarkers.forEach(function(m) { m.remove(); });
    }
    window._plantMarkers = [];
    window._plantCount = (data.features || []).length;
    (data.features || []).forEach(function(f) {
      var color = f.properties.color || '#2E7D32';
      var el = window._makePlantPin(color);
      el.addEventListener('click', function(ev) {
        ev.stopPropagation();
        if (window._pickMode) return;
        map.flyTo({ center: f.geometry.coordinates, zoom: Math.max(map.getZoom(), 15), speed: 1.2 });
        window._selectedPlant = JSON.stringify(f.properties);
      });
      var m = new maplibregl.Marker({ element: el, anchor: 'bottom' })
        .setLngLat(f.geometry.coordinates)
        .addTo(map);
      window._plantMarkers.push(m);
    });
  };

  window._reloadPlants = function(url) {
    fetch(url, window._authHeader ? { headers: { 'Authorization': window._authHeader, 'Accept': 'application/json' } } : undefined)
      .then(function(r) { return r.json(); })
      .then(function(data) { window._renderPlants(data); });
  };

  map.on('load', function() {
    window._reloadPlants('$geojsonUrl');
  });

  map.on('click', function(e) {
    if (!window._pickMode) return;

    window._pickedLat = e.lngLat.lat;
    window._pickedLng = e.lngLat.lng;

    if (window._mapMarker) window._mapMarker.remove();

    var el = document.createElement('div');
    el.style.width = '32px';
    el.style.height = '32px';
    el.style.borderRadius = '50% 50% 50% 0';
    el.style.background = '#2E7D32';
    el.style.border = '3px solid #fff';
    el.style.transform = 'rotate(-45deg)';
    el.style.boxShadow = '0 2px 6px rgba(0,0,0,0.3)';

    window._mapMarker = new maplibregl.Marker({ element: el })
      .setLngLat([e.lngLat.lng, e.lngLat.lat])
      .addTo(map);
  });
})();
''';
    _evalJS(jsCode);
  }

  /// يتحقق من تسجيل الدخول؛ للزائر يعرض تنبيهاً ويحوّله لصفحة الدخول.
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
    setState(() {
      _pickMode = true;
      _pickedLat = null;
      _pickedLng = null;
    });
    _jsPickMode = true;
    _evalJS("window._mapInstance.getCanvas().style.cursor = 'crosshair';");

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 300), (_) {
      final lat = _jsPickedLat;
      final lng = _jsPickedLng;
      if (lat != null && lng != null) {
        if (mounted) {
          setState(() {
            _pickedLat = lat;
            _pickedLng = lng;
          });
        }
      }
    });
  }

  void _cancelPickMode() {
    _pollTimer?.cancel();
    setState(() {
      _pickMode = false;
      _pickedLat = null;
      _pickedLng = null;
    });
    _jsPickMode = false;
    _evalJS("""
      window._mapInstance.getCanvas().style.cursor = '';
      if (window._mapMarker) { window._mapMarker.remove(); window._mapMarker = null; }
      window._pickedLat = null;
      window._pickedLng = null;
    """);
  }

  void _confirmAndNavigate() {
    _pollTimer?.cancel();
    _jsPickMode = false;
    _evalJS("window._mapInstance.getCanvas().style.cursor = '';");

    final extra = (widget.campaignId != null)
        ? '&campaign_id=${widget.campaignId}&campaign_title=${Uri.encodeComponent(widget.campaignTitle ?? '')}'
        : '';
    _cancelPickMode();
    context.push('/plants/add?lat=$_pickedLat&lng=$_pickedLng$extra');
  }

  void _evalJS(String code) {
    final script = web.document.createElement('script') as web.HTMLScriptElement;
    script.text = code;
    web.document.body!.appendChild(script);
  }

  Future<void> _openReportDialog(int plantId) async {
    final input = await showReportDialog(context);
    if (input == null || !mounted) return;
    final sentMsg = ref.t('report.sent');
    final failedMsg = ref.t('report.failed');
    AppToast.success(context, sentMsg);
    () async {
      try {
        final pre = input.compressedFuture != null ? await input.compressedFuture : null;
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

  void _showPlantSheet(Map<String, dynamic> p) {
    _sheetOpen = true;
    final color = _parseColor(p['color'] as String?);
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: context.c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius)),
      ),
      builder: (ctx) => _PlantSheet(
        data: p,
        accent: color,
        onReport: () {
          Navigator.pop(ctx);
          if (!_requireAuth('map.toReport')) return;
          _openReportDialog((p['id'] as num).toInt());
        },
      ),
    ).whenComplete(() => _sheetOpen = false);
  }

  Future<void> _setAuthHeader() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');
    if (token != null) _evalJS("window._authHeader = 'Bearer $token';");
  }

  Future<void> _loadFilterOptions() async {
    try {
      final results = await Future.wait([
        _plantService.categories(),
        _lookup.governorates(),
      ]);
      final camps = await _campaignService.active();
      if (mounted) {
        setState(() {
          _categories = results[0];
          _governorates = results[1];
          _campaigns = camps;
        });
      }
    } catch (_) {}
  }

  String _buildMapUrl() {
    final params = <String, String>{};
    final q = _searchCtrl.text.trim();
    if (q.isNotEmpty) params['q'] = q;
    if (_fCategoryId != null) params['category_id'] = '$_fCategoryId';
    if (_fGovernorateId != null) params['governorate_id'] = '$_fGovernorateId';
    if (_fCampaignId != null) params['campaign_id'] = '$_fCampaignId';
    final uri = Uri.parse('$baseUrl/plants/map').replace(queryParameters: params.isEmpty ? null : params);
    return uri.toString();
  }

  void _applyFilters() {
    final url = _buildMapUrl();
    _evalJS("window._reloadPlants('$url');");
    setState(() {});
  }

  void _clearFilters() {
    setState(() {
      _searchCtrl.clear();
      _fCategoryId = null;
      _fGovernorateId = null;
      _fCampaignId = null;
    });
    _applyFilters();
  }

  Future<int?> _openWebPicker({
    required String title,
    required int? selected,
    required List<({int id, String label})> items,
  }) {
    final searchCtrl = TextEditingController();
    return showModalBottomSheet<int?>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setPicker) {
          final q = searchCtrl.text.trim().toLowerCase();
          final filtered = q.isEmpty
              ? items
              : items.where((e) => e.label.toLowerCase().contains(q)).toList();
          return ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.72),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: context.c.border,
                      borderRadius: BorderRadius.circular(2)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
                  child: Row(
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 8),
                      Text('(${items.length})',
                          style: TextStyle(
                              fontSize: 12.5, color: context.c.textMuted)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: TextField(
                    controller: searchCtrl,
                    decoration: InputDecoration(
                      hintText: ref.t('common.search'),
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: context.c.surfaceAlt,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(kRadius),
                          borderSide: BorderSide.none),
                    ),
                    onChanged: (_) => setPicker(() {}),
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: filtered.length + 1,
                    separatorBuilder: (_, __) => Divider(
                        height: 1,
                        color: context.c.border.withValues(alpha: 0.3)),
                    itemBuilder: (_, i) {
                      if (i == 0) {
                        return ListTile(
                          title: Text(ref.t('filter.all')),
                          trailing: selected == null
                              ? Icon(Icons.check_rounded,
                                  color: context.scheme.primary)
                              : null,
                          onTap: () => Navigator.pop(ctx, -1),
                        );
                      }
                      final item = filtered[i - 1];
                      final isSel = item.id == selected;
                      return ListTile(
                        title: Text(item.label,
                            style: TextStyle(
                                fontWeight:
                                    isSel ? FontWeight.w700 : FontWeight.w400)),
                        trailing: isSel
                            ? Icon(Icons.check_rounded,
                                color: context.scheme.primary)
                            : null,
                        onTap: () => Navigator.pop(ctx, item.id),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 18, right: 18, top: 16,
            bottom: 18 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44, height: 4,
                  decoration: BoxDecoration(color: context.c.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Icon(Icons.tune, color: context.scheme.primary),
                const SizedBox(width: 8),
                Text(ref.t('filter.title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 16),
              TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: ref.t('filter.search'),
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: context.c.surfaceAlt,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(kRadius), borderSide: BorderSide.none),
                ),
                onChanged: (_) => setSheet(() {}),
              ),
              const SizedBox(height: 14),
              _webFilterTile(
                label: ref.t('filter.category'),
                valueText: _categories.where((c) => c['id'] == _fCategoryId).map((c) => c['name'] as String?).firstOrNull,
                onTap: () async {
                  final res = await _openWebPicker(
                    title: ref.t('filter.category'),
                    selected: _fCategoryId,
                    items: _categories.map((c) => (id: c['id'] as int, label: (c['name'] ?? '') as String)).toList(),
                  );
                  if (res != null) setSheet(() => _fCategoryId = res == -1 ? null : res);
                },
              ),
              const SizedBox(height: 10),
              _webFilterTile(
                label: ref.t('filter.governorate'),
                valueText: _governorates.where((g) => g['id'] == _fGovernorateId).map((g) => g['name'] as String?).firstOrNull,
                onTap: () async {
                  final res = await _openWebPicker(
                    title: ref.t('filter.governorate'),
                    selected: _fGovernorateId,
                    items: _governorates.map((g) => (id: g['id'] as int, label: (g['name'] ?? '') as String)).toList(),
                  );
                  if (res != null) setSheet(() => _fGovernorateId = res == -1 ? null : res);
                },
              ),
              const SizedBox(height: 10),
              _webFilterTile(
                label: ref.t('filter.campaign'),
                valueText: _campaigns.where((c) => c.id == _fCampaignId).map((c) => c.title as String?).firstOrNull,
                onTap: () async {
                  final res = await _openWebPicker(
                    title: ref.t('filter.campaign'),
                    selected: _fCampaignId,
                    items: _campaigns.map((c) => (id: c.id as int, label: c.title as String)).toList(),
                  );
                  if (res != null) setSheet(() => _fCampaignId = res == -1 ? null : res);
                },
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () { _clearFilters(); Navigator.pop(ctx); },
                      icon: const Icon(Icons.clear_all, size: 18),
                      label: Text(ref.t('filter.clear')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: () { _applyFilters(); Navigator.pop(ctx); },
                      icon: const Icon(Icons.check, size: 18),
                      label: Text(ref.t('filter.apply')),
                      style: FilledButton.styleFrom(backgroundColor: context.scheme.primary),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _webFilterTile({
    required String label,
    required String? valueText,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      tileColor: context.c.surfaceAlt,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
      title: Text(label, style: TextStyle(fontSize: 12, color: context.c.textMuted)),
      subtitle: Text(valueText ?? ref.t('filter.all'),
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      trailing: const Icon(Icons.keyboard_arrow_down_rounded),
    );
  }

  Color _parseColor(String? hex) {
    if (hex == null) return primaryColor;
    final h = hex.replaceAll('#', '');
    final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
    return v == null ? primaryColor : Color(v);
  }

  @override
  Widget build(BuildContext context) {
    _syncMapTheme();
    return Scaffold(
      appBar: AppBar(
        title: Text(_pickMode ? ref.t('map.pickLocation') : ref.t('nav.map')),
        actions: _pickMode
            ? [
                TextButton(
                  onPressed: _cancelPickMode,
                  child: Text(ref.t('common.cancel'), style: const TextStyle(color: Colors.red)),
                ),
              ]
            : [
                IconButton(
                  tooltip: ref.t('filter.title'),
                  onPressed: _openFilterSheet,
                  icon: Badge(
                    isLabelVisible: _hasActiveFilter,
                    child: const Icon(Icons.tune),
                  ),
                ),
              ],
      ),
      body: Stack(
        children: [
          HtmlElementView(viewType: _viewId),
          if (_pickMode && _pickedLat == null)
            Positioned(
              bottom: 24,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: context.c.surface,
                  borderRadius: BorderRadius.circular(kRadius),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 8)],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.touch_app, color: primaryColor),
                    const SizedBox(width: 12),
                    Text(ref.t('map.tapToPick')),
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
                  borderRadius: BorderRadius.circular(kRadius),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 8)],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.location_on, color: primaryColor),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_pickedLat!.toStringAsFixed(6)}, ${_pickedLng!.toStringAsFixed(6)}',
                            style: const TextStyle(fontWeight: FontWeight.w500),
                            textDirection: TextDirection.ltr,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _confirmAndNavigate,
                        icon: const Icon(Icons.check),
                        label: Text(ref.t('map.confirmAdd')),
                        style: FilledButton.styleFrom(backgroundColor: primaryColor),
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
          : FloatingActionButton.extended(
              onPressed: _enterPickMode,
              icon: const Icon(Icons.add_location_alt),
              label: Text(ref.t('home.addPlant')),
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
            ),
    );
  }
}

/// بطاقة تفاصيل النبتة الاحترافية التي تظهر عند النقر على دبّوس بالخريطة.
class _PlantSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> data;
  final Color accent;
  final VoidCallback onReport;
  const _PlantSheet({required this.data, required this.accent, required this.onReport});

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
    // تحديث تفاؤلي
    final prevLiked = _liked, prevCount = _likesCount;
    setState(() { _liked = !_liked; _likesCount += _liked ? 1 : -1; });
    try {
      final (liked, count) = await _service.toggleLike(widget.data['id'] as int);
      if (mounted) setState(() { _liked = liked; _likesCount = count; });
    } catch (_) {
      if (mounted) setState(() { _liked = prevLiked; _likesCount = prevCount; });
    } finally {
      if (mounted) setState(() => _likeBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final accent = widget.accent;
    final onReport = widget.onReport;
    final images = ((data['images'] as List?)?.map((e) => e.toString()).toList())
        ?? [if (data['image'] != null) data['image'].toString()];
    final name = (data['name'] ?? '') as String;
    final category = data['category'] as String?;
    final type = data['type'] as String?;
    final age = data['age_label'] as String?;
    final date = data['planting_date'] as String?;
    final description = data['description'] as String?;
    final owner = data['owner'] as String?;
    final ownerAvatar = data['owner_avatar'] as String?;
    final campaign = data['campaign'] as String?;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.of(context).size.height * 0.62,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // مقبض السحب
            Container(
              width: 44, height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(color: context.c.border, borderRadius: BorderRadius.circular(2)),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _cover(images, name, category),
                    const SizedBox(height: 12),
                    _likeBar(context),
                    const SizedBox(height: 12),
                    if (campaign != null && campaign.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: context.c.success.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(kRadius),
                          border: Border.all(color: context.c.success.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.forest, color: context.c.success, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('${ref.t('campaign.within')}: $campaign',
                                  style: TextStyle(color: context.c.success, fontWeight: FontWeight.w700, fontSize: 13)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (description != null && description.isNotEmpty) ...[
                      Text(description, style: TextStyle(color: context.c.textMuted, fontSize: 13.5, height: 1.55)),
                      const SizedBox(height: 16),
                    ],
                    Row(
                      children: [
                        if (age != null) _pill(context, Icons.schedule, ref.t('plant.age'), age),
                        if (type != null) _pill(context, Icons.local_florist_outlined, ref.t('plant.type'), type),
                        if (date != null) _pill(context, Icons.event_outlined, ref.t('plant.plantingDate'), date, ltr: true),
                      ],
                    ),
                    if (owner != null && owner.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _ownerCard(context, ref, owner, ownerAvatar),
                    ],
                    const SizedBox(height: 16),
                    _reportBox(context, ref),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cover(List<String> images, String name, String? category) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(kRadius),
      child: Stack(
        children: [
          ImageCarousel(
            images: images,
            height: 260,
            allowFullScreen: true,
            accent: widget.accent,
            borderRadius: BorderRadius.circular(kRadius),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.transparent, Colors.black87],
                  stops: [0, 0.45, 1],
                ),
              ),
            ),
          ),
          if (category != null)
            PositionedDirectional(
              top: 12, start: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(kRadius)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.eco, size: 14, color: widget.accent),
                    const SizedBox(width: 5),
                    Text(category, style: TextStyle(color: widget.accent, fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
          PositionedDirectional(
            bottom: 14, start: 16, end: 16,
            child: Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.bold, shadows: [Shadow(blurRadius: 8, color: Colors.black54)]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(BuildContext context, IconData icon, String label, String value, {bool ltr = false}) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: context.c.surfaceAlt,
          borderRadius: BorderRadius.circular(kRadius),
        ),
        child: Column(
          children: [
            Icon(icon, size: 19, color: widget.accent),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, maxLines: 1, textDirection: ltr ? TextDirection.ltr : null,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 10.5, color: context.c.textMuted)),
          ],
        ),
      ),
    );
  }

  Widget _ownerCard(BuildContext context, WidgetRef ref, String owner, String? avatar) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.c.surfaceAlt,
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: widget.accent.withValues(alpha: 0.15),
            backgroundImage: avatar != null ? NetworkImage(avatar) : null,
            child: avatar == null
                ? Text(owner.isNotEmpty ? owner[0] : '؟', style: TextStyle(color: widget.accent, fontWeight: FontWeight.bold))
                : null,
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ref.t('misc.addedBy'), style: TextStyle(fontSize: 11, color: context.c.textMuted)),
              const SizedBox(height: 1),
              Text(owner, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _likeBar(BuildContext context) {
    return Row(
      children: [
        // زر الإعجاب
        Material(
          color: _liked ? Colors.red.withValues(alpha: 0.1) : context.c.surfaceAlt,
          borderRadius: BorderRadius.circular(kRadius),
          child: InkWell(
            onTap: _likeBusy ? null : _toggleLike,
            borderRadius: BorderRadius.circular(kRadius),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(kRadius),
                border: Border.all(color: _liked ? Colors.red.withValues(alpha: 0.4) : context.c.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_liked ? Icons.favorite : Icons.favorite_border,
                      color: _liked ? Colors.red : context.c.textMuted, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    '$_likesCount',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: _liked ? Colors.red : context.c.textMuted,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(ref.t('like.count'),
                      style: TextStyle(fontSize: 12, color: context.c.textMuted)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _reportBox(BuildContext context, WidgetRef ref) {
    return Material(
      color: context.c.warning.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(kRadius),
      child: InkWell(
        onTap: widget.onReport,
        borderRadius: BorderRadius.circular(kRadius),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(kRadius),
            border: Border.all(color: context.c.warning.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: context.c.warning, shape: BoxShape.circle),
                child: const Icon(Icons.flag_outlined, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ref.t('plant.report'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: context.c.warning)),
                    const SizedBox(height: 2),
                    Text(ref.t('detail.reportPrompt'), style: TextStyle(fontSize: 11.5, color: context.c.warning.withValues(alpha: 0.85))),
                  ],
                ),
              ),
              Icon(Icons.chevron_left, color: context.c.warning),
            ],
          ),
        ),
      ),
    );
  }
}
