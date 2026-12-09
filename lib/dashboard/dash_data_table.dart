// Generic responsive data table: sortable headers, pagination, card layout on
// narrow screens, horizontal scroll when a wide table is squeezed.
import 'package:flutter/material.dart';
import 'dash_theme.dart';

class DashCol<T> {
  final String label;
  final double flex;
  final double minWidth;
  final Comparable Function(T)? sortValue;
  final Widget Function(T) cell;
  final Alignment align;
  const DashCol({
    required this.label,
    required this.cell,
    this.flex = 1,
    this.minWidth = 100,
    this.sortValue,
    this.align = Alignment.centerLeft,
  });
}

class DashDataTable<T> extends StatefulWidget {
  final AppTheme theme;
  final List<T> items;
  final List<DashCol<T>> columns;
  final Widget Function(T) mobileCard;
  final int pageSize;
  final int initialSortCol;
  final bool initialAscending;
  final double mobileBreakpoint;
  const DashDataTable({
    super.key,
    required this.theme,
    required this.items,
    required this.columns,
    required this.mobileCard,
    this.pageSize = 10,
    this.initialSortCol = 0,
    this.initialAscending = true,
    this.mobileBreakpoint = 640,
  });

  @override
  State<DashDataTable<T>> createState() => _DashDataTableState<T>();
}

class _DashDataTableState<T> extends State<DashDataTable<T>> {
  late int _sortCol = widget.initialSortCol;
  late bool _asc = widget.initialAscending;
  int _page = 0;
  late int _pageSize = widget.pageSize;

  @override
  void didUpdateWidget(covariant DashDataTable<T> old) {
    super.didUpdateWidget(old);
    if (!identical(old.items, widget.items)) _page = 0;
  }

  List<T> get _sorted {
    final list = List<T>.from(widget.items);
    final c = widget.columns[_sortCol];
    final sv = c.sortValue;
    if (sv != null) {
      list.sort((a, b) {
        final x = sv(a), y = sv(b);
        final r = Comparable.compare(x, y);
        return _asc ? r : -r;
      });
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final sorted = _sorted;
    final pages = (sorted.length / _pageSize).ceil().clamp(1, 1 << 30);
    if (_page >= pages) _page = pages - 1;
    final start = _page * _pageSize;
    final slice = sorted.skip(start).take(_pageSize).toList();

    return LayoutBuilder(builder: (context, c) {
      final narrow = c.maxWidth < widget.mobileBreakpoint;
      final minW = widget.columns.fold<double>(0, (a, b) => a + b.minWidth);
      Widget body;
      if (narrow) {
        body = Column(children: [
          for (final r in slice) Container(
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.border.withOpacity(0.7)))),
            child: widget.mobileCard(r),
          ),
        ]);
      } else {
        final tableW = c.maxWidth < minW ? minW : c.maxWidth;
        final table = SizedBox(
          width: tableW,
          child: Column(children: [
            _header(t),
            for (final r in slice) _row(t, r),
          ]),
        );
        body = c.maxWidth < minW
            ? Scrollbar(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: table))
            : table;
      }
      return Container(
        decoration: BoxDecoration(color: t.bgCard, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.border)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          body,
          _footer(t, sorted.length, start, slice.length, pages, narrow),
        ]),
      );
    });
  }

  Widget _header(AppTheme t) => Container(
    height: 46,
    color: t.bgSurface,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(children: [
      for (var i = 0; i < widget.columns.length; i++)
        Expanded(
          flex: (widget.columns[i].flex * 100).round(),
          child: Align(
            alignment: widget.columns[i].align,
            child: InkWell(
              onTap: widget.columns[i].sortValue == null ? null : () => setState(() { if (_sortCol == i) { _asc = !_asc; } else { _sortCol = i; _asc = true; } _page = 0; }),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(widget.columns[i].label.toUpperCase(), overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: _sortCol == i ? t.accentFg : t.textMuted))),
                if (widget.columns[i].sortValue != null) ...[
                  const SizedBox(width: 4),
                  Icon(_sortCol == i ? (_asc ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded) : Icons.unfold_more_rounded, size: 14, color: _sortCol == i ? t.accentFg : t.textMuted.withOpacity(0.6)),
                ],
              ]),
            ),
          ),
        ),
    ]),
  );

  Widget _row(AppTheme t, T item) => _HoverRow(
    theme: t,
    child: Row(children: [
      for (final col in widget.columns)
        Expanded(flex: (col.flex * 100).round(), child: Align(alignment: col.align, child: col.cell(item))),
    ]),
  );

  Widget _footer(AppTheme t, int total, int start, int shown, int pages, bool narrow) {
    final from = total == 0 ? 0 : start + 1;
    final to = start + shown;
    final btn = (IconData i, String tip, VoidCallback? f) => IconButton(tooltip: tip, onPressed: f, icon: Icon(i, size: 20), color: t.textSec, disabledColor: t.textMuted.withOpacity(0.35), visualDensity: VisualDensity.compact);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border))),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Text(total == 0 ? '0 results' : '$from–$to of $total', style: TextStyle(fontSize: 12.5, color: t.textMuted)),
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (!narrow) ...[
              Text('Rows', style: TextStyle(fontSize: 12.5, color: t.textMuted)),
              const SizedBox(width: 6),
              DropdownButton<int>(
                value: _pageSize,
                underline: const SizedBox.shrink(),
                isDense: true,
                dropdownColor: t.bgCard,
                style: TextStyle(fontSize: 12.5, color: t.textSec),
                items: const [10, 25, 50].map((n) => DropdownMenuItem(value: n, child: Text('$n'))).toList(),
                onChanged: (v) => setState(() { _pageSize = v ?? 10; _page = 0; }),
              ),
              const SizedBox(width: 10),
            ],
            btn(Icons.chevron_left_rounded, 'Previous page', _page > 0 ? () => setState(() => _page--) : null),
            Text('${_page + 1} / $pages', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textSec)),
            btn(Icons.chevron_right_rounded, 'Next page', _page < pages - 1 ? () => setState(() => _page++) : null),
          ]),
        ],
      ),
    );
  }
}

class _HoverRow extends StatefulWidget {
  final AppTheme theme;
  final Widget child;
  const _HoverRow({required this.theme, required this.child});
  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: _h ? t.bgSurface.withOpacity(0.7) : Colors.transparent,
          border: Border(top: BorderSide(color: t.border.withOpacity(0.7))),
        ),
        child: widget.child,
      ),
    );
  }
}

/// Shared page chrome: title / subtitle / actions, consistent across modules.
class DashModuleHeader extends StatelessWidget {
  final AppTheme theme;
  final String title;
  final String subtitle;
  final Widget? action;
  final bool compact;
  const DashModuleHeader({super.key, required this.theme, required this.title, required this.subtitle, this.action, this.compact = false});
  @override
  Widget build(BuildContext context) {
    final t = theme;
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: TextStyle(fontSize: compact ? 20 : 24, fontWeight: FontWeight.w800, color: t.textPri, letterSpacing: -0.5)),
      const SizedBox(height: 4),
      Text(subtitle, style: TextStyle(fontSize: 13, color: t.textMuted, height: 1.4)),
    ]);
    if (action == null) return text;
    return compact
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [text, const SizedBox(height: 12), action!])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: text), const SizedBox(width: 16), action!]);
  }
}

class DashPrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  const DashPrimaryButton({super.key, required this.label, this.icon, this.onPressed});
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    icon: Icon(icon ?? Icons.check_rounded, size: 18),
    label: Text(label),
    style: FilledButton.styleFrom(
      backgroundColor: AppTheme.accent1,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
    ),
  );
}

class DashOutlineButton extends StatelessWidget {
  final AppTheme theme;
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  const DashOutlineButton({super.key, required this.theme, required this.label, required this.icon, this.onPressed});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: Icon(icon, size: 17),
    label: Text(label),
    style: OutlinedButton.styleFrom(
      foregroundColor: theme.textSec,
      side: BorderSide(color: theme.border),
      backgroundColor: theme.bgCard,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );
}

InputDecoration dashInput(AppTheme t, {String? hint, IconData? icon, String? label}) => InputDecoration(
  hintText: hint,
  labelText: label,
  hintStyle: TextStyle(fontSize: 13.5, color: t.textMuted),
  labelStyle: TextStyle(fontSize: 13, color: t.textMuted),
  prefixIcon: icon == null ? null : Icon(icon, size: 19, color: t.textMuted),
  filled: true,
  fillColor: t.bgSurface,
  isDense: true,
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.border)),
  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.border)),
  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppTheme.accent1.withOpacity(0.7), width: 1.4)),
  errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFEF4444))),
  focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFEF4444), width: 1.4)),
);

/// Centered loading / empty / error block.
class DashStateBlock extends StatelessWidget {
  final AppTheme theme;
  final IconData? icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool loading;
  const DashStateBlock({super.key, required this.theme, required this.message, this.icon, this.actionLabel, this.onAction, this.loading = false});
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 20),
    decoration: BoxDecoration(color: theme.bgCard, borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.border)),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      if (loading) const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4)) else Icon(icon, size: 34, color: theme.textMuted),
      const SizedBox(height: 12),
      Text(message, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: theme.textSec)),
      if (actionLabel != null) ...[const SizedBox(height: 10), TextButton(onPressed: onAction, child: Text(actionLabel!))],
    ]),
  );
}
