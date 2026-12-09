// Profile avatar/button, its dropdown menu, and the Settings page.
import 'package:flutter/material.dart';
import 'dash_theme.dart';

class DashAvatar extends StatelessWidget {
  final String initials;
  final double size;
  const DashAvatar({super.key, required this.initials, this.size = 36});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [AppTheme.accent1, Color(0xFF8B5CF6)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      borderRadius: BorderRadius.circular(size * 0.32),
      boxShadow: [BoxShadow(color: AppTheme.accent1.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 3))],
    ),
    alignment: Alignment.center,
    child: Text(initials, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.36)),
  );
}

class RoleBadge extends StatelessWidget {
  final AppTheme theme;
  final String role;
  const RoleBadge({super.key, required this.theme, required this.role});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: theme.accentSoft, borderRadius: BorderRadius.circular(20)),
    child: Text(role, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: theme.accentFg)),
  );
}

/// Header button that opens the profile menu.
class ProfileButton extends StatelessWidget {
  final AppTheme theme;
  final DashClaims me;
  final String role;
  final bool compact;
  final bool active;
  final VoidCallback onPressed;
  const ProfileButton({super.key, required this.theme, required this.me, required this.role, required this.compact, required this.onPressed, this.active = false});

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Semantics(
      button: true,
      label: 'Profile menu',
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.fromLTRB(compact ? 4 : 5, 4, compact ? 4 : 10, 4),
          decoration: BoxDecoration(
            color: active ? t.accentSoft : t.bgCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: active ? AppTheme.accent1.withOpacity(0.4) : t.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DashAvatar(initials: me.initials, size: 32),
              if (!compact) ...[
                const SizedBox(width: 9),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: Text(me.name, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.textPri, height: 1.15)),
                    ),
                    Text(role, style: TextStyle(fontSize: 10.5, color: t.textMuted, height: 1.2)),
                  ],
                ),
                const SizedBox(width: 6),
                Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: t.textMuted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileMenuItem {
  final IconData icon;
  final String label;
  final int badge;
  final VoidCallback onTap;
  const ProfileMenuItem({required this.icon, required this.label, required this.onTap, this.badge = 0});
}

class ProfileMenuPanel extends StatelessWidget {
  final AppTheme theme;
  final DashClaims me;
  final String role;
  final List<ProfileMenuItem> items;
  final VoidCallback onLogout;
  const ProfileMenuPanel({super.key, required this.theme, required this.me, required this.role, required this.items, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: t.bgCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.border),
          boxShadow: [BoxShadow(color: t.shadow, blurRadius: 32, offset: const Offset(0, 12))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  DashAvatar(initials: me.initials, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(me.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPri)),
                        if (me.employeeCode.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(me.employeeCode, style: TextStyle(fontSize: 12, color: t.textMuted, letterSpacing: 0.3)),
                          ),
                        const SizedBox(height: 6),
                        RoleBadge(theme: t, role: role),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: t.border),
            Padding(
              padding: const EdgeInsets.all(6),
              child: Column(children: [for (final i in items) _MenuRow(theme: t, item: i)]),
            ),
            Divider(height: 1, color: t.border),
            Padding(
              padding: const EdgeInsets.all(6),
              child: _MenuRow(theme: t, item: ProfileMenuItem(icon: Icons.logout_rounded, label: 'Log out', onTap: onLogout), danger: true),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatefulWidget {
  final AppTheme theme;
  final ProfileMenuItem item;
  final bool danger;
  const _MenuRow({required this.theme, required this.item, this.danger = false});
  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final color = widget.danger ? const Color(0xFFEF4444) : t.textSec;
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: InkWell(
        onTap: widget.item.onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: _h ? (widget.danger ? const Color(0xFFEF4444).withOpacity(0.08) : t.bgSurface) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(widget.item.icon, size: 18, color: color),
              const SizedBox(width: 12),
              Expanded(child: Text(widget.item.label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: color))),
              if (widget.item.badge > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: AppTheme.accent1, borderRadius: BorderRadius.circular(10)),
                  child: Text('${widget.item.badge}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Settings: profile details (read-only) + appearance. Nothing here changes
/// permissions or touches the API.
class DashSettingsPage extends StatelessWidget {
  final DashClaims me;
  final String role;
  final Future<void> Function() onLogout;
  const DashSettingsPage({super.key, required this.me, required this.role, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, mode, _) {
        final dark = mode == ThemeMode.dark;
        final t = AppTheme(dark);
        Widget card(String title, List<Widget> children) => Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: t.bgCard, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.border)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPri)),
            const SizedBox(height: 14),
            ...children,
          ]),
        );
        Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            SizedBox(width: 130, child: Text(k, style: TextStyle(fontSize: 13, color: t.textMuted))),
            Expanded(child: Text(v.isEmpty ? '—' : v, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: t.textPri))),
          ]),
        );
        return Scaffold(
          backgroundColor: t.bg,
          appBar: AppBar(
            backgroundColor: t.bgCard,
            elevation: 0,
            scrolledUnderElevation: 0,
            iconTheme: IconThemeData(color: t.textSec),
            title: Text('Settings', style: TextStyle(color: t.textPri, fontWeight: FontWeight.w700, fontSize: 17)),
            shape: Border(bottom: BorderSide(color: t.border)),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                card('Profile', [
                  Row(children: [
                    DashAvatar(initials: me.initials, size: 52),
                    const SizedBox(width: 14),
                    Expanded(child: Text(me.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: t.textPri))),
                    RoleBadge(theme: t, role: role),
                  ]),
                  const SizedBox(height: 12),
                  row('Employee code', me.employeeCode),
                  row('Email', me.email),
                  row('Role', role),
                ]),
                card('Appearance', [
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.wb_sunny_rounded, size: 16), label: Text('Light')),
                      ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.nights_stay_rounded, size: 16), label: Text('Dark')),
                    ],
                    selected: {mode},
                    onSelectionChanged: (s) => themeNotifier.value = s.first,
                  ),
                ]),
                card('Session', [
                  Text('You stay signed in on this device until you log out.', style: TextStyle(fontSize: 13, color: t.textMuted)),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      await onLogout();
                    },
                    icon: const Icon(Icons.logout_rounded, size: 16),
                    label: const Text('Log out'),
                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFEF4444)),
                  ),
                ]),
              ]),
            ),
          ),
        );
      },
    );
  }
}
