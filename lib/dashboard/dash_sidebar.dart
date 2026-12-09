// Sidebar: expanded / collapsed rail / mobile drawer. The caller decides which
// items exist (that is where role checks live) — this widget only renders them.
import 'package:flutter/material.dart';
import 'dash_profile.dart';
import 'dash_theme.dart';

class DashNavItem {
  final String id;
  final String label;
  final IconData icon;
  final int badge;
  final VoidCallback? onTap;
  const DashNavItem({required this.id, required this.label, required this.icon, this.badge = 0, this.onTap});
}

class DashNavSection {
  final String title;
  final List<DashNavItem> items;
  const DashNavSection(this.title, this.items);
}

class DashSidebar extends StatefulWidget {
  final AppTheme theme;
  final List<DashNavSection> sections;
  final String activeId;
  final bool collapsed;
  final VoidCallback? onToggleCollapse; // null inside the mobile drawer
  final DashClaims me;
  final String role;
  final VoidCallback onLogout;
  const DashSidebar({
    super.key,
    required this.theme,
    required this.sections,
    required this.activeId,
    required this.collapsed,
    required this.me,
    required this.role,
    required this.onLogout,
    this.onToggleCollapse,
  });

  @override
  State<DashSidebar> createState() => _DashSidebarState();
}

class _DashSidebarState extends State<DashSidebar> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final c = widget.collapsed;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: c ? AppTheme.sidebarCollapsedW : AppTheme.sidebarW,
      decoration: BoxDecoration(color: t.bgCard, border: Border(right: BorderSide(color: t.border))),
      clipBehavior: Clip.hardEdge,
      child: Column(
        children: [
          _Brand(theme: t, collapsed: c, onToggle: widget.onToggleCollapse),
          Expanded(
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: false,
              child: ListView(
                controller: _scroll,
                padding: EdgeInsets.symmetric(horizontal: c ? 12 : 12, vertical: 8),
                children: [
                  for (final s in widget.sections) ...[
                    if (c)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                        child: Divider(height: 1, color: t.border),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
                        child: Text(s.title.toUpperCase(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1.3, color: t.textMuted.withOpacity(0.85))),
                      ),
                    for (final i in s.items)
                      _NavTile(theme: t, item: i, active: i.id == widget.activeId, collapsed: c),
                  ],
                ],
              ),
            ),
          ),
          _SidebarProfile(theme: t, me: widget.me, role: widget.role, collapsed: c, onLogout: widget.onLogout),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  final AppTheme theme;
  final bool collapsed;
  final VoidCallback? onToggle;
  const _Brand({required this.theme, required this.collapsed, this.onToggle});
  @override
  Widget build(BuildContext context) {
    final t = theme;
    final logo = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppTheme.accent1, AppTheme.accent2], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(11),
        boxShadow: [BoxShadow(color: AppTheme.accent1.withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: const Icon(Icons.apps_rounded, color: Colors.white, size: 19),
    );
    final toggle = onToggle == null
        ? null
        : Tooltip(
            message: collapsed ? 'Expand sidebar' : 'Collapse sidebar',
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(9),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(collapsed ? Icons.keyboard_double_arrow_right_rounded : Icons.keyboard_double_arrow_left_rounded, size: 18, color: t.textMuted),
              ),
            ),
          );
    return Container(
      height: 68,
      padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 16),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.border))),
      child: collapsed
          ? Center(child: toggle == null ? logo : Tooltip(message: 'Expand sidebar', child: InkWell(onTap: onToggle, borderRadius: BorderRadius.circular(11), child: logo)))
          : Row(
              children: [
                logo,
                const SizedBox(width: 11),
                Expanded(
                  child: ShaderMask(
                    shaderCallback: (b) => const LinearGradient(colors: [AppTheme.accent1, Color(0xFF4F9BFF)]).createShader(b),
                    child: const Text('OneApp', maxLines: 1, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.6)),
                  ),
                ),
                if (toggle != null) toggle,
              ],
            ),
    );
  }
}

class _NavTile extends StatefulWidget {
  final AppTheme theme;
  final DashNavItem item;
  final bool active;
  final bool collapsed;
  const _NavTile({required this.theme, required this.item, required this.active, required this.collapsed});
  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final i = widget.item;
    final active = widget.active;
    final fg = active ? t.accentFg : (_h ? t.textPri : t.textMuted);

    final content = Stack(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 42,
          margin: const EdgeInsets.symmetric(vertical: 1.5),
          padding: EdgeInsets.symmetric(horizontal: widget.collapsed ? 0 : 12),
          decoration: BoxDecoration(
            color: active ? t.accentSoft : (_h ? t.bgSurface : Colors.transparent),
            borderRadius: BorderRadius.circular(11),
          ),
          child: widget.collapsed
              ? Center(
                  child: Stack(clipBehavior: Clip.none, children: [
                    Icon(i.icon, size: 20, color: fg),
                    if (i.badge > 0)
                      Positioned(right: -4, top: -3, child: Container(width: 9, height: 9, decoration: BoxDecoration(color: const Color(0xFFEF4444), shape: BoxShape.circle, border: Border.all(color: t.bgCard, width: 1.5)))),
                  ]),
                )
              : Row(
                  children: [
                    Icon(i.icon, size: 19, color: fg),
                    const SizedBox(width: 12),
                    Expanded(child: Text(i.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: fg))),
                    if (i.badge > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: active ? AppTheme.accent1 : AppTheme.accent1.withOpacity(0.9), borderRadius: BorderRadius.circular(10)),
                        child: Text('${i.badge}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                      ),
                  ],
                ),
        ),
        // active indicator
        Positioned(
          left: 0,
          top: 11,
          bottom: 11,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 3,
            decoration: BoxDecoration(color: active ? AppTheme.accent1 : Colors.transparent, borderRadius: const BorderRadius.horizontal(right: Radius.circular(3))),
          ),
        ),
      ],
    );

    final tile = MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      cursor: SystemMouseCursors.click,
      child: Semantics(button: true, selected: active, label: i.label, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: i.onTap, child: content)),
    );
    return widget.collapsed ? Tooltip(message: i.badge > 0 ? '${i.label} (${i.badge})' : i.label, preferBelow: false, waitDuration: const Duration(milliseconds: 250), child: tile) : tile;
  }
}

class _SidebarProfile extends StatelessWidget {
  final AppTheme theme;
  final DashClaims me;
  final String role;
  final bool collapsed;
  final VoidCallback onLogout;
  const _SidebarProfile({required this.theme, required this.me, required this.role, required this.collapsed, required this.onLogout});
  @override
  Widget build(BuildContext context) {
    final t = theme;
    final logout = Tooltip(
      message: 'Log out',
      child: InkWell(
        onTap: onLogout,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), border: Border.all(color: t.border)),
          child: Icon(Icons.logout_rounded, size: 16, color: t.textMuted),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border))),
      child: collapsed
          ? Column(mainAxisSize: MainAxisSize.min, children: [
              Tooltip(message: '${me.name} · $role', child: DashAvatar(initials: me.initials, size: 36)),
              const SizedBox(height: 10),
              logout,
            ])
          : Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: t.bgSurface, borderRadius: BorderRadius.circular(13)),
              child: Row(
                children: [
                  DashAvatar(initials: me.initials, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(me.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.textPri)),
                        Text(me.employeeCode.isNotEmpty ? '$role · ${me.employeeCode}' : role, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: t.textMuted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  logout,
                ],
              ),
            ),
    );
  }
}
