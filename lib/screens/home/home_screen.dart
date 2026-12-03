import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../models/campaign.dart';
import '../../models/hero_entry.dart';
import '../../models/plant.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';
import '../../providers/locale_provider.dart';
import '../../services/app_cache.dart';
import '../../services/app_config_service.dart';
import '../../services/banner_service.dart';
import '../../services/campaign_service.dart';
import '../../services/leaderboard_service.dart';
import '../../services/plant_service.dart';
import '../../services/reminder_service.dart';
import '../../utils/geolocation.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/fade_in.dart';
import '../../widgets/image_carousel.dart';
import '../../widgets/ui.dart';
import '../../widgets/shimmer.dart';
import '../blog/blog_screen.dart' show formatPostDate;

/// الرئيسية — بالترتيب:
/// الترحيب ← ازرع هنا ← أثرك (نباتاتي/نقاطي/ترتيبي) ← تحتاج سقي اليوم
/// ← الحملة الحالية ← البنرات ← من المدونة ← آخر نباتاتي.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final PlantService _plantService = PlantService();
  final BannerService _bannerService = BannerService();
  final CampaignService _campaignService = CampaignService();
  final LeaderboardService _leaderboard = LeaderboardService();
  List<Plant> _plants = [];
  List<String> _banners = [];
  List<Campaign> _campaigns = [];
  HeroEntry? _standing;
  Post? _latestPost;
  bool _loading = true;

  /// وصلت الحملات من الخادم (أو كانت محفوظة) — قبلها نعرض هيكلاً مؤقتاً مكانها.
  bool _campaignsLoaded = false;
  bool _locating = false;
  final Set<int> _watering = {};

  @override
  void initState() {
    super.initState();
    final cache = AppCache.instance;
    if (ref.read(authProvider).isLoggedIn && cache.myPlants != null) {
      _plants = cache.myPlants!;
      _loading = false;
    }
    _banners = cache.banners ?? [];
    _campaigns = cache.activeCampaigns ?? [];
    _standing = cache.myStanding;
    _latestPost = AppConfigService.instance.cachedPosts?.firstOrNull;
    _campaignsLoaded = _campaigns.isNotEmpty;
    cache.addListener(_onCacheUpdated);
    // البيانات المحفوظة تظهر فوراً، ثم نحدّثها من الخادم مرة عند كل فتح للتطبيق
    _loadAll(forceRefresh: true);
  }

  void _onCacheUpdated() {
    if (!mounted) return;
    final cached = AppCache.instance.myPlants;
    if (cached != null) {
      setState(() {
        _plants = cached;
        _loading = false;
      });
    } else if (!ref.read(authProvider).isLoggedIn) {
      setState(() {
        _plants = [];
        _standing = null;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    AppCache.instance.removeListener(_onCacheUpdated);
    super.dispose();
  }

  /// كل بيانات الرئيسية بالتوازي (كل جزء يظهر حال وصوله).
  Future<void> _loadAll({bool forceRefresh = false}) async {
    await Future.wait([
      _load(forceRefresh: forceRefresh),
      _loadBanners(forceRefresh: forceRefresh),
      _loadCampaigns(forceRefresh: forceRefresh),
      _loadStanding(forceRefresh: forceRefresh),
      _loadPost(),
    ]);
  }

  Future<void> _load({bool forceRefresh = false}) async {
    try {
      final plants = ref.read(authProvider).isLoggedIn
          ? await _plantService.myPlants(perPage: 50, forceRefresh: forceRefresh)
          : <Plant>[];
      if (mounted) {
        setState(() {
          _plants = plants;
          _loading = false;
        });
      }
      // تذكير السقي: يُعاد جدولته حسب آخر سقية لكل نبتة
      await ReminderService.instance.reschedule(plants);
      if (plants.any((p) => p.status == 'approved' && p.wateringKnown)) {
        await ReminderService.instance.askOnce();
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadBanners({bool forceRefresh = false}) async {
    final banners = await _bannerService.active(forceRefresh: forceRefresh);
    if (mounted) setState(() => _banners = banners);
  }

  Future<void> _loadCampaigns({bool forceRefresh = false}) async {
    final list = await _campaignService.active(forceRefresh: forceRefresh);
    if (mounted) {
      setState(() {
        _campaigns = list;
        _campaignsLoaded = true;
      });
    }
  }

  Future<void> _loadStanding({bool forceRefresh = false}) async {
    if (!ref.read(authProvider).isLoggedIn) return;
    final me = await _leaderboard.myStanding(forceRefresh: forceRefresh);
    if (mounted) setState(() => _standing = me);
  }

  Future<void> _loadPost() async {
    try {
      final r = await AppConfigService.instance.posts();
      if (mounted) setState(() => _latestPost = r.posts.firstOrNull);
    } catch (_) {}
  }

  /// الحملة المعروضة: أول حملة نشطة منضمّ إليها، وإلا أول حملة نشطة.
  Campaign? get _featuredCampaign {
    final active = _campaigns.where((c) => !c.isEnded).toList();
    if (active.isEmpty) return null;
    return active.firstWhere((c) => c.isJoined, orElse: () => active.first);
  }

  List<Plant> get _needWater => _plants.where((p) => p.canWaterNow).toList();

  Future<void> _plantHere({Campaign? campaign}) async {
    if (!ref.read(authProvider).isLoggedIn) {
      AppToast.warning(
        context,
        ref.t('home.loginToAdd'),
        actionLabel: ref.t('auth.login'),
        onAction: () => context.go('/login'),
      );
      return;
    }
    setState(() => _locating = true);
    final loc = await getCurrentLocation();
    if (!mounted) return;
    setState(() => _locating = false);

    if (loc != null) {
      AppCache.instance.lastLocation = loc;
      final qs = campaign == null
          ? ''
          : '&campaign_id=${campaign.id}&campaign_title=${Uri.encodeQueryComponent(campaign.title)}';
      context.push('/plants/add?lat=${loc.lat}&lng=${loc.lng}$qs');
    } else {
      AppToast.warning(
        context,
        ref.t('home.locateFailed'),
        actionLabel: ref.t('nav.map'),
        onAction: () => context.go('/map'),
      );
    }
  }

  /// سقي مباشر من الرئيسية.
  Future<void> _water(Plant p) async {
    if (_watering.contains(p.id)) return;
    HapticFeedback.lightImpact();
    setState(() => _watering.add(p.id));
    try {
      await _plantService.water(p.id);
      if (!mounted) return;
      AppToast.success(context, ref.t('plant.watered'));
      await Future.wait([_load(forceRefresh: true), _loadStanding(forceRefresh: true)]);
    } on DioException catch (e) {
      if (!mounted) return;
      final msg = (e.response?.data is Map ? e.response?.data['message'] : null) as String?;
      AppToast.error(context, msg ?? ref.t('plant.water'));
      _load(forceRefresh: true);
    } catch (_) {
      if (mounted) AppToast.error(context, ref.t('plant.water'));
    } finally {
      if (mounted) setState(() => _watering.remove(p.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (prev, next) {
      if ((prev?.isLoggedIn ?? false) != next.isLoggedIn) {
        // الحملات (حالة "منضم") تخص المستخدم — نعيد جلبها
        if (!next.isLoggedIn) setState(() => _standing = null);
        _load(forceRefresh: next.isLoggedIn);
        _loadCampaigns(forceRefresh: true);
        if (next.isLoggedIn) _loadStanding(forceRefresh: true);
      }
    });
    final user = ref.watch(authProvider).user;
    final loggedIn = user != null;
    final campaign = _featuredCampaign;

    final sections = <Widget>[
      _topBar(user),
      const SizedBox(height: 20),
      _heroCard(loggedIn),
      // يظهر فقط عند وجود نبتة تحتاج سقي الآن — بعد سقيها كلها يختفي القسم
      if (loggedIn && !_loading && _needWater.isNotEmpty) ...[
        const SizedBox(height: 26),
        _waterToday(),
      ],
      const SizedBox(height: 26),
      SectionHeader(ref.t('home.quickActions')),
      const SizedBox(height: 10),
      _quickActionsGrid(),
      if (campaign == null && !_campaignsLoaded) ...[
        const SizedBox(height: 26),
        // هيكل مؤقت بمكان الحملة حتى لا "تقفز" الصفحة عند وصولها
        const ShimmerBox(height: 300, radius: kRadius),
      ],
      if (campaign != null) ...[
        const SizedBox(height: 26),
        _section(ref.t('home.currentCampaign'), ref.t('home.allCampaigns'), () => context.go('/campaigns')),
        const SizedBox(height: 12),
        _campaignCompact(campaign),
      ],
      if (_banners.isNotEmpty) ...[
        const SizedBox(height: 26),
        // الارتفاع يتبع العرض بنسبة البنر (1500×515) حتى لا تُقص أطراف الصورة
        LayoutBuilder(
          builder: (_, box) => ImageCarousel(
            images: _banners,
            height: box.maxWidth / kBannerAspect,
            autoPlay: true,
            borderRadius: BorderRadius.circular(kRadius),
          ),
        ),
      ],
      if (_latestPost != null) ...[
        const SizedBox(height: 26),
        _section(ref.t('home.fromBlog'), ref.t('home.viewAll'), () => context.go('/blog')),
        const SizedBox(height: 12),
        _blogTeaser(_latestPost!),
      ],
      if (loggedIn) ...[
        const SizedBox(height: 26),
        _section(ref.t('home.lastPlants'), _plants.isNotEmpty ? ref.t('home.viewAll') : null, () => context.go('/my-plants')),
        const SizedBox(height: 12),
        _recentPlants(),
      ],
    ];

    return Scaffold(
      backgroundColor: context.c.pageBg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _loadAll(forceRefresh: true),
          child: Center(
            child: ConstrainedBox(
              // الآيباد: عمود أعرض قليلاً (الهاتف يبقى كما هو)
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width >= 900 ? 760 : 600),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                children: sections,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// رأس قسم موحّد: عنوان + رابط "عرض الكل" اختياري.
  Widget _section(String title, String? action, VoidCallback onAction) {
    return SectionHeader(
      title,
      action: action == null
          ? null
          : InkWell(
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                child: Text(
                  action,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.scheme.primary),
                ),
              ),
            ),
    );
  }

  Widget _topBar(User? user) {
    final c = context.c;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user != null
                    ? '${ref.t('home.helloUser')}، ${user.name}'
                    : ref.t('app.name'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                ref.t('home.greenTagline'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textMuted, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (user == null)
          FilledButton(
            onPressed: () => context.go('/login'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            child: Text(ref.t('home.enter')),
          )
        else
          Semantics(
            button: true,
            label: ref.t('nav.profile'),
            child: InkWell(
              onTap: () => context.go('/profile'),
              customBorder: const CircleBorder(),
              child: Container(
                width: 46,
                height: 46,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: c.ink, width: 1.5),
                ),
                child: CircleAvatar(
                  backgroundColor: c.surfaceAlt,
                  backgroundImage: user.avatar != null
                      ? CachedNetworkImageProvider(user.avatar!)
                      : null,
                  child: user.avatar == null
                      ? Text(
                          user.name.isNotEmpty ? user.name[0] : '؟',
                          style: TextStyle(
                            fontFamily: displayFont,
                            color: c.ink,
                            fontSize: 18,
                          ),
                        )
                      : null,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// يحذف الرموز التعبيرية من نهاية النص (الهوية الجديدة بلا إيموجي).
  String _stripEmoji(String s) =>
      s.replaceAll(RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true), '').trim();

  /// البطاقة الرئيسية: "ازرع هنا" (أخضر) + شريط أرقامك (أخضر أغمق) في بطاقة واحدة.
  Widget _heroCard(bool loggedIn) {
    const light = Color(0xFFF7F6F2);
    const muted = Color(0xFFBFD6C5);
    final s = _standing;
    final mine = _plants.where((p) => p.status != 'rejected').length;

    Widget stat(String value, String label, Color color) => Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: numberFont,
                  fontVariations: kNumberVariations,
                  fontSize: 28,
                  height: 1.15,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: muted)),
            ],
          ),
        );

    Widget divider() => Container(width: 1, height: 34, color: light.withValues(alpha: 0.14));

    return Material(
      color: primaryColor,
      borderRadius: BorderRadius.circular(kRadius),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ازرع هنا — الإجراء الرئيسي
          InkWell(
            onTap: _locating ? null : _plantHere,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 14, 18),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(color: secondaryColor, shape: BoxShape.circle),
                    child: _locating
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: deepGreen),
                          )
                        : const Icon(Icons.location_on_outlined, color: deepGreen, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _locating ? ref.t('home.locating') : _stripEmoji(ref.t('home.plantHereBtn')),
                          style: const TextStyle(fontFamily: displayFont, color: light, fontSize: 20, fontWeight: FontWeight.w700, height: 1.3),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _locating ? ref.t('home.enableLocation') : ref.t('home.locateSub'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  if (!_locating) const Icon(Icons.chevron_left_rounded, color: light, size: 28),
                ],
              ),
            ),
          ),
          // أرقامك — شريط أغمق، والضغط يفتح طريقة حساب النقاط
          if (loggedIn)
            Material(
              color: deepGreen,
              child: InkWell(
                onTap: _showPointsBreakdown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                  child: Row(
                    children: [
                      stat(_loading ? '—' : '$mine', ref.t('home.myPlantsStat'), secondaryColor),
                      divider(),
                      stat(s == null ? '0' : '${s.score}', ref.t('home.points'), light),
                      divider(),
                      stat(s == null ? '—' : '#${s.rank}', ref.t('home.rank'), accentColor),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// الحملة الحالية: الغلاف عريضاً بالأعلى، ثم العنوان والتقدّم والزر.
  Widget _campaignCompact(Campaign cp) {
    final c = context.c;
    final progress = (cp.progress.clamp(0, 100)) / 100.0;
    final green = context.isDark ? secondaryColor : primaryColor;
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadius),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/campaigns/${cp.slug}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // الغلاف — بعرض البطاقة وبنسبة البنر نفسها (1500×515) حتى يظهر كاملاً
            AspectRatio(
              aspectRatio: kBannerAspect,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _thumb(cp.cover, icon: Icons.park_outlined),
                  // تدرّج خفيف أسفل الصورة حتى تبقى الشارات واضحة فوق أي غلاف
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0x59000000)],
                        stops: [0.55, 1],
                      ),
                    ),
                  ),
                  if (cp.isJoined)
                    PositionedDirectional(
                      top: 10,
                      start: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: secondaryColor, borderRadius: BorderRadius.circular(2)),
                        child: Text(
                          ref.t('campaign.joinedBadge'),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: deepGreen),
                        ),
                      ),
                    ),
                  if (cp.governorateName != null)
                    PositionedDirectional(
                      bottom: 10,
                      start: 12,
                      child: Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFFF7F6F2)),
                          const SizedBox(width: 3),
                          Text(
                            cp.governorateName!,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFF7F6F2)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    cp.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.4, color: c.ink),
                  ),
                  const SizedBox(height: 10),
                  if (cp.goalTrees > 0) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 5,
                        backgroundColor: c.surfaceAlt,
                        valueColor: AlwaysStoppedAnimation(green),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Text(
                        cp.goalTrees > 0 ? '${cp.treesCount}/${cp.goalTrees}' : '${cp.treesCount}',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontFamily: numberFont,
                          fontVariations: kNumberVariations,
                          fontSize: 16,
                          color: green,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${ref.t('campaign.treesPlanted')} · ${cp.participantsCount} ${ref.t('campaign.participant')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: c.textMuted),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 36,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            if (cp.isJoined) {
                              _plantHere(campaign: cp);
                            } else {
                              context.go('/campaigns/${cp.slug}');
                            }
                          },
                          icon: Icon(cp.isJoined ? Icons.add_location_alt_outlined : Icons.group_add_outlined, size: 17),
                          label: Text(ref.t(cp.isJoined ? 'home.plantInCampaign' : 'home.joinCampaign')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// تفصيل النقاط: كيف حُسب المجموع.
  void _showPointsBreakdown() {
    final s = _standing;
    final c = context.c;
    final approved = s?.plantsCount ?? _plants.where((p) => p.status == 'approved').length;
    final waterings = s?.waterings ?? 0;
    final pending = _plants.where((p) => p.status == 'pending').length;

    Widget row(String label, String calc, String value, {bool total = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: total ? 16 : 15, fontWeight: total ? FontWeight.w700 : FontWeight.w500, color: c.ink),
                ),
              ),
              Text(calc, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 13, color: c.textMuted)),
              const SizedBox(width: 12),
              SizedBox(
                width: 56,
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontFamily: numberFont,
                    fontVariations: kNumberVariations,
                    fontSize: total ? 24 : 19,
                    color: total ? context.scheme.primary : c.ink,
                  ),
                ),
              ),
            ],
          ),
        );

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(ref.t('home.pointsTitle'),
                  style: TextStyle(fontFamily: displayFont, fontSize: 22, fontWeight: FontWeight.w700, color: c.ink)),
              const SizedBox(height: 4),
              Text(ref.t('home.pointsSub'), style: TextStyle(fontSize: 13.5, height: 1.6, color: c.textMuted)),
              const SizedBox(height: 10),
              Container(height: 2, color: c.ink),
              row(ref.t('home.approvedPlants'), '$approved × 10', '${approved * 10}'),
              Divider(height: 1, color: c.border),
              row(ref.t('home.wateringsOnPlants'), '$waterings × 2', '${waterings * 2}'),
              Container(height: 2, color: c.ink),
              row(ref.t('home.totalPoints'), '', '${s?.score ?? approved * 10 + waterings * 2}', total: true),
              if (pending > 0) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: c.warningTint, borderRadius: BorderRadius.circular(kRadius)),
                  child: Text(
                    '$pending ${ref.t('home.pendingNote')}',
                    style: TextStyle(fontSize: 13, height: 1.6, color: context.isDark ? c.ink : const Color(0xFF5C3B06)),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    context.go('/heroes');
                  },
                  icon: const Icon(Icons.emoji_events_outlined),
                  label: Text(ref.t('heroes.title')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// النباتات الجاهزة للسقي: بطاقات أفقية مع زر سقي مباشر.
  Widget _waterToday() {
    final c = context.c;
    final list = _needWater;
    final water = context.isDark ? const Color(0xFF7DB8E8) : const Color(0xFF1F5F8B);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          ref.t('home.waterToday'),
          action: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(color: water, borderRadius: BorderRadius.circular(10)),
            child: Text(
              '${list.length}',
              style: const TextStyle(
                fontFamily: numberFont,
                fontVariations: kNumberVariations,
                fontSize: 13,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 196,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final p = list[i];
              final busy = _watering.contains(p.id);
              return SizedBox(
                width: 148,
                child: Material(
                  color: c.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(kRadius),
                    side: BorderSide(color: c.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => context.go('/plants/${p.id}'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(height: 92, child: _thumb(p.image)),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                          child: Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: c.ink),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            (p.category?['name'] as String?) ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: c.textMuted),
                          ),
                        ),
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                          child: SizedBox(
                            height: 36,
                            child: FilledButton.icon(
                              onPressed: busy ? null : () => _water(p),
                              style: FilledButton.styleFrom(
                                backgroundColor: water,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.zero,
                                textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                              ),
                              icon: busy
                                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.water_drop_outlined, size: 17),
                              label: Text(ref.t('home.waterNow')),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// الإجراءات السريعة (التصميم السابق): الخريطة، نباتاتي، الحملات، أبطال التشجير.
  Widget _quickActionsGrid() {
    final items = [
      (Icons.map_outlined, ref.t('nav.map'), ref.t('home.mapSub'), () => context.go('/map')),
      (Icons.eco_outlined, ref.t('nav.myPlants'), ref.t('home.myPlantsSub'), () => context.go('/my-plants')),
      (Icons.groups_outlined, ref.t('campaign.campaigns'), ref.t('campaign.campaignsSub'), () => context.go('/campaigns')),
      (Icons.emoji_events_outlined, ref.t('heroes.title'), ref.t('heroes.subtitle'), () => context.go('/heroes')),
    ];

    // ارتفاع ثابت للمربعات (كانت تطول جداً على الآيباد)، و4 بصف واحد على الشاشات العريضة
    return LayoutBuilder(
      builder: (_, box) => GridView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: box.maxWidth >= 700 ? 4 : 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: 104,
        ),
        children: [
          for (final item in items)
            _actionTile(icon: item.$1, title: item.$2, subtitle: item.$3, onTap: item.$4),
        ],
      ),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final c = context.c;
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadius),
        side: BorderSide(color: c.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(kRadius),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: c.ink, size: 22),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: c.ink),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// آخر منشور في المدونة — صف مدمج.
  Widget _blogTeaser(Post p) {
    final c = context.c;
    final lang = ref.watch(localeProvider);
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadius),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/blog/${p.id}', extra: p),
        child: Row(
          children: [
            SizedBox(width: 104, height: 88, child: _thumb(p.image, icon: Icons.article_outlined)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatPostDate(p.publishedAt, lang),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.textMuted),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      p.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.45, color: c.ink),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: Icon(Icons.chevron_left, color: c.textMuted, size: 20),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumb(String? url, {IconData icon = Icons.eco_outlined}) {
    if (url == null || url.isEmpty) return HatchPlaceholder(icon: icon);
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      memCacheWidth: 400,
      placeholder: (_, _) => HatchPlaceholder(icon: icon),
      errorWidget: (_, _, _) => HatchPlaceholder(icon: icon),
    );
  }

  /// آخر نباتاتي: صف أفقي بالصور مع الحالة.
  Widget _recentPlants() {
    final c = context.c;
    if (_loading) {
      return const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: ShimmerList(count: 2));
    }
    if (_plants.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 28),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
        child: Column(
          children: [
            Icon(Icons.local_florist_outlined, size: 36, color: c.textMuted),
            const SizedBox(height: 10),
            Text(ref.t('home.noPlants'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: c.ink)),
            const SizedBox(height: 4),
            Text(ref.t('home.startAdding'), style: TextStyle(color: c.textMuted, fontSize: 13)),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () => context.push('/plants/add'),
              icon: const Icon(Icons.add_rounded),
              label: Text(ref.t('home.addPlantShort')),
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
          ],
        ),
      );
    }

    final list = _plants.take(8).toList();
    return SizedBox(
      height: 178,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final p = list[i];
          return FadeSlideIn(
            delay: (i * 40).clamp(0, 200),
            offsetY: 0,
            child: SizedBox(
              width: 132,
              child: InkWell(
                onTap: () => context.go('/plants/${p.id}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(kRadius),
                      child: SizedBox(
                        width: 132,
                        height: 112,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _thumb(p.image),
                            PositionedDirectional(
                              top: 6,
                              start: 6,
                              child: StatusChip(status: p.status, label: p.statusLabel),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: c.ink),
                    ),
                    Text(
                      (p.category?['name'] as String?) ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
