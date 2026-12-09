// Top header: menu (mobile), greeting, app search, bell, theme switch, profile.
import 'package:flutter/material.dart';
import 'dash_theme.dart';

class DashHeader extends StatelessWidget {
  final AppTheme theme;
  final bool isDark;
  final bool isMobile;
  final bool isTablet;
  final DashClaims me;
  final TextEditingController search;
  final FocusNode searchFocus;
  final VoidCallback? onMenu;
  final Widget bell;
  final Widget profile;
  final bool showSearch;
  const DashHeader({
    super.key,
    required this.theme,
    required this.isDark,
    required this.isMobile,
    required this.isTablet,
    required this.me,
    required this.search,
    required this.searchFocus,
    required this.bell,
    required this.profile,
    this.onMenu,
    this.showSearch = true,
  });

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final greeting = '${greetingFor(DateTime.now())}, ${me.firstName}';
    final hPad = isMobile ? 12.0 : 24.0;

    final titleBlock = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(greeting, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: isMobile ? 15 : 18, fontWeight: FontWeight.w700, color: t.textPri, letterSpacing: -0.3)),
          if (!isMobile)
            Text("Here's your workspace", style: TextStyle(fontSize: 12.5, color: t.textMuted)),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(color: t.bgCard.withOpacity(isDark ? 0.92 : 0.96), border: Border(bottom: BorderSide(color: t.border))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 68,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Row(
                children: [
                  if (onMenu != null) ...[
                    IconButton(
                      tooltip: 'Open menu',
                      onPressed: onMenu,
                      icon: Icon(Icons.menu_rounded, color: t.textSec),
                    ),
                    const SizedBox(width: 2),
                  ],
                  titleBlock,
                  if (!isMobile && showSearch) ...[
                    SizedBox(width: isTablet ? 200 : 300, child: _SearchField(theme: t, controller: search, focus: searchFocus)),
                    const SizedBox(width: 14),
                  ],
                  bell,
                  const SizedBox(width: 10),
                  _ThemeSwitch(isDark: isDark, theme: t),
                  const SizedBox(width: 10),
                  profile,
                ],
              ),
            ),
          ),
          if (isMobile && showSearch)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: _SearchField(theme: t, controller: search, focus: searchFocus),
            ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  final AppTheme theme;
  final TextEditingController controller;
  final FocusNode focus;
  const _SearchField({required this.theme, required this.controller, required this.focus});
  @override
  Widget build(BuildContext context) {
    final t = theme;
    return SizedBox(
      height: 40,
      child: TextField(
        controller: controller,
        focusNode: focus,
        textInputAction: TextInputAction.search,
        style: TextStyle(fontSize: 13.5, color: t.textPri),
        cursorColor: AppTheme.accent1,
        decoration: InputDecoration(
          hintText: 'Search applications…',
          hintStyle: TextStyle(fontSize: 13.5, color: t.textMuted),
          prefixIcon: Icon(Icons.search_rounded, size: 19, color: t.textMuted),
          suffixIcon: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, v, __) => v.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: 'Clear search',
                    splashRadius: 16,
                    icon: Icon(Icons.close_rounded, size: 17, color: t.textMuted),
                    onPressed: controller.clear,
                  ),
          ),
          filled: true,
          fillColor: t.bgSurface,
          contentPadding: EdgeInsets.zero,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppTheme.accent1.withOpacity(0.7), width: 1.4)),
        ),
      ),
    );
  }
}

class _ThemeSwitch extends StatelessWidget {
  final bool isDark;
  final AppTheme theme;
  const _ThemeSwitch({required this.isDark, required this.theme});
  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Tooltip(
      message: isDark ? 'Switch to light theme' : 'Switch to dark theme',
      child: Semantics(
        button: true,
        label: 'Toggle theme',
        child: InkWell(
          onTap: () => themeNotifier.value = isDark ? ThemeMode.light : ThemeMode.dark,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: t.bgCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: t.border)),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (c, a) => RotationTransition(turns: Tween(begin: 0.75, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
              child: Icon(isDark ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded, key: ValueKey(isDark), size: 19, color: isDark ? const Color(0xFFFBBF24) : AppTheme.accent1),
            ),
          ),
        ),
      ),
    );
  }
}
