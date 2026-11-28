import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth_provider.dart';
import '../../services/campaign_service.dart';
import '../../models/campaign.dart';
import '../../l10n/translations.dart';
import '../../config/theme.dart';
import '../../utils/geolocation.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/ui.dart';
import '../../widgets/share_cards.dart';
import 'package:cached_network_image/cached_network_image.dart';

class CampaignDetailScreen extends ConsumerStatefulWidget {
  final String slug;
  const CampaignDetailScreen({super.key, required this.slug});

  @override
  ConsumerState<CampaignDetailScreen> createState() => _CampaignDetailScreenState();
}

class _CampaignDetailScreenState extends ConsumerState<CampaignDetailScreen> {
  final CampaignService _service = CampaignService();
  Campaign? _campaign;
  List<CampaignParticipant> _participants = [];
  int _participantsTotal = 0;
  bool _loading = true;
  bool _busy = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await _service.show(widget.slug);
    if (c != null) {
      // معاينة فقط (أحدث 8) — القائمة الكاملة تُحمَّل صفحةً بصفحة عند "عرض الكل"
      final (parts, total, _) = await _service.participants(c.id, perPage: 10);
      if (mounted) setState(() { _campaign = c; _participants = parts; _participantsTotal = total; _loading = false; });
    } else if (mounted) {
      setState(() => _loading = false);
    }
  }

  bool _requireAuth() {
    if (ref.read(authProvider).isLoggedIn) return true;
    AppToast.warning(
      context,
      ref.t('campaign.loginToJoin'),
      actionLabel: ref.t('auth.login'),
      onAction: () => context.go('/login'),
    );
    return false;
  }

  // يأخذ موقع GPS تلقائياً ثم ينتقل لإكمال بيانات النبتة ضمن الحملة — بدون خريطة
  Future<void> _plantHere() async {
    if (!_requireAuth() || _campaign == null) return;
    // الانضمام التلقائي إن لم يكن المستخدم منضماً بعد
    if (!_campaign!.isJoined) {
      setState(() => _busy = true);
      try {
        await _service.join(_campaign!.id);
        await _load();
      } catch (_) {
        if (mounted) {
          setState(() => _busy = false);
          AppToast.error(context, ref.t('campaign.joinFailed'));
        }
        return;
      }
      if (!mounted) return;
      setState(() => _busy = false);
    }
    setState(() => _locating = true);
    final loc = await getCurrentLocation();
    if (!mounted) return;
    setState(() => _locating = false);
    final c = _campaign!;
    final campaignQs = 'campaign_id=${c.id}&campaign_title=${Uri.encodeComponent(c.title)}';
    if (loc != null) {
      context.push('/plants/add?lat=${loc.lat}&lng=${loc.lng}&$campaignQs');
    } else {
      // تعذّر تحديد الموقع تلقائياً — ننتقل للإضافة ضمن الحملة ويحدد الموقع يدوياً
      AppToast.warning(context, ref.t('campaign.locateFailed'));
      context.push('/plants/add?$campaignQs');
    }
  }

  Future<void> _toggleJoin() async {
    if (!_requireAuth() || _campaign == null) return;
    setState(() => _busy = true);
    try {
      if (_campaign!.isJoined) {
        await _service.leave(_campaign!.id);
      } else {
        await _service.join(_campaign!.id);
      }
      await _load();
    } catch (_) {
      if (mounted) {
        AppToast.error(context, ref.t('campaign.opFailed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_campaign == null) {
      return Scaffold(appBar: AppBar(), body: Center(child: Text(ref.t('campaign.notFound'))));
    }
    final c = _campaign!;
    final ink = context.c.ink;

    return Scaffold(
      backgroundColor: context.c.pageBg,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                backgroundColor: context.c.pageBg,
                foregroundColor: ink,
                shape: Border(bottom: BorderSide(color: context.c.border)),
                actions: [
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: IconButton(
                      tooltip: ref.t('share.campaign'),
                      style: IconButton.styleFrom(
                        backgroundColor: context.c.surface,
                        foregroundColor: ink,
                        shape: const CircleBorder(),
                      ),
                      icon: const Icon(Icons.ios_share_rounded, size: 20),
                      onPressed: () => _shareCampaign(c),
                    ),
                  ),
                ],
                leading: Padding(
                  padding: const EdgeInsets.all(6),
                  child: IconButton(
                    tooltip: ref.t('common.back'),
                    style: IconButton.styleFrom(
                      backgroundColor: context.c.surface,
                      foregroundColor: ink,
                      shape: const CircleBorder(),
                    ),
                    icon: const Icon(Icons.arrow_back, size: 20),
                    onPressed: () => context.go('/home'),
                  ),
                ),
              ),
              // الغلاف تحت الشريط العلوي (لا خلفه) وبنسبة البنر — يظهر كاملاً وواضحاً
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(kRadius),
                    child: AspectRatio(
                      aspectRatio: kBannerAspect,
                      child: c.cover != null
                          ? CachedNetworkImage(
                              imageUrl: c.cover!,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => _coverFallback(),
                              errorWidget: (_, _, _) => _coverFallback(),
                            )
                          : _coverFallback(),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.title,
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.35, color: ink),
                      ),
                      if (c.description != null && c.description!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(c.description!, style: TextStyle(color: context.c.textMuted, fontSize: 14.5, height: 1.7)),
                      ],
                      const SizedBox(height: 20),
                      if (c.sponsorName != null) ...[
                        _sponsorRow(c),
                        const SizedBox(height: 16),
                      ],
                      _progressCard(c),
                      const SizedBox(height: 24),
                      _participantsSection(),
                      const SizedBox(height: 24),
                      _actionButtons(c),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// شريط "برعاية" — شعار الجهة الراعية واسمها.
  Widget _sponsorRow(Campaign c) {
    final col = context.c;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: col.border),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Row(
        children: [
          if (c.sponsorLogo != null) ...[
            Container(
              width: 48,
              height: 48,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(kRadius),
                border: Border.all(color: col.border),
              ),
              child: CachedNetworkImage(imageUrl: c.sponsorLogo!, fit: BoxFit.contain),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ref.t('campaign.sponsoredBy'), style: TextStyle(fontSize: 12, color: col.textMuted)),
                Text(c.sponsorName!, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: col.ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _shareCampaign(Campaign c) {
    showSharePreview(
      context,
      cardSize: CampaignShareCard.size,
      buttonLabel: ref.t('share.share'),
      card: CampaignShareCard(
        title: c.title,
        coverUrl: c.cover,
        region: c.governorateName,
        treesCount: c.treesCount,
        goalTrees: c.goalTrees,
        progress: c.progress,
        participants: c.participantsCount,
        sponsorName: c.sponsorName,
      ),
      onShare: (ctx, key) => sharePngCard(ctx, key, fileName: 'nabtah-campaign-${c.id}', text: '${c.title} — #شجرة_وأثر'),
    );
  }

  void _showCertificate(Campaign c) {
    final user = ref.read(authProvider).user;
    if (user == null) return;
    showSharePreview(
      context,
      cardSize: CertificateCard.size,
      buttonLabel: ref.t('campaign.certificateShare'),
      card: CertificateCard(
        participantName: user.name,
        campaignTitle: c.title,
        trees: c.myTrees ?? 0,
        region: c.governorateName,
        endedOn: c.endsAt,
        sponsorName: c.sponsorName,
        sponsorLogoUrl: c.sponsorLogo,
      ),
      onShare: (ctx, key) => shareCertificatePdf(ctx, key, fileName: 'nabtah-certificate-${c.slug}'),
    );
  }

  Widget _progressCard(Campaign c) {
    final col = context.c;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: col.surface,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: col.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(ref.t('campaign.progress'),
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: col.textMuted)),
              const Spacer(),
              Text(
                '${c.treesCount} / ${c.goalTrees} ${ref.t('campaign.trees')} (${c.progress}%)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: col.ink),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: c.progress / 100,
            minHeight: 10,
            backgroundColor: col.surfaceAlt,
            color: col.success,
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: col.border))),
            padding: const EdgeInsets.only(top: 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: BigStat(value: '${c.participantsCount}', label: ref.t('campaign.participant'), size: 26)),
                  VerticalDivider(width: 24, color: col.border),
                  Expanded(child: BigStat(value: '${c.treesCount}', label: ref.t('campaign.treesPlanted'), size: 26)),
                  if (c.governorateName != null) ...[
                    VerticalDivider(width: 24, color: col.border),
                    Expanded(child: BigStat(value: c.governorateName!, label: ref.t('campaign.region'), text: true)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _avatar(CampaignParticipant p, double r) {
    final col = context.c;
    return CircleAvatar(
      radius: r,
      backgroundColor: col.surfaceAlt,
      backgroundImage: p.avatar != null ? NetworkImage(p.avatar!) : null,
      child: p.avatar == null
          ? Text(p.name.isNotEmpty ? p.name[0] : '؟',
              style: TextStyle(color: col.ink, fontWeight: FontWeight.w600, fontSize: r * 0.8))
          : null,
    );
  }

  Widget _participantsSection() {
    final col = context.c;
    final header = SectionHeader(
      '${ref.t('campaign.participants')} · $_participantsTotal',
      action: _participantsTotal > 0
          ? InkWell(
              onTap: _showAllParticipants,
              child: Text(ref.t('campaign.viewAll'),
                  style: TextStyle(color: context.scheme.primary, fontWeight: FontWeight.w600, fontSize: 13)),
            )
          : null,
    );

    if (_participantsTotal == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(_plain(ref.t('campaign.beFirst')),
                textAlign: TextAlign.center, style: TextStyle(color: col.textMuted)),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        for (final p in _participants.take(3))
          InkWell(
            onTap: _showAllParticipants,
            child: Container(
              constraints: const BoxConstraints(minHeight: 54),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: col.border))),
              child: Row(
                children: [
                  _avatar(p, 17),
                  const SizedBox(width: 12),
                  Expanded(child: Text(p.name, style: TextStyle(fontSize: 15, color: col.ink))),
                  Text('${p.plantsCount}', style: TextStyle(fontSize: 13, color: col.textMuted)),
                  const SizedBox(width: 4),
                  Icon(Icons.eco_outlined, size: 15, color: col.textMuted),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _plain(String s) =>
      s.replaceAll(RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true), '').trim();

  void _showAllParticipants() {
    final c = _campaign;
    if (c == null) return;
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _ParticipantsSheet(
        campaignId: c.id,
        total: _participantsTotal,
        title: ref.t('campaign.participants'),
        service: _service,
      ),
    );
  }

  Widget _actionButtons(Campaign c) {
    final col = context.c;
    // الحملة المنتهية: لا انضمام ولا زراعة — للمشارك زر شهادة المشاركة.
    if (c.status == 'ended' && c.isJoined) {
      return Material(
        color: deepGreen,
        borderRadius: BorderRadius.circular(kRadius),
        child: InkWell(
          onTap: () => _showCertificate(c),
          borderRadius: BorderRadius.circular(kRadius),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.workspace_premium_outlined, color: accentColor, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ref.t('campaign.certificate'),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFFF7F6F2))),
                      const SizedBox(height: 2),
                      Text(ref.t('campaign.certificateHint'),
                          style: const TextStyle(fontSize: 12.5, color: Color(0xFFCFE0D3))),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left, color: Color(0xFFF7F6F2)),
              ],
            ),
          ),
        ),
      );
    }
    if (c.status == 'ended') {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: col.surface,
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: col.ink, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(Icons.flag_outlined, color: col.ink),
            const SizedBox(width: 12),
            Expanded(
              child: Text(ref.t('campaign.endedNote'),
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: col.ink)),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ElevatedButton.icon(
          onPressed: (_locating || _busy) ? null : _plantHere,
          icon: _locating
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: inkColor))
              : const Icon(Icons.location_on_outlined),
          label: Text(_locating ? ref.t('campaign.locating') : ref.t('campaign.plantHere')),
          style: ElevatedButton.styleFrom(minimumSize: const Size(0, 56)),
        ),
        const SizedBox(height: 10),
        c.isJoined
            ? OutlinedButton.icon(
                onPressed: _busy ? null : _toggleJoin,
                icon: const Icon(Icons.check_circle_outline),
                label: Text(_busy ? '...' : ref.t('campaign.joined')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: col.success,
                  side: BorderSide(color: col.success, width: 1.5),
                  minimumSize: const Size(0, 52),
                ),
              )
            : FilledButton.icon(
                onPressed: _busy ? null : _toggleJoin,
                icon: const Icon(Icons.group_add_outlined),
                label: Text(_busy ? '...' : ref.t('campaign.join')),
              ),
      ],
    );
  }

  Widget _coverFallback() => const HatchPlaceholder(icon: Icons.forest_outlined);
}

/// قائمة كل المشاركين مرتّبة حسب عدد الأشجار — تحميل تدريجي.
class _ParticipantsSheet extends StatefulWidget {
  final int campaignId;
  final int total;
  final String title;
  final CampaignService service;
  const _ParticipantsSheet({required this.campaignId, required this.total, required this.title, required this.service});

  @override
  State<_ParticipantsSheet> createState() => _ParticipantsSheetState();
}

class _ParticipantsSheetState extends State<_ParticipantsSheet> {
  final List<CampaignParticipant> _items = [];
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    final (list, _, more) = await widget.service.participants(widget.campaignId, page: _page + 1);
    if (!mounted) return;
    setState(() {
      _items.addAll(list);
      _page++;
      _hasMore = more;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      minChildSize: 0.4,
      builder: (ctx, scroll) => Column(
        children: [
          const SizedBox(height: 10),
          Container(width: 44, height: 4,
              decoration: BoxDecoration(color: context.c.border, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Row(
              children: [
                Icon(Icons.groups_rounded, color: context.scheme.primary),
                const SizedBox(width: 8),
                Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const Spacer(),
                Text('${widget.total}', style: TextStyle(color: context.c.textMuted, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.pixels > n.metrics.maxScrollExtent - 200) _loadMore();
                return false;
              },
              child: ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: _items.length + (_hasMore ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i >= _items.length) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
                    );
                  }
                  final p = _items[i];
                  return ListTile(
                    leading: CircleAvatar(
                      radius: 20,
                      backgroundColor: context.scheme.primary.withValues(alpha: 0.12),
                      backgroundImage: p.avatar != null ? NetworkImage(p.avatar!) : null,
                      child: p.avatar == null
                          ? Text(p.name.isNotEmpty ? p.name[0] : '\u061f',
                              style: TextStyle(color: context.scheme.primary, fontWeight: FontWeight.bold))
                          : null,
                    ),
                    title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.eco, size: 16, color: context.c.success),
                        const SizedBox(width: 4),
                        Text('${p.plantsCount}',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(fontWeight: FontWeight.w700, color: context.c.success, fontSize: 14)),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
