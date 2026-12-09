// Application catalogue (presentation metadata only). Which apps a user sees is
// decided from the access list returned by the backend — see visibleApps().
import 'package:flutter/material.dart';

enum AppType {
  survey,
  bugReports,
  plasmaPhase2,
  hiring,
  travel,
  emailContacts,
  padeye,
  developerDocs,
  visitingCard,
}

class DashPalette {
  final List<Color> gradient;
  final Color glow;
  final Color badgeBg;
  final Color badgeText;
  const DashPalette({
    required this.gradient,
    required this.glow,
    required this.badgeBg,
    required this.badgeText,
  });
  Color get accent => gradient[0];
}

class DashApp {
  final String appKey, title, subtitle, badge;
  final IconData icon;
  final AppType type;
  final DashPalette palette;
  const DashApp({
    required this.appKey,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.icon,
    required this.type,
    required this.palette,
  });
}

const kDashApps = <DashApp>[
  DashApp(
    appKey: 'bugreports',
    title: 'Bug Reports',
    subtitle: 'Issue Tracking',
    badge: 'SUPPORT',
    icon: Icons.bug_report_rounded,
    type: AppType.bugReports,
    palette: DashPalette(
      gradient: [Color(0xFFEF4444), Color(0xFFF97316)],
      glow: Color(0x44EF4444),
      badgeBg: Color(0xFF2D0A0A),
      badgeText: Color(0xFFF97316),
    ),
  ),
  DashApp(
    appKey: 'hiring',
    title: 'Hiring App',
    subtitle: 'Recruitment & HR',
    badge: 'HR',
    icon: Icons.work_rounded,
    type: AppType.hiring,
    palette: DashPalette(
      gradient: [Color(0xFF0EA5E9), Color(0xFF38BDF8)],
      glow: Color(0x440EA5E9),
      badgeBg: Color(0xFF0C2D40),
      badgeText: Color(0xFF38BDF8),
    ),
  ),
  DashApp(
    appKey: 'travel',
    title: 'Travel App',
    subtitle: 'Logistics & Booking',
    badge: 'TRAVEL',
    icon: Icons.flight_rounded,
    type: AppType.travel,
    palette: DashPalette(
      gradient: [Color(0xFF10B981), Color(0xFF34D399)],
      glow: Color(0x4410B981),
      badgeBg: Color(0xFF0C2D22),
      badgeText: Color(0xFF34D399),
    ),
  ),
  DashApp(
    appKey: 'emailcontacts',
    title: 'Email Extraction',
    subtitle: 'Contact Management',
    badge: 'CONTACTS',
    icon: Icons.mark_email_read_rounded,
    type: AppType.emailContacts,
    palette: DashPalette(
      gradient: [Color(0xFFF59E0B), Color(0xFFFBBF24)],
      glow: Color(0x44F59E0B),
      badgeBg: Color(0xFF2D200A),
      badgeText: Color(0xFFFBBF24),
    ),
  ),
  DashApp(
    appKey: 'padeye',
    title: 'Calculations',
    subtitle: 'Analysis & Engineering',
    badge: 'TOOLS',
    icon: Icons.calculate_rounded,
    type: AppType.padeye,
    palette: DashPalette(
      gradient: [Color(0xFFEC4899), Color(0xFFF472B6)],
      glow: Color(0x44EC4899),
      badgeBg: Color(0xFF2D0A20),
      badgeText: Color(0xFFF472B6),
    ),
  ),
  DashApp(
    appKey: 'developerdocs',
    title: 'Developer Docs',
    subtitle: 'API Reference',
    badge: 'DOCS',
    icon: Icons.description_rounded,
    type: AppType.developerDocs,
    palette: DashPalette(
      gradient: [Color(0xFF7C6EF7), Color(0xFFB8AFFF)],
      glow: Color(0x447C6EF7),
      badgeBg: Color(0xFF1A1530),
      badgeText: Color(0xFFB8AFFF),
    ),
  ),
  DashApp(
    appKey: 'visitingcard',
    title: 'VisitingCard',
    subtitle: 'Digital Visiting Card',
    badge: 'VCARD',
    icon: Icons.badge_rounded,
    type: AppType.visitingCard,
    palette: DashPalette(
      gradient: [Color(0xFF14B8A6), Color(0xFF2DD4BF)],
      glow: Color(0x4414B8A6),
      badgeBg: Color(0xFF0F2E2A),
      badgeText: Color(0xFF5EEAD4),
    ),
  ),
  DashApp(
    appKey: 'plasma_phase2',
    title: 'Plasma',
    subtitle: 'Calendar & Planning',
    badge: 'PLASMA',
    icon: Icons.calendar_month_rounded,
    type: AppType.plasmaPhase2,
    palette: DashPalette(
      gradient: [Color(0xFF16A34A), Color(0xFF22C55E)],
      glow: Color(0x4416A34A),
      badgeBg: Color(0xFF0C2D16),
      badgeText: Color(0xFF22C55E),
    ),
  ),
];

/// Same rule the dashboard has always used: admins (as decided by the access
/// token / backend) see every app; everyone else sees Bug Reports plus the apps
/// the backend lists in their access. Nothing here grants access by itself —
/// each app re-checks the caller on its own side.
List<DashApp> visibleApps({
  required bool isAdmin,
  required Iterable<String> enabledApps,
}) {
  if (isAdmin) return List<DashApp>.from(kDashApps);
  final enabled = enabledApps.map((a) => a.trim().toLowerCase()).toSet();
  return kDashApps
      .where((a) => a.appKey == 'bugreports' || enabled.contains(a.appKey))
      .toList();
}

/// Apps a user can still request (shown only to non-admins).
const kRequestableAppKeys = [
  'hiring',
  'travel',
  'plasma_phase2',
  'padeye',
  'emailcontacts',
  'developerdocs',
  'visitingcard',
];

const kAppLabels = {
  'hiring': 'Hiring App',
  'travel': 'Travel App',
  'plasma_phase2': 'Plasma',
  'padeye': 'Calculations',
  'emailcontacts': 'Email Extraction',
  'developerdocs': 'Developer Docs',
  'visitingcard': 'VisitingCard',
};
