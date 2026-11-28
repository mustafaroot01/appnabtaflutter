import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../services/app_cache.dart';
import '../../services/campaign_service.dart';
import '../../models/campaign.dart';
import '../../l10n/translations.dart';
import '../../config/theme.dart';
import '../../widgets/ui.dart';

class CampaignsScreen extends ConsumerStatefulWidget {
  const CampaignsScreen({super.key});

  @override
  ConsumerState<CampaignsScreen> createState() => _CampaignsScreenState();
}

class _CampaignsScreenState extends ConsumerState<CampaignsScreen> {
  final CampaignService _service = CampaignService();
  List<Campaign> _campaigns = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final cached = AppCache.instance.allCampaigns;
    if (cached != null) {
      _campaigns = cached;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (_campaigns.isEmpty) setState(() => _loading = true);
    final list = await _service.all(forceRefresh: forceRefresh);
    if (mounted) setState(() { _campaigns = list; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      backgroundColor: c.pageBg,
      appBar: AppBar(),
      body: RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                ScreenTitle(ref.t('campaign.campaigns'), subtitle: ref.t('campaign.campaignsSub')),
                const SizedBox(height: 16),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_campaigns.isEmpty)
                  _empty()
                else
                  for (var i = 0; i < _campaigns.length; i++) _row(_campaigns[i], first: i == 0),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty() {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.ink, width: 2), bottom: BorderSide(color: c.border)),
      ),
      child: Column(
        children: [
          Icon(Icons.forest_outlined, size: 44, color: c.textMuted),
          const SizedBox(height: 12),
          Text(ref.t('campaign.none'), style: TextStyle(color: c.textMuted)),
        ],
      ),
    );
  }

  Widget _row(Campaign camp, {required bool first}) {
    final c = context.c;
    final ended = camp.status == 'ended';
    return Opacity(
      opacity: ended ? 0.7 : 1,
      child: InkWell(
      onTap: () => context.go('/campaigns/${camp.slug}'),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(
            top: first ? BorderSide(color: c.ink, width: 2) : BorderSide.none,
            bottom: BorderSide(color: c.border),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // الغلاف بعرض كامل وبنسبة البنر — يظهر كاملاً بدون قص
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadius),
              child: AspectRatio(
                aspectRatio: kBannerAspect,
                child: camp.cover != null
                    ? CachedNetworkImage(
                        imageUrl: camp.cover!,
                        fit: BoxFit.cover,
                        memCacheWidth: 1000,
                        placeholder: (_, _) => const HatchPlaceholder(icon: Icons.forest_outlined),
                        errorWidget: (_, _, _) => const HatchPlaceholder(icon: Icons.forest_outlined),
                      )
                    : const HatchPlaceholder(icon: Icons.forest_outlined),
              ),
            ),
            const SizedBox(height: 12),
            Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          camp.title,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.ink),
                        ),
                      ),
                      if (camp.status == 'ended')
                        OutlineTag(ref.t('campaign.ended'))
                      else if (camp.isJoined)
                        StatusChip(status: 'approved', label: ref.t('campaign.joinedBadge')),
                    ],
                  ),
                  if (camp.description != null && camp.description!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      camp.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 12.5, height: 1.5),
                    ),
                  ],
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: camp.progress / 100,
                    minHeight: 6,
                    backgroundColor: c.surfaceAlt,
                    color: ended ? c.textMuted : c.success,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        '${camp.treesCount}/${camp.goalTrees} ${ref.t('campaign.trees')}',
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                      const Spacer(),
                      Text(
                        '${camp.participantsCount} ${ref.t('campaign.participant')}',
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                      if (camp.governorateName != null) ...[
                        Text('  ·  ', style: TextStyle(fontSize: 12, color: c.textMuted)),
                        Text(camp.governorateName!, style: TextStyle(fontSize: 12, color: c.textMuted)),
                      ],
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
    ),
    );
  }
}
