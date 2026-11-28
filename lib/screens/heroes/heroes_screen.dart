import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../models/hero_entry.dart';
import '../../services/app_cache.dart';
import '../../services/leaderboard_service.dart';
import '../../services/lookup_service.dart';
import '../../widgets/shimmer.dart';

class HeroesScreen extends ConsumerStatefulWidget {
  const HeroesScreen({super.key});

  @override
  ConsumerState<HeroesScreen> createState() => _HeroesScreenState();
}

class _HeroesScreenState extends ConsumerState<HeroesScreen> {
  final LeaderboardService _service = LeaderboardService();
  final LookupService _lookup = LookupService();
  List<HeroEntry> _entries = [];
  bool _loading = true;

  // الفلاتر: الفترة (كل الأوقات / هذا الشهر) والمحافظة.
  bool _thisMonth = false;
  int? _governorateId;
  String? _governorateName;
  List<Map<String, dynamic>> _governorates = [];


  @override
  void initState() {
    super.initState();
    final cached = AppCache.instance.heroes;
    if (cached != null) {
      _entries = cached;
      _loading = false;
    } else {
      _load();
    }
    _lookup.governorates().then((g) {
      if (mounted) setState(() => _governorates = g);
    }).catchError((_) {});
  }

  Future<void> _load({bool forceRefresh = false}) async {
    // السحب للتحديث يبقي القائمة الحالية ظاهرة؛ تغيير الفلتر يعرض التحميل.
    if (!forceRefresh) setState(() => _loading = true);
    final list = await _service.heroes(
      forceRefresh: forceRefresh,
      governorateId: _governorateId,
      thisMonth: _thisMonth,
    );
    if (mounted) {
      setState(() {
        _entries = list;
        _loading = false;
      });
    }
  }

  // شاشة الأبطال بخلفية الحبر في الوضعين (كما في التصميم).
  static const _bg = inkColor;
  static const _fg = Color(0xFFF7F6F2);
  static const _muted = Color(0xFFA9B2AA);
  static const _line = Color(0xFF3A463D);
  static const _slab = Color(0xFF2A3A2E);

  Color _rankColor(int rank) => switch (rank) { 1 => accentColor, 2 => _fg, _ => secondaryColor };

  String _plain(String s) =>
      s.replaceAll(RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true), '').trim();

  @override
  Widget build(BuildContext context) {
    final heroes = _entries.where((e) => e.isHero).toList();

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: _fg,
        shape: const Border(bottom: BorderSide(color: _line)),
        leading: IconButton(
          tooltip: ref.t('common.back'),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    children: [
                      Text(
                        ref.t('heroes.title'),
                        style: TextStyle(fontFamily: displayFont, fontSize: 32, fontWeight: FontWeight.w700, height: 1.2, color: _fg),
                      ),
                      const SizedBox(height: 4),
                      Text(_plain(ref.t('heroes.tagline')), style: const TextStyle(color: Color(0xFFCFE0D3), fontSize: 14)),
                      const SizedBox(height: 18),
                      _filters(),
                      if (_loading)
                        const Padding(padding: EdgeInsets.only(top: 24), child: ShimmerList(count: 5))
                      else if (_entries.isEmpty)
                        _empty()
                      else ...[
                        if (heroes.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _podium(heroes),
                        ],
                        const SizedBox(height: 26),
                        Container(
                          padding: const EdgeInsets.only(bottom: 6),
                          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _fg, width: 2))),
                          child: Text(ref.t('heroes.ranking'),
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _muted)),
                        ),
                        ..._entries.map(_listRow),
                        const SizedBox(height: 20),
                        _scoringNote(),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _podium(List<HeroEntry> heroes) {
    HeroEntry? at(int i) => heroes.length > i ? heroes[i] : null;
    // ثلاث خانات دائماً (الثاني، الأول، الثالث) — الخانة الفارغة تظهر باهتة
    // حتى لا يبدو المكان فارغاً عند وجود بطل أو بطلين فقط.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: _podiumSlot(at(1), 2, 64)),
        const SizedBox(width: 8),
        Expanded(child: _podiumSlot(at(0), 1, 88)),
        const SizedBox(width: 8),
        Expanded(child: _podiumSlot(at(2), 3, 48)),
      ],
    );
  }

  Widget _podiumSlot(HeroEntry? e, int rank, double height) {
    final color = e == null ? _line : _rankColor(rank);
    final big = rank == 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: big ? 30 : 24,
          backgroundColor: e == null ? _slab : color,
          backgroundImage: e?.avatar != null ? CachedNetworkImageProvider(e!.avatar!) : null,
          child: e == null
              ? const Icon(Icons.person_outline, color: _muted, size: 20)
              : (e.avatar == null
                  ? Text(e.name.isNotEmpty ? e.name[0] : '؟',
                      style: TextStyle(color: inkColor, fontSize: big ? 22 : 18, fontWeight: FontWeight.w600))
                  : null),
        ),
        const SizedBox(height: 6),
        // الاسم كاملاً على سطرين كحد أقصى، بارتفاع ثابت حتى تبقى المنصّات متساوية الأساس.
        SizedBox(
          height: 40,
          child: Center(
            child: Text(
              e?.name ?? '—',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: e == null ? _muted : _fg,
                fontWeight: FontWeight.w700,
                fontSize: big ? 14 : 12.5,
                height: 1.35,
              ),
            ),
          ),
        ),
        Text(
          e == null ? ' ' : '${e.score} ${ref.t('heroes.point')}',
          style: TextStyle(color: big ? accentColor : _muted, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Container(
          height: height,
          width: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: e == null ? _slab.withValues(alpha: 0.45) : _slab,
            border: Border(top: BorderSide(color: color, width: 3)),
          ),
          child: Text(
            '$rank',
            style: TextStyle(
              fontFamily: numberFont, fontVariations: kNumberVariations,
              fontSize: big ? 40 : 30,
              fontWeight: FontWeight.w700,
              color: e == null ? _muted : color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _listRow(HeroEntry e) {
    final fg = e.isMe ? inkColor : _fg;
    final sub = e.isMe ? inkColor : _muted;
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: e.isMe ? secondaryColor : Colors.transparent,
        border: const Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '${e.rank}',
              style: TextStyle(
                fontFamily: numberFont, fontVariations: kNumberVariations,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: e.isHero && !e.isMe ? _rankColor(e.rank) : fg,
              ),
            ),
          ),
          CircleAvatar(
            radius: 18,
            backgroundColor: e.isMe ? inkColor : _slab,
            backgroundImage: e.avatar != null ? CachedNetworkImageProvider(e.avatar!) : null,
            child: e.avatar == null
                ? Text(e.name.isNotEmpty ? e.name[0] : '؟',
                    style: const TextStyle(color: _fg, fontWeight: FontWeight.w600))
                : null,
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
                        e.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, height: 1.35, color: fg),
                      ),
                    ),
                    if (e.isMe) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(color: inkColor, borderRadius: BorderRadius.circular(2)),
                        child: Text(ref.t('common.you'),
                            style: const TextStyle(color: _fg, fontSize: 11, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.eco_outlined, size: 13, color: sub),
                    const SizedBox(width: 3),
                    Text('${e.plantsCount}', style: TextStyle(fontSize: 12, color: sub)),
                    const SizedBox(width: 12),
                    Icon(Icons.water_drop_outlined, size: 13, color: sub),
                    const SizedBox(width: 3),
                    Text('${e.waterings}', style: TextStyle(fontSize: 12, color: sub)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${e.score}',
                  style: TextStyle(fontFamily: numberFont, fontVariations: kNumberVariations, fontSize: 18, fontWeight: FontWeight.w700, color: fg, height: 1.1)),
              Text(ref.t('heroes.point'), style: TextStyle(fontSize: 11, color: sub)),
            ],
          ),
        ],
      ),
    );
  }

  // ── الفلاتر: الفترة + المحافظة ─────────────────────────────────
  Widget _filters() {
    Widget seg(String label, bool selected, VoidCallback onTap) => Expanded(
          child: Semantics(
            button: true,
            selected: selected,
            child: InkWell(
              onTap: onTap,
              child: Container(
                height: 42,
                alignment: Alignment.center,
                color: selected ? _fg : Colors.transparent,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    color: selected ? inkColor : _fg,
                  ),
                ),
              ),
            ),
          ),
        );

    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: _fg),
            borderRadius: BorderRadius.circular(kRadius),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              seg(ref.t('heroes.allTime'), !_thisMonth, () {
                if (!_thisMonth) return;
                setState(() => _thisMonth = false);
                _load();
              }),
              seg(ref.t('heroes.thisMonth'), _thisMonth, () {
                if (_thisMonth) return;
                setState(() => _thisMonth = true);
                _load();
              }),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _pickGovernorate,
            borderRadius: BorderRadius.circular(kRadius),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border.all(color: _line),
                borderRadius: BorderRadius.circular(kRadius),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_city_outlined, color: _muted, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _governorateName ?? ref.t('heroes.allGovernorates'),
                      style: const TextStyle(color: _fg, fontSize: 14.5),
                    ),
                  ),
                  if (_governorateId != null)
                    InkWell(
                      onTap: () {
                        setState(() {
                          _governorateId = null;
                          _governorateName = null;
                        });
                        _load();
                      },
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(Icons.close, color: _muted, size: 18),
                      ),
                    )
                  else
                    const Icon(Icons.keyboard_arrow_down_rounded, color: _muted),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickGovernorate() async {
    if (_governorates.isEmpty) {
      try {
        _governorates = await _lookup.governorates();
      } catch (_) {
        return;
      }
    }
    if (!mounted) return;
    final picked = await showModalBottomSheet<Map<String, dynamic>?>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) {
        final c = ctx.c;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                child: Text(ref.t('auth.governorate'),
                    style: TextStyle(fontFamily: displayFont, fontSize: 22, fontWeight: FontWeight.w700, color: c.ink)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewPadding.bottom + 16),
                  children: [
                    for (final g in [
                      {'id': null, 'name': ref.t('heroes.allGovernorates')},
                      ..._governorates,
                    ])
                      InkWell(
                        onTap: () => Navigator.pop(ctx, g),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  (g['name'] ?? '').toString(),
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: c.ink,
                                    fontWeight: g['id'] == _governorateId ? FontWeight.w700 : FontWeight.w400,
                                  ),
                                ),
                              ),
                              if (g['id'] == _governorateId) Icon(Icons.check, color: ctx.scheme.primary),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      _governorateId = picked['id'] as int?;
      _governorateName = _governorateId == null ? null : picked['name']?.toString();
    });
    _load();
  }

  Widget _empty() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Column(
          children: [
            const Icon(Icons.emoji_events_outlined, size: 56, color: _muted),
            const SizedBox(height: 14),
            Text(
              (_governorateId != null || _thisMonth) ? ref.t('heroes.emptyFilter') : ref.t('heroes.empty'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted),
            ),
          ],
        ),
      );

  Widget _scoringNote() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(ref.t('heroes.howPoints'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: _fg)),
          const SizedBox(height: 10),
          _noteRow(ref.t('heroes.perPlant'), '+10', accentColor),
          const SizedBox(height: 6),
          _noteRow(ref.t('heroes.perWater'), '+2', secondaryColor),
          const SizedBox(height: 8),
          Text(ref.t('heroes.waterRule'), style: const TextStyle(fontSize: 12, color: _muted)),
        ],
      ),
    );
  }

  Widget _noteRow(String text, String value, Color color) => Row(
        children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, color: _fg))),
          Text(value,
              textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
        ],
      );
}
