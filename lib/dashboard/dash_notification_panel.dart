// Notification dropdown (header bell) and full Notifications page — both render
// the same NotificationList so counts and read state always agree.
import 'package:flutter/material.dart';
import 'dash_notifications.dart';
import 'dash_theme.dart';

class NotificationBell extends StatelessWidget {
  final AppTheme theme;
  final NotificationController controller;
  final VoidCallback onPressed;
  final bool active;
  const NotificationBell({
    super.key,
    required this.theme,
    required this.controller,
    required this.onPressed,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) {
        final n = controller.unreadCount;
        return Tooltip(
          message: n > 0 ? '$n unread notifications' : 'Notifications',
          child: Semantics(
            button: true,
            label: n > 0 ? 'Notifications, $n unread' : 'Notifications',
            child: InkWell(
              onTap: onPressed,
              borderRadius: BorderRadius.circular(12),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: active ? theme.accentSoft : theme.bgCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: active ? AppTheme.accent1.withOpacity(0.4) : theme.border),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      n > 0 ? Icons.notifications_rounded : Icons.notifications_none_rounded,
                      size: 20,
                      color: n > 0 ? theme.accentFg : theme.textSec,
                    ),
                    if (n > 0)
                      Positioned(
                        right: -5,
                        top: -6,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 18),
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: theme.bgCard, width: 2),
                          ),
                          child: Text(
                            n > 99 ? '99+' : '$n',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 10,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The dropdown panel (card with header, filters, list, footer).
class NotificationDropdown extends StatelessWidget {
  final AppTheme theme;
  final NotificationController controller;
  final void Function(AppNotification) onOpen;
  final VoidCallback onViewAll;
  const NotificationDropdown({
    super.key,
    required this.theme,
    required this.controller,
    required this.onOpen,
    required this.onViewAll,
  });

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
        child: NotificationList(
          theme: t,
          controller: controller,
          onOpen: onOpen,
          maxListHeight: 360,
          footer: InkWell(
            onTap: onViewAll,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'View all notifications',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.accentFg),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.arrow_forward_rounded, size: 14, color: t.accentFg),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class NotificationList extends StatefulWidget {
  final AppTheme theme;
  final NotificationController controller;
  final void Function(AppNotification) onOpen;
  final double? maxListHeight; // null => fills the parent (page)
  final Widget? footer;
  const NotificationList({
    super.key,
    required this.theme,
    required this.controller,
    required this.onOpen,
    this.maxListHeight,
    this.footer,
  });

  @override
  State<NotificationList> createState() => _NotificationListState();
}

class _NotificationListState extends State<NotificationList> {
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final c = widget.controller;
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final shown = _unreadOnly ? c.items.where((n) => n.isUnread).toList() : c.items;
        final unread = c.unreadCount;

        Widget body;
        if (c.loading && c.items.isEmpty) {
          body = _state(t, child: const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2)), text: 'Loading notifications…');
        } else if (c.error != null && c.items.isEmpty) {
          body = _state(
            t,
            icon: Icons.cloud_off_rounded,
            text: c.error!,
            action: TextButton(onPressed: () => c.load(), child: const Text('Try again')),
          );
        } else if (shown.isEmpty) {
          body = _state(
            t,
            icon: _unreadOnly ? Icons.done_all_rounded : Icons.notifications_off_outlined,
            text: _unreadOnly ? 'No unread notifications' : "You're all caught up",
          );
        } else {
          final list = ListView.separated(
            shrinkWrap: widget.maxListHeight != null,
            padding: const EdgeInsets.symmetric(vertical: 6),
            itemCount: shown.length,
            separatorBuilder: (_, __) => Divider(height: 1, indent: 64, color: t.border.withOpacity(0.7)),
            itemBuilder: (_, i) => NotificationTile(
              notification: shown[i],
              theme: t,
              onTap: () => widget.onOpen(shown[i]),
              onMarkRead: () => c.markRead(shown[i].id),
            ),
          );
          body = widget.maxListHeight != null
              ? ConstrainedBox(constraints: BoxConstraints(maxHeight: widget.maxListHeight!), child: list)
              : Expanded(child: list);
        }

        return Column(
          mainAxisSize: widget.maxListHeight != null ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 6),
              child: Row(
                children: [
                  Text('Notifications', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPri, letterSpacing: -0.2)),
                  if (unread > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: t.accentSoft, borderRadius: BorderRadius.circular(20)),
                      child: Text('$unread new', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: t.accentFg)),
                    ),
                  ],
                  const Spacer(),
                  TextButton(
                    onPressed: unread > 0 ? c.markAllRead : null,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: t.accentFg,
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    child: const Text('Mark all as read'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  _FilterChip(theme: t, label: 'All', selected: !_unreadOnly, onTap: () => setState(() => _unreadOnly = false)),
                  const SizedBox(width: 8),
                  _FilterChip(theme: t, label: unread > 0 ? 'Unread ($unread)' : 'Unread', selected: _unreadOnly, onTap: () => setState(() => _unreadOnly = true)),
                  const Spacer(),
                  if (c.error != null && c.items.isNotEmpty)
                    Tooltip(
                      message: '${c.error} Tap to retry.',
                      child: InkWell(
                        onTap: () => c.load(),
                        child: const Icon(Icons.sync_problem_rounded, size: 16, color: Color(0xFFF59E0B)),
                      ),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: t.border),
            body,
            if (widget.footer != null) widget.footer!,
          ],
        );
      },
    );
  }

  Widget _state(AppTheme t, {IconData? icon, Widget? child, required String text, Widget? action}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          child ?? Icon(icon, size: 30, color: t.textMuted),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: t.textMuted, fontSize: 13)),
          if (action != null) action,
        ],
      ),
    ),
  );
}

class _FilterChip extends StatelessWidget {
  final AppTheme theme;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip({required this.theme, required this.label, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final t = theme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? t.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? AppTheme.accent1.withOpacity(0.35) : t.border),
        ),
        child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: selected ? t.accentFg : t.textMuted)),
      ),
    );
  }
}

class NotificationTile extends StatefulWidget {
  final AppNotification notification;
  final AppTheme theme;
  final VoidCallback onTap;
  final VoidCallback onMarkRead;
  const NotificationTile({super.key, required this.notification, required this.theme, required this.onTap, required this.onMarkRead});
  @override
  State<NotificationTile> createState() => _NotificationTileState();
}

class _NotificationTileState extends State<NotificationTile> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final n = widget.notification;
    final t = widget.theme;
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: InkWell(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          // unread rows carry a soft indigo wash; read rows are flat
          color: n.isUnread
              ? AppTheme.accent1.withOpacity(t.isDark ? 0.09 : 0.05)
              : (_h ? t.bgSurface : Colors.transparent),
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: n.color.withOpacity(n.isUnread ? 0.16 : 0.08), borderRadius: BorderRadius.circular(11)),
                child: Icon(n.icon, size: 17, color: n.isUnread ? n.color : n.color.withOpacity(0.6)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(n.title, style: TextStyle(fontSize: 13, fontWeight: n.isUnread ? FontWeight.w700 : FontWeight.w500, color: n.isUnread ? t.textPri : t.textSec)),
                    const SizedBox(height: 3),
                    Text(n.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.4, color: t.textMuted)),
                    const SizedBox(height: 5),
                    Text(timeAgo(n.createdAt), style: TextStyle(fontSize: 11, color: t.textMuted.withOpacity(0.8))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (n.isUnread)
                Tooltip(
                  message: 'Mark as read',
                  child: InkWell(
                    onTap: widget.onMarkRead,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: _h
                          ? Icon(Icons.check_rounded, size: 16, color: t.accentFg)
                          : Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppTheme.accent1, shape: BoxShape.circle)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-page Notifications (opened from the sidebar / "View all").
class NotificationsPage extends StatelessWidget {
  final NotificationController controller;
  final void Function(BuildContext, AppNotification) onOpen;
  const NotificationsPage({super.key, required this.controller, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, mode, _) {
        final t = AppTheme(mode == ThemeMode.dark);
        return Scaffold(
          backgroundColor: t.bg,
          appBar: AppBar(
            backgroundColor: t.bgCard,
            elevation: 0,
            scrolledUnderElevation: 0,
            iconTheme: IconThemeData(color: t.textSec),
            title: Text('Notifications', style: TextStyle(color: t.textPri, fontWeight: FontWeight.w700, fontSize: 17)),
            shape: Border(bottom: BorderSide(color: t.border)),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Container(
                margin: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: t.bgCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: t.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: NotificationList(theme: t, controller: controller, onOpen: (n) => onOpen(context, n)),
              ),
            ),
          ),
        );
      },
    );
  }
}
