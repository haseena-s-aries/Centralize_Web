// Application launcher grid + card.
import 'package:flutter/material.dart';
import 'dash_apps.dart';
import 'dash_theme.dart';

class DashAppGrid extends StatelessWidget {
  final List<DashApp> apps;
  final AppTheme theme;
  final void Function(DashApp) onOpen;
  const DashAppGrid({super.key, required this.apps, required this.theme, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, c) {
        final w = c.crossAxisExtent;
        final cols = w >= 1180 ? 4 : w >= 860 ? 3 : w >= 560 ? 2 : 1;
        return SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            mainAxisExtent: 188,
          ),
          delegate: SliverChildBuilderDelegate(
            (_, i) => RepaintBoundary(child: DashAppCard(app: apps[i], theme: theme, onTap: () => onOpen(apps[i]))),
            childCount: apps.length,
          ),
        );
      },
    );
  }
}

class DashAppCard extends StatefulWidget {
  final DashApp app;
  final AppTheme theme;
  final VoidCallback onTap;
  const DashAppCard({super.key, required this.app, required this.theme, required this.onTap});
  @override
  State<DashAppCard> createState() => _DashAppCardState();
}

class _DashAppCardState extends State<DashAppCard> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final a = widget.app;
    final p = a.palette;
    final t = widget.theme;
    final accent = p.accent;
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      cursor: SystemMouseCursors.click,
      child: Semantics(
        button: true,
        label: 'Open ${a.title}',
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, _h ? -3 : 0, 0),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: t.bgCard,
              borderRadius: BorderRadius.circular(18),
              // minimal border: hairline, tinted only on hover
              border: Border.all(color: _h ? accent.withOpacity(0.35) : t.border.withOpacity(t.isDark ? 1 : 0.8)),
              boxShadow: [
                BoxShadow(
                  color: _h ? accent.withOpacity(t.isDark ? 0.18 : 0.14) : t.shadow,
                  blurRadius: _h ? 28 : 14,
                  offset: Offset(0, _h ? 12 : 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: p.gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
                        borderRadius: BorderRadius.circular(13),
                        boxShadow: [BoxShadow(color: accent.withOpacity(0.28), blurRadius: 10, offset: const Offset(0, 4))],
                      ),
                      child: Icon(a.icon, color: Colors.white, size: 22),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: accent.withOpacity(t.isDark ? 0.16 : 0.10), borderRadius: BorderRadius.circular(20)),
                      child: Text(a.badge, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.7, color: t.isDark ? p.badgeText : accent)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: t.textPri, letterSpacing: -0.3)),
                const SizedBox(height: 3),
                Text(a.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: t.textMuted)),
                const Spacer(),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 36,
                  decoration: BoxDecoration(
                    color: _h ? accent : accent.withOpacity(t.isDark ? 0.12 : 0.08),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Open App', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _h ? Colors.white : (t.isDark ? p.badgeText : accent))),
                      const SizedBox(width: 6),
                      AnimatedSlide(
                        duration: const Duration(milliseconds: 200),
                        offset: _h ? const Offset(0.25, 0) : Offset.zero,
                        child: Icon(Icons.arrow_forward_rounded, size: 15, color: _h ? Colors.white : (t.isDark ? p.badgeText : accent)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
