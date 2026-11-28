import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../config/theme.dart';

/// عرض شرائح لصور النبتة: تمرير أفقي + مؤشّرات نقطية + عدّاد.
/// عند عدم وجود صور يعرض بديلًا بشعار النبتة.
class ImageCarousel extends StatefulWidget {
  final List<String> images;
  final double height;
  final BorderRadius borderRadius;

  /// لون البديل عند غياب الصور.
  final Color? accent;

  /// التنقّل التلقائي بين الصور (للبنرات العلوية).
  final bool autoPlay;

  /// السماح بالضغط لعرض الصورة بالحجم الكامل.
  final bool allowFullScreen;

  const ImageCarousel({
    super.key,
    required this.images,
    this.height = 210,
    this.borderRadius = const BorderRadius.all(Radius.circular(3)),
    this.accent,
    this.autoPlay = false,
    this.allowFullScreen = false,
  });

  @override
  State<ImageCarousel> createState() => _ImageCarouselState();
}

class _ImageCarouselState extends State<ImageCarousel> {
  late final PageController _controller = PageController();
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.autoPlay) _startAutoPlay();
  }

  void _startAutoPlay() {
    final count = widget.images.where((u) => u.isNotEmpty).length;
    if (count < 2) return;
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_index + 1) % count;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _openFullScreen(BuildContext context, List<String> imgs, int initial) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        pageBuilder: (_, __, ___) => _FullScreenViewer(images: imgs, initial: initial),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent ?? context.scheme.primary;
    final imgs = widget.images.where((u) => u.isNotEmpty).toList();

    if (imgs.isEmpty) {
      return ClipRRect(
        borderRadius: widget.borderRadius,
        child: Container(
          height: widget.height,
          width: double.infinity,
          color: accent.withValues(alpha: 0.12),
          child: Icon(Icons.eco, size: widget.height * 0.34, color: accent),
        ),
      );
    }

    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: imgs.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => GestureDetector(
                onTap: widget.allowFullScreen ? () => _openFullScreen(context, imgs, i) : null,
                child: CachedNetworkImage(
                  imageUrl: imgs[i],
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => Container(
                    color: accent.withValues(alpha: 0.12),
                    child: Icon(Icons.broken_image_outlined, size: 46, color: accent),
                  ),
                  placeholder: (ctx, _) => Container(
                    color: context.c.surfaceAlt,
                    child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                ),
              ),
            ),

            // عدّاد الصور
            if (imgs.length > 1)
              PositionedDirectional(
                top: 10,
                end: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(kRadius),
                  ),
                  child: Text(
                    '${_index + 1}/${imgs.length}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ),

            // مؤشّرات نقطية
            if (imgs.length > 1)
              PositionedDirectional(
                bottom: 10,
                start: 0,
                end: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(imgs.length, (i) {
                    final active = i == _index;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: active ? 20 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: active ? Colors.white : Colors.white.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FullScreenViewer extends StatefulWidget {
  final List<String> images;
  final int initial;
  const _FullScreenViewer({required this.images, required this.initial});

  @override
  State<_FullScreenViewer> createState() => _FullScreenViewerState();
}

class _FullScreenViewerState extends State<_FullScreenViewer> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initial;
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.images.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: Center(
                child: CachedNetworkImage(
                  imageUrl: widget.images[i],
                  fit: BoxFit.contain,
                  errorWidget: (_, _, _) => const Icon(Icons.broken_image_outlined, size: 64, color: Colors.white38),
                  placeholder: (_, _) => const Center(child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                ),
              ),
            ),
          ),
          // زر الإغلاق
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            right: 12,
            child: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
              style: IconButton.styleFrom(backgroundColor: Colors.black45),
            ),
          ),
          // عدّاد
          if (widget.images.length > 1)
            Positioned(
              top: MediaQuery.of(context).padding.top + 14,
              left: 0, right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(kRadius)),
                  child: Text(
                    '${_index + 1} / ${widget.images.length}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
