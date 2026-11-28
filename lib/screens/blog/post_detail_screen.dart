import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../l10n/translations.dart';
import '../../providers/locale_provider.dart';
import '../../services/app_config_service.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/ui.dart';
import 'blog_screen.dart';

/// تفاصيل منشور المدونة: الصورة كاملة + النص + زر الرابط الخارجي.
class PostDetailScreen extends ConsumerStatefulWidget {
  final int id;
  final Post? initial;
  const PostDetailScreen({super.key, required this.id, this.initial});

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  Post? _post;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _post = widget.initial;
    _loading = _post == null;
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await AppConfigService.instance.post(widget.id);
      if (mounted) setState(() { _post = p; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openLink(String url) async {
    final ok = await openExternal(url);
    if (!ok && mounted) AppToast.error(context, ref.t('blog.linkFailed'));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final p = _post;
    final lang = ref.watch(localeProvider);
    return Scaffold(
      backgroundColor: c.pageBg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: ref.t('common.back'),
          onPressed: () => context.go('/blog'),
        ),
        titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: c.ink),
        title: Text(ref.t('blog.title')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : p == null
              ? Center(child: Text(ref.t('blog.notFound')))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
                      children: [
                        if (p.image != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(kRadius),
                            child: CachedNetworkImage(
                              imageUrl: p.image!,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              placeholder: (_, _) => const AspectRatio(aspectRatio: 16 / 9, child: HatchPlaceholder()),
                              errorWidget: (_, _, _) => const AspectRatio(aspectRatio: 16 / 9, child: HatchPlaceholder()),
                            ),
                          ),
                        const SizedBox(height: 18),
                        Text(
                          formatPostDate(p.publishedAt, lang),
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textMuted),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.title,
                          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.45, color: c.ink),
                        ),
                        if ((p.body ?? '').isNotEmpty) ...[
                          const SizedBox(height: 14),
                          SelectableText(
                            p.body!,
                            style: TextStyle(fontSize: 16, height: 1.9, color: c.ink),
                          ),
                        ],
                        if (p.linkUrl != null) ...[
                          const SizedBox(height: 24),
                          SizedBox(
                            height: 52,
                            child: FilledButton.icon(
                              onPressed: () => _openLink(p.linkUrl!),
                              icon: const Icon(Icons.open_in_new_rounded, size: 20),
                              label: Text(
                                (p.linkLabel ?? '').isNotEmpty ? p.linkLabel! : ref.t('blog.openLink'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            Uri.tryParse(p.linkUrl!)?.host ?? p.linkUrl!,
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(fontSize: 12.5, color: c.textMuted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
    );
  }
}
