import 'dart:async';
import 'package:flutter/material.dart';
import '../config/theme.dart';

enum _ToastTone { success, warning, error }

/// كبسولة تنبيه عائمة بسيطة وسلسة أعلى الشاشة فوق كل الصفحات.
class AppToast {
  static OverlayEntry? _currentEntry;

  static void success(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      _show(
        context,
        message,
        _ToastTone.success,
        actionLabel: actionLabel,
        onAction: onAction,
      );

  static void warning(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      _show(
        context,
        message,
        _ToastTone.warning,
        actionLabel: actionLabel,
        onAction: onAction,
      );

  static void error(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      _show(
        context,
        message,
        _ToastTone.error,
        actionLabel: actionLabel,
        onAction: onAction,
      );

  static void _dismissNow() {
    _currentEntry?.remove();
    _currentEntry = null;
  }

  static void _show(
    BuildContext context,
    String message,
    _ToastTone tone, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _dismissNow();

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _PillToastOverlay(
        message: message,
        tone: tone,
        actionLabel: actionLabel,
        onAction: onAction,
        onDismissed: () {
          if (_currentEntry == entry) {
            _dismissNow();
          } else {
            entry.remove();
          }
        },
      ),
    );

    _currentEntry = entry;
    overlay.insert(entry);
  }
}

class _PillToastOverlay extends StatefulWidget {
  final String message;
  final _ToastTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismissed;

  const _PillToastOverlay({
    required this.message,
    required this.tone,
    required this.onDismissed,
    this.actionLabel,
    this.onAction,
  });

  @override
  State<_PillToastOverlay> createState() => _PillToastOverlayState();
}

class _PillToastOverlayState extends State<_PillToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 190),
    reverseDuration: const Duration(milliseconds: 140),
  );

  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, -0.4),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));

  late final Animation<double> _scale = Tween<double>(
    begin: 0.94,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack));

  late final Animation<double> _fade = CurvedAnimation(
    parent: _ctrl,
    curve: Curves.easeOut,
  );

  Timer? _timer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _ctrl.forward();
    _timer = Timer(const Duration(milliseconds: 2400), _close);
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    _timer?.cancel();
    await _ctrl.reverse();
    if (mounted) widget.onDismissed();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (Color dotColor, IconData icon) = switch (widget.tone) {
      _ToastTone.success => (const Color(0xFF2FBF8F), Icons.check_rounded),
      _ToastTone.warning => (const Color(0xFFF59E0B), Icons.priority_high_rounded),
      _ToastTone.error => (const Color(0xFFEF4444), Icons.close_rounded),
    };

    final bg = context.isDark
        ? const Color(0xFF1F2E29)
        : const Color(0xFF14201C);

    return Positioned(
      top: MediaQuery.of(context).padding.top + 10,
      left: 20,
      right: 20,
      child: Center(
        child: SlideTransition(
          position: _slide,
          child: ScaleTransition(
            scale: _scale,
            child: FadeTransition(
              opacity: _fade,
              child: Material(
                color: Colors.transparent,
                child: Dismissible(
                  key: UniqueKey(),
                  direction: DismissDirection.up,
                  onDismissed: (_) {
                    _timer?.cancel();
                    widget.onDismissed();
                  },
                  child: GestureDetector(
                    onTap: _close,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(
                            color: dotColor.withValues(alpha: 0.4),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.22),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: dotColor,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(icon, color: Colors.white, size: 15),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                widget.message,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            if (widget.actionLabel != null &&
                                widget.onAction != null) ...[
                              const SizedBox(width: 10),
                              GestureDetector(
                                onTap: () {
                                  _close();
                                  widget.onAction?.call();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: dotColor.withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(kRadius),
                                  ),
                                  child: Text(
                                    widget.actionLabel!,
                                    style: TextStyle(
                                      color: dotColor,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
