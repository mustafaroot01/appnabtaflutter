import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../providers/locale_provider.dart';
import '../../services/app_config_service.dart';
import '../../widgets/fade_in.dart';
import '../../widgets/shimmer.dart';
import '../../widgets/ui.dart';

/// تاريخ قصير: "12 تشرين الثاني 2026" بالعربية، أو "12 Nov 2026".
String formatPostDate(DateTime? d, AppLanguage lang) {
  if (d == null) return '';
  const ar = ['كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران', 'تموز', 'آب', 'أيلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول'];
  const en = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final m = (lang.code == 'en' ? en : ar)[d.month - 1];
  return '${d.day} $m ${d.year}';
}

/// تبويب المدونة: منشورات من لوحة التحكم (صورة + نص + رابط).
class BlogScreen extends ConsumerStatefulWidget {
  const BlogScreen({super.key});

  @override
  ConsumerState<BlogScreen> createState() => _BlogScreenState();
}

class _BlogScreenState extends ConsumerState<BlogScreen> {
  final _service = AppConfigService.instance;
  final _scroll = ScrollController();
  List<Post> _posts = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _failed = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    final cached = _service.cachedPosts;
    if (cached != null) {
      _posts = cached;
      _loading = false;
    }
    _load();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await _service.posts(page: 1);
      if (!mounted) return;
      setState(() {
        _posts = r.posts;
        _hasMore = r.hasMore;
        _page = 1;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = _posts.isEmpty;
      });
    }
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final r = await _service.posts(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _posts = [..._posts, ...r.posts];
        _hasMore = r.hasMore;
        _page++;
      });
    } catch (_) {
      // نترك الزر/التمرير يعيد المحاولة لاحقاً
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      backgroundColor: c.pageBg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ref.t('blog.title'),
                        style: TextStyle(
                          fontFamily: displayFont,
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(ref.t('blog.subtitle'), style: TextStyle(fontSize: 14, color: c.textMuted)),
                    ],
                  ),
                ),
              ),
              if (_loading)
                const SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverToBoxAdapter(child: ShimmerList(count: 4)),
                )
              else if (_failed)
                SliverFillRemaining(hasScrollBody: false, child: _state(Icons.wifi_off_rounded, ref.t('blog.loadFailed'), retry: true))
              else if (_posts.isEmpty)
                SliverFillRemaining(hasScrollBody: false, child: _state(Icons.article_outlined, ref.t('blog.empty'), sub: ref.t('blog.emptySub')))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  sliver: SliverList.builder(
                    itemCount: _posts.length + (_loadingMore ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i >= _posts.length) {
                        return const Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
                        );
                      }
                      final p = _posts[i];
                      return FadeSlideIn(
                        delay: (i * 40).clamp(0, 240),
                        child: i == 0 ? _featured(p) : _row(p),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _open(Post p) => context.go('/blog/${p.id}', extra: p);

  /// أحدث منشور: بطاقة كبيرة بالصورة.
  Widget _featured(Post p) {
    final c = context.c;
    final lang = ref.watch(localeProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadius),
          side: BorderSide(color: c.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(p),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (p.image != null)
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: CachedNetworkImage(
                    imageUrl: p.image!,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => const HatchPlaceholder(),
                    errorWidget: (_, _, _) => const HatchPlaceholder(),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(formatPostDate(p.publishedAt, lang),
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.textMuted)),
                    const SizedBox(height: 6),
                    Text(
                      p.title,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.4, color: c.ink),
                    ),
                    if ((p.body ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        p.body!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.5, height: 1.7, color: c.textMuted),
                      ),
                    ],
                    if (p.linkUrl != null) ...[
                      const SizedBox(height: 10),
                      _linkHint(p),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// بقية المنشورات: صفّ بصورة مصغّرة.
  Widget _row(Post p) {
    final c = context.c;
    final lang = ref.watch(localeProvider);
    return InkWell(
      onTap: () => _open(p),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadius),
              child: SizedBox(
                width: 92,
                height: 72,
                child: p.image != null
                    ? CachedNetworkImage(
                        imageUrl: p.image!,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => const HatchPlaceholder(),
                        errorWidget: (_, _, _) => const HatchPlaceholder(),
                      )
                    : Container(
                        color: c.surfaceAlt,
                        child: Icon(Icons.article_outlined, color: c.textMuted),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.45, color: c.ink),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(formatPostDate(p.publishedAt, lang),
                          style: TextStyle(fontSize: 12.5, color: c.textMuted)),
                      if (p.linkUrl != null) ...[
                        const SizedBox(width: 8),
                        Icon(Icons.open_in_new_rounded, size: 14, color: c.textMuted),
                      ],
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

  Widget _linkHint(Post p) {
    final c = context.c;
    final green = context.isDark ? secondaryColor : primaryColor;
    return Row(
      children: [
        Icon(Icons.open_in_new_rounded, size: 16, color: green),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            (p.linkLabel ?? '').isNotEmpty ? p.linkLabel! : ref.t('blog.openLink'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: green),
          ),
        ),
        const SizedBox(width: 4),
        Icon(Icons.chevron_left, size: 18, color: c.textMuted),
      ],
    );
  }

  Widget _state(IconData icon, String title, {String? sub, bool retry = false}) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 80),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 44, color: c.textMuted),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: c.ink)),
          if (sub != null) ...[
            const SizedBox(height: 6),
            Text(sub, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.6, color: c.textMuted)),
          ],
          if (retry) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () {
                setState(() => _loading = true);
                _load();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: Text(ref.t('blog.retry')),
            ),
          ],
        ],
      ),
    );
  }
}
