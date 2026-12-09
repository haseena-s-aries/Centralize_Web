// Anchored popup (dropdown) used by the notification bell and profile menu.
import 'package:flutter/material.dart';

class DashPopupController {
  OverlayEntry? _entry;
  bool get isOpen => _entry != null;

  void close() {
    _entry?.remove();
    _entry = null;
  }

  /// Opens [builder]'s panel under [anchor], right-aligned to the screen edge
  /// area. On narrow screens the panel spans the width.
  void open(
    BuildContext anchor, {
    required WidgetBuilder builder,
    double width = 380,
    VoidCallback? onClosed,
  }) {
    if (isOpen) {
      close();
      return;
    }
    final overlay = Overlay.of(anchor);
    final box = anchor.findRenderObject() as RenderBox;
    final topLeft = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.of(anchor).size;
    final top = topLeft.dy + box.size.height + 8;
    final panelW = width.clamp(0, screen.width - 24).toDouble();
    // right edge of the anchor, kept inside the screen
    var left = topLeft.dx + box.size.width - panelW;
    left = left.clamp(12.0, screen.width - panelW - 12).toDouble();
    final maxH = screen.height - top - 16;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                close();
                onClosed?.call();
              },
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: panelW,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxH),
              child: _PopIn(child: Builder(builder: builder)),
            ),
          ),
        ],
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }
}

class _PopIn extends StatelessWidget {
  final Widget child;
  const _PopIn({required this.child});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 160),
    curve: Curves.easeOutCubic,
    builder: (_, v, c) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, (1 - v) * -6), child: c),
    ),
    child: child,
  );
}
