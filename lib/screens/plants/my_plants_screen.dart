import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../models/plant.dart';
import '../../providers/auth_provider.dart';
import '../../services/app_cache.dart';
import '../../services/plant_service.dart';
import '../../widgets/fade_in.dart';
import '../../widgets/guest_prompt.dart';
import '../../widgets/shimmer.dart';
import '../../widgets/ui.dart';

class MyPlantsScreen extends ConsumerStatefulWidget {
  const MyPlantsScreen({super.key});

  @override
  ConsumerState<MyPlantsScreen> createState() => _MyPlantsScreenState();
}

class _MyPlantsScreenState extends ConsumerState<MyPlantsScreen> {
  final PlantService _service = PlantService();
  List<Plant> _plants = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final cache = AppCache.instance;
    if (cache.myPlants != null) {
      _plants = cache.myPlants!;
      _loading = false;
    }
    cache.addListener(_onCacheUpdated);
    if (ref.read(authProvider).isLoggedIn && cache.myPlants == null) {
      _load();
    } else if (!ref.read(authProvider).isLoggedIn) {
      _loading = false;
    }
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
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    AppCache.instance.removeListener(_onCacheUpdated);
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (!forceRefresh && _plants.isEmpty) {
      setState(() => _loading = true);
    }
    try {
      final plants = await _service.myPlants(
        perPage: 50,
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _plants = plants;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (prev, next) {
      final wasIn = prev?.isLoggedIn ?? false;
      if (wasIn != next.isLoggedIn) {
        if (next.isLoggedIn) {
          _load(forceRefresh: true);
        } else {
          setState(() {
            _plants = [];
            _loading = false;
          });
        }
      }
    });

    final c = context.c;
    final auth = ref.watch(authProvider);
    if (!auth.isLoggedIn) {
      if (auth.isLoading) {
        return Scaffold(
          backgroundColor: c.pageBg,
          appBar: AppBar(title: Text(ref.t('nav.myPlants'))),
          body: const Padding(padding: EdgeInsets.all(20), child: ShimmerList(count: 5)),
        );
      }
      return Scaffold(
        backgroundColor: c.pageBg,
        body: GuestPrompt(
          title: ref.t('nav.myPlants'),
          message: ref.t('profile.loginToManage'),
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.pageBg,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'myPlantsAddFab',
        onPressed: () => context.push('/plants/add'),
        icon: const Icon(Icons.add_rounded),
        label: Text(ref.t('home.addPlant')),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Row(
                children: [
                  Text(
                    ref.t('nav.myPlants'),
                    style: TextStyle(
                      fontFamily: displayFont,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (_plants.isNotEmpty)
                    Container(
                      constraints: const BoxConstraints(minWidth: 30),
                      height: 26,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.ink,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Text(
                        '${_plants.length}',
                        style: TextStyle(color: c.pageBg, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Padding(padding: EdgeInsets.all(20), child: ShimmerList(count: 5))
                  : _plants.isEmpty
                      ? _empty(c)
                      : RefreshIndicator(
                          onRefresh: () => _load(forceRefresh: true),
                          child: ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
                            itemCount: _plants.length,
                            itemBuilder: (_, i) => FadeSlideIn(
                              delay: i * 40,
                              child: _row(_plants[i], first: i == 0),
                            ),
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Plant p, {required bool first}) {
    final c = context.c;
    final catName = p.category?['name'] as String?;
    return InkWell(
      onTap: () => context.go('/plants/${p.id}'),
      child: Container(
        constraints: const BoxConstraints(minHeight: 78),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            top: first ? BorderSide(color: c.ink, width: 2) : BorderSide.none,
            bottom: BorderSide(color: c.border),
          ),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: p.image != null
                  ? CachedNetworkImage(
                      imageUrl: p.image!,
                      fit: BoxFit.cover,
                      width: 54,
                      height: 54,
                      memCacheWidth: 220,
                      placeholder: (_, _) => const HatchPlaceholder(width: 54, height: 54),
                      errorWidget: (_, _, _) => const HatchPlaceholder(width: 54, height: 54),
                    )
                  : const HatchPlaceholder(width: 54, height: 54),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: c.ink),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      StatusChip(status: p.status, label: p.statusLabel),
                      if (catName != null && catName.isNotEmpty) OutlineTag(catName),
                    ],
                  ),
                ],
              ),
            ),
            if (p.wateringsCount > 0) ...[
              const SizedBox(width: 8),
              Icon(Icons.water_drop, size: 14, color: c.info),
              const SizedBox(width: 2),
              Text(
                '${p.wateringsCount}',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.info),
              ),
            ],
            const SizedBox(width: 6),
            Icon(Icons.chevron_left, color: c.textMuted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _empty(AppColors c) {
    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 48),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.ink, width: 2), bottom: BorderSide(color: c.border)),
            ),
            child: Column(
              children: [
                Icon(Icons.eco_outlined, size: 44, color: c.textMuted),
                const SizedBox(height: 14),
                Text(ref.t('plant.noPlants'),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.ink)),
                const SizedBox(height: 6),
                Text(ref.t('home.startAdding'), style: TextStyle(color: c.textMuted, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
