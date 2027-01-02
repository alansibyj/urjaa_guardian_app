import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'emergency_contacts_page.dart';
import 'models.dart';
import 'providers.dart';
import 'safe_route_page.dart';

part 'login_page.dart';

// Pass at build/run time: --dart-define=GEOAPIFY_API_KEY=your_key
const _kGeoapifyApiKey = String.fromEnvironment('GEOAPIFY_API_KEY');

void main() {
  runApp(const ProviderScope(child: UrjaaApp()));
}

// ─────────────────────────────────────────────────────────────────────────────
// Typography & Color System (Light + Dark Parity with Sculpted Surfaces)
// ─────────────────────────────────────────────────────────────────────────────

const _kFontFamily = 'Plus Jakarta Sans';
const _kFontFallback = <String>[
  'Segoe UI Variable Text',
  'Segoe UI Variable',
  'Segoe UI',
  'Helvetica Neue',
  'Arial',
  'sans-serif',
];
const _kTabular = <FontFeature>[FontFeature.tabularFigures()];

TextStyle _ts({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
  bool tabular = false,
}) {
  return TextStyle(
    fontFamily: _kFontFamily,
    fontFamilyFallback: _kFontFallback,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    fontFeatures: tabular ? _kTabular : null,
  );
}

class _Pal {
  final bool isDark;
  final Color canvas;
  final Color surface;
  final Color panel;
  final Color panelTop;
  final Color panelBottom;
  final Color divider;
  final Color cardHighlight;
  final Color shadowColor;
  final Color ink;
  final Color inkMuted;
  final Color inkFaint;
  final Color accent;
  final Color accentSoft;
  final Color sage;
  final Color sageSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;
  final Color heroTop;
  final Color heroBottom;
  final Color heroSheen;
  final Color heroInk;
  final Color heroMuted;
  final Color heroDivider;

  const _Pal({
    required this.isDark,
    required this.canvas,
    required this.surface,
    required this.panel,
    required this.panelTop,
    required this.panelBottom,
    required this.divider,
    required this.cardHighlight,
    required this.shadowColor,
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.accent,
    required this.accentSoft,
    required this.sage,
    required this.sageSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.heroTop,
    required this.heroBottom,
    required this.heroSheen,
    required this.heroInk,
    required this.heroMuted,
    required this.heroDivider,
  });

  static const light = _Pal(
    isDark: false,
    canvas: Color(0xFFF3F5F8),
    surface: Color(0xFFEBEFF4),
    panel: Color(0xFFFFFFFF),
    panelTop: Color(0xFFFFFFFF),
    panelBottom: Color(0xFFF9FAFC),
    divider: Color(0xFFE3E7EE),
    cardHighlight: Color(0xFFFFFFFF),
    shadowColor: Color(0xFF151C26),
    ink: Color(0xFF151C26),
    inkMuted: Color(0xFF606C7D),
    inkFaint: Color(0xFF8C96A5),
    accent: Color(0xFFB94524),
    accentSoft: Color(0xFFF7E9E3),
    sage: Color(0xFF287856),
    sageSoft: Color(0xFFE3F1EA),
    warning: Color(0xFFB37015),
    warningSoft: Color(0xFFFBF1DF),
    danger: Color(0xFFB82924),
    dangerSoft: Color(0xFFFBE6E5),
    heroTop: Color(0xFF1A202A),
    heroBottom: Color(0xFF2B323E),
    heroSheen: Color(0x38DF6440),
    heroInk: Color(0xFFF7F8FA),
    heroMuted: Color(0xFFA2ACB9),
    heroDivider: Color(0x28FFFFFF),
  );

  static const dark = _Pal(
    isDark: true,
    canvas: Color(0xFF0E1218),
    surface: Color(0xFF19202B),
    panel: Color(0xFF151B24),
    panelTop: Color(0xFF19212C),
    panelBottom: Color(0xFF121720),
    divider: Color(0xFF232B38),
    cardHighlight: Color(0x1CFFFFFF),
    shadowColor: Color(0xFF000000),
    ink: Color(0xFFF2F4F7),
    inkMuted: Color(0xFF8C96A5),
    inkFaint: Color(0xFF636E7F),
    accent: Color(0xFFDF6440),
    accentSoft: Color(0xFF2E1E19),
    sage: Color(0xFF4CA47E),
    sageSoft: Color(0xFF152820),
    warning: Color(0xFFE0A03E),
    warningSoft: Color(0xFF2C2316),
    danger: Color(0xFFE85A52),
    dangerSoft: Color(0xFF2E1818),
    heroTop: Color(0xFF19212C),
    heroBottom: Color(0xFF262023),
    heroSheen: Color(0x36DF6440),
    heroInk: Color(0xFFF2F4F7),
    heroMuted: Color(0xFF9AA4B2),
    heroDivider: Color(0x24FFFFFF),
  );

  static _Pal of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

const _kMotionWeights = <String, double>{
  'idle': 0.0,
  'walking': 0.02,
  'brisk': 0.08,
  'running': 0.10,
  'rapid_shake': 0.18,
  'defensive_swing': 0.20,
  'impact': 0.20,
};

// ─────────────────────────────────────────────────────────────────────────────
// Theme Mode & Rolling 60-Sample Telemetry History Providers
// ─────────────────────────────────────────────────────────────────────────────

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.light;

  void setMode(ThemeMode mode) => state = mode;

  void toggle() {
    state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class TelemetrySample {
  final DateTime at;
  final double fusionScore;
  final double? heartRate;
  final double? gsrRaw;
  final double? stressPct;
  final double? audioPct;

  const TelemetrySample({
    required this.at,
    required this.fusionScore,
    this.heartRate,
    this.gsrRaw,
    this.stressPct,
    this.audioPct,
  });
}

class TelemetryHistoryState {
  final List<TelemetrySample> samples;
  final AppMode? mode;

  const TelemetryHistoryState({
    this.samples = const [],
    this.mode,
  });
}

class TelemetryHistoryNotifier extends Notifier<TelemetryHistoryState> {
  static const int _maxSamples = 60;

  @override
  TelemetryHistoryState build() => const TelemetryHistoryState();

  void record(TelemetryPacket packet) {
    final prev = state;
    final next = prev.mode == packet.mode
        ? List<TelemetrySample>.from(prev.samples)
        : <TelemetrySample>[];

    next.add(
      TelemetrySample(
        at: DateTime.tryParse(packet.timestampIso)?.toLocal() ?? DateTime.now(),
        fusionScore: packet.fusionScore.clamp(0.0, 1.0),
        heartRate:
            packet.leftWatch.connected ? packet.leftWatch.heartRateBpm : null,
        gsrRaw: packet.leftWatch.connected
            ? packet.leftWatch.gsrRaw?.toDouble()
            : null,
        stressPct: packet.leftWatch.connected &&
                packet.leftWatch.stressScore != null
            ? (packet.leftWatch.stressScore! * 100.0).clamp(0.0, 100.0)
            : null,
        audioPct: packet.pendant.online && packet.pendant.audio.confidence != null
            ? (packet.pendant.audio.confidence! * 100.0).clamp(0.0, 100.0)
            : null,
      ),
    );

    if (next.length > _maxSamples) {
      next.removeRange(0, next.length - _maxSamples);
    }

    state = TelemetryHistoryState(
      samples: List.unmodifiable(next),
      mode: packet.mode,
    );
  }
}

final telemetryHistoryProvider =
    NotifierProvider<TelemetryHistoryNotifier, TelemetryHistoryState>(
  TelemetryHistoryNotifier.new,
);

// ─────────────────────────────────────────────────────────────────────────────
// Root App & Theme Builder
// ─────────────────────────────────────────────────────────────────────────────

class UrjaaApp extends ConsumerWidget {
  const UrjaaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      title: 'URJAA',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(_Pal.light),
      darkTheme: _buildTheme(_Pal.dark),
      themeMode: themeMode,
      themeAnimationDuration: const Duration(milliseconds: 300),
      themeAnimationCurve: Curves.easeOutCubic,
      home: const AuthGate(),
    );
  }
}

ThemeData _buildTheme(_Pal p) {
  final scheme = ColorScheme.fromSeed(
    seedColor: p.accent,
    brightness: p.isDark ? Brightness.dark : Brightness.light,
    surface: p.canvas,
  ).copyWith(
    primary: p.accent,
    onPrimary: Colors.white,
    secondary: p.sage,
    onSecondary: Colors.white,
    surface: p.panel,
    onSurface: p.ink,
    outline: p.divider,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: p.isDark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.canvas,
    fontFamily: _kFontFamily,
    fontFamilyFallback: _kFontFallback,
    splashColor: Colors.transparent,
    highlightColor: Colors.transparent,
    dividerTheme: DividerThemeData(color: p.divider, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(
      backgroundColor:
          p.isDark ? const Color(0xFF1F2733) : const Color(0xFF1C222C),
      contentTextStyle: _ts(size: 13, color: Colors.white),
      behavior: SnackBarBehavior.floating,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      isDense: true,
      labelStyle: _ts(size: 12.5, color: p.inkMuted),
      hintStyle: _ts(size: 13, color: p.inkFaint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.divider.withValues(alpha: 0.7)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.divider.withValues(alpha: 0.7)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.accent, width: 1.5),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: 0.22),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Responsive Navigation Shell (Phone Bottom Bar + Desktop Minimal Sidebar)
// ─────────────────────────────────────────────────────────────────────────────

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _selected = 0; // 0: Home, 1: Nodes, 2: Telemetry, 3: Settings, 4: Alerts (desktop)
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  void _selectTab(int idx) {
    if (idx == 4) ref.invalidate(eventsProvider);
    setState(() => _selected = idx);
  }

  void _openAlerts(bool isWide) {
    ref.invalidate(eventsProvider);
    if (isWide) {
      setState(() => _selected = 4);
      return;
    }
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => const AlertsPage(embedded: false),
        transitionsBuilder: (context, anim, _, child) {
          final disable = MediaQuery.disableAnimationsOf(context);
          if (disable) return child;
          final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.06, 0),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<TelemetryState>(telemetryProvider, (prev, next) {
      final p = next.packet;
      if (p != null && next.lastReceived != prev?.lastReceived) {
        ref.read(telemetryHistoryProvider.notifier).record(p);
      }
    });

    final p = _Pal.of(context);
    final telemetry = ref.watch(telemetryProvider);
    final url = ref.watch(backendUrlProvider);
    final packet = telemetry.packet;
    final disableAnim = MediaQuery.disableAnimationsOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 920;
        final activeBottomIdx = _selected > 3 ? 0 : _selected;

        final activePage = switch (_selected) {
          1 => NodesPage(now: _now, onBack: () => _selectTab(0)),
          2 => TelemetryPage(
              onBack: () => _selectTab(0),
              onOpenAlerts: () => _openAlerts(isWide),
            ),
          3 => SettingsPage(onOpenAlerts: () => _openAlerts(isWide)),
          4 => const AlertsPage(embedded: true),
          _ => HomePage(
              now: _now,
              isWide: isWide,
              onOpenNodes: () => _selectTab(1),
              onOpenTelemetry: () => _selectTab(2),
              onOpenAlerts: () => _openAlerts(isWide),
            ),
        };

        final mainColumn = Column(
          children: [
            if (!telemetry.wsConnected)
              _InlineNoticeStrip(
                bg: p.warningSoft,
                fg: p.warning,
                icon: Icons.wifi_off_rounded,
                text: telemetry.error ?? 'Connecting to $url...',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(telemetryProvider),
              ),
            if (packet != null && packet.systemState == 'alert')
              _InlineNoticeStrip(
                bg: p.danger,
                fg: Colors.white,
                icon: Icons.warning_amber_rounded,
                text: packet.demoMode
                    ? 'Simulated alert active — check Alerts log'
                    : 'Alert active — immediate check-in recommended',
                actionLabel: 'View',
                onAction: () => _openAlerts(isWide),
              ),
            Expanded(
              child: AnimatedSwitcher(
                duration: disableAnim
                    ? Duration.zero
                    : const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) {
                  if (disableAnim) return child;
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.022),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey(_selected),
                  child: activePage,
                ),
              ),
            ),
          ],
        );

        return Scaffold(
          backgroundColor: p.canvas,
          body: SafeArea(
            child: isWide
                ? Row(
                    children: [
                      _DesktopSidebar(
                        selected: _selected,
                        packet: packet,
                        wsConnected: telemetry.wsConnected,
                        onSelect: (idx) {
                          if (idx == 4) {
                            _openAlerts(true);
                          } else {
                            _selectTab(idx);
                          }
                        },
                      ),
                      Expanded(child: mainColumn),
                    ],
                  )
                : mainColumn,
          ),
          bottomNavigationBar: isWide
              ? null
              : _MobileBottomBar(
                  selectedIndex: activeBottomIdx,
                  onSelect: _selectTab,
                ),
        );
      },
    );
  }
}

class _DesktopSidebar extends ConsumerWidget {
  final int selected;
  final TelemetryPacket? packet;
  final bool wsConnected;
  final ValueChanged<int> onSelect;

  const _DesktopSidebar({
    required this.selected,
    required this.packet,
    required this.wsConnected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _Pal.of(context);
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final onlineCount = packet == null
        ? 0
        : (packet!.pendant.online ? 1 : 0) +
            (packet!.leftWatch.connected ? 1 : 0) +
            (packet!.rightBand.connected ? 1 : 0);

    const items = <(int, String, IconData, IconData)>[
      (0, 'Home', Icons.home_outlined, Icons.home_rounded),
      (1, 'Nodes', Icons.hub_outlined, Icons.hub_rounded),
      (2, 'Telemetry', Icons.bar_chart_rounded, Icons.bar_chart_rounded),
      (4, 'Alerts', Icons.notifications_none_rounded, Icons.notifications_rounded),
      (3, 'Settings', Icons.settings_outlined, Icons.settings_rounded),
    ];

    return Container(
      width: 242,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.panelTop, p.panelBottom],
        ),
        border: Border(right: BorderSide(color: p.divider, width: 1)),
        boxShadow: [
          BoxShadow(
            color: p.shadowColor.withValues(alpha: p.isDark ? 0.30 : 0.04),
            blurRadius: 24,
            offset: const Offset(4, 0),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                _BrandAvatar(size: 40, palette: p),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'URJAA',
                        style: _ts(
                          size: 16,
                          weight: FontWeight.w800,
                          color: p.ink,
                          letterSpacing: 0.4,
                        ),
                      ),
                      Text(
                        'Guardian Console',
                        style: _ts(size: 11.5, color: p.inkMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          for (final item in items) ...[
            _SidebarNavRow(
              label: item.$2,
              icon: selected == item.$1 ? item.$4 : item.$3,
              selected: selected == item.$1,
              onTap: () => onSelect(item.$1),
            ),
            const SizedBox(height: 5),
          ],
          const SizedBox(height: 10),
          Divider(color: p.divider.withValues(alpha: 0.75)),
          const SizedBox(height: 10),
          _SidebarNavRow(
            label: 'Safe Route',
            icon: Icons.alt_route_rounded,
            selected: false,
            onTap: () => _openSafeRoute(context, ref),
          ),
          const SizedBox(height: 5),
          _SidebarNavRow(
            label: 'Contacts',
            icon: Icons.people_outline_rounded,
            selected: false,
            onTap: () => _openEmergencyContacts(context, ref),
          ),
          const Spacer(),
          _TapScale(
            borderRadius: BorderRadius.circular(13),
            hoverLift: true,
            rippleColor: p.accent,
            onTap: () => ref.read(themeModeProvider.notifier).toggle(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [p.surface, p.panelBottom],
                ),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: p.divider.withValues(alpha: 0.85)),
              ),
              child: Row(
                children: [
                  Icon(
                    isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                    size: 17,
                    color: p.ink,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isDark ? 'Light mode' : 'Dark mode',
                      style: _ts(
                        size: 13,
                        weight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          _TapScale(
            borderRadius: BorderRadius.circular(13),
            rippleColor: p.accent,
            onTap: () => ref.read(authProvider.notifier).signOut(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: p.surface.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: p.divider.withValues(alpha: 0.85)),
              ),
              child: Row(
                children: [
                  Icon(Icons.logout_rounded, size: 17, color: p.inkMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ref.watch(authProvider).isDemoPreview
                          ? 'Exit preview'
                          : 'Sign out',
                      style: _ts(
                        size: 13,
                        weight: FontWeight.w600,
                        color: p.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                _PulseDot(
                  color: wsConnected
                      ? (packet?.demoMode == true ? p.accent : p.sage)
                      : p.warning,
                  animate: wsConnected,
                  size: 7,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    wsConnected
                        ? (packet?.demoMode == true
                            ? 'Demo · $onlineCount/3 online'
                            : 'Live · $onlineCount/3 online')
                        : 'Reconnecting...',
                    style: _ts(size: 12, color: p.inkMuted, tabular: true),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarNavRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SidebarNavRow({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return _TapScale(
      borderRadius: BorderRadius.circular(13),
      pressedScale: 0.965,
      rippleColor: p.accent,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    p.accentSoft,
                    p.accentSoft.withValues(alpha: p.isDark ? 0.55 : 0.45),
                  ],
                )
              : null,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected
                ? p.accent.withValues(alpha: p.isDark ? 0.25 : 0.16)
                : Colors.transparent,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: p.accent.withValues(alpha: p.isDark ? 0.14 : 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 3,
              height: selected ? 16 : 0,
              margin: EdgeInsets.only(right: selected ? 9 : 0),
              decoration: BoxDecoration(
                color: p.accent,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Icon(
              icon,
              size: 19,
              color: selected ? p.accent : p.inkMuted,
            ),
            const SizedBox(width: 11),
            Text(
              label,
              style: _ts(
                size: 13.5,
                weight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? p.accent : p.inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileBottomBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _MobileBottomBar({
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    const items = <(String, IconData, IconData)>[
      ('Home', Icons.home_outlined, Icons.home_rounded),
      ('Nodes', Icons.hub_outlined, Icons.hub_rounded),
      ('Telemetry', Icons.bar_chart_rounded, Icons.bar_chart_rounded),
      ('Settings', Icons.settings_outlined, Icons.settings_rounded),
    ];

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.panelTop, p.panelBottom],
        ),
        border: Border(top: BorderSide(color: p.divider, width: 1)),
        boxShadow: [
          BoxShadow(
            color: p.shadowColor.withValues(alpha: p.isDark ? 0.38 : 0.06),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              for (int i = 0; i < items.length; i++)
                Expanded(
                  child: _TapScale(
                    borderRadius: BorderRadius.circular(14),
                    pressedScale: 0.90,
                    rippleColor: p.accent,
                    onTap: () => onSelect(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: i == selectedIndex
                                  ? p.accentSoft
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: AnimatedScale(
                              scale: i == selectedIndex ? 1.08 : 1.0,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutBack,
                              child: Icon(
                                i == selectedIndex ? items[i].$3 : items[i].$2,
                                size: 20,
                                color:
                                    i == selectedIndex ? p.accent : p.inkMuted,
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            items[i].$1,
                            style: _ts(
                              size: 11,
                              weight: i == selectedIndex
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == selectedIndex ? p.accent : p.inkMuted,
                            ),
                          ),
                        ],
                      ),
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

class _InlineNoticeStrip extends StatelessWidget {
  final Color bg;
  final Color fg;
  final IconData icon;
  final String text;
  final String actionLabel;
  final VoidCallback onAction;

  const _InlineNoticeStrip({
    required this.bg,
    required this.fg,
    required this.icon,
    required this.text,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
      child: Row(
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: _ts(size: 12.5, weight: FontWeight.w600, color: fg),
            ),
          ),
          _TapScale(
            borderRadius: BorderRadius.circular(8),
            rippleColor: fg,
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Text(
                actionLabel,
                style: _ts(size: 12.5, weight: FontWeight.w700, color: fg),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Screen 1: Home (Parent-First View — Sculpted Cards + Ambient Light Bleed)
// ─────────────────────────────────────────────────────────────────────────────

class HomePage extends ConsumerWidget {
  final DateTime now;
  final bool isWide;
  final VoidCallback onOpenNodes;
  final VoidCallback onOpenTelemetry;
  final VoidCallback onOpenAlerts;

  const HomePage({
    super.key,
    required this.now,
    required this.isWide,
    required this.onOpenNodes,
    required this.onOpenTelemetry,
    required this.onOpenAlerts,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _Pal.of(context);
    final telemetry = ref.watch(telemetryProvider);
    final history = ref.watch(telemetryHistoryProvider).samples;
    final packet = telemetry.packet;
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final settings = ref.watch(settingsProvider).asData?.value;
    final alertThresh = settings?.alertThreshold ?? 0.70;
    final hrElev = settings?.hrElevatedBpm ?? 100.0;
    final hrAlert = settings?.hrAlertBpm ?? 120.0;

    final left = packet?.leftWatch;
    final right = packet?.rightBand;
    final pendant = packet?.pendant;

    final hrVal = left?.connected == true ? left?.heartRateBpm : null;
    final hrColor = hrVal == null
        ? p.inkMuted
        : hrVal >= hrAlert
            ? p.danger
            : hrVal >= hrElev
                ? p.warning
                : p.ink;
    final hrSubtitle = hrVal == null
        ? 'Offline'
        : hrVal >= hrAlert
            ? 'High · ${_humanMotion(left?.motionFlag)}'
            : hrVal >= hrElev
                ? 'Elevated · ${_humanMotion(left?.motionFlag)}'
                : 'Normal · ${_humanMotion(left?.motionFlag)}';

    final headerRow = Row(
      children: [
        _BrandAvatar(size: 42, palette: p),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      'URJAA Guardian',
                      overflow: TextOverflow.ellipsis,
                      style: _ts(size: 12, color: p.inkMuted),
                    ),
                  ),
                  if (packet?.demoMode == true) ...[
                    const SizedBox(width: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7.5, vertical: 2),
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: p.accent.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Text(
                        'Demo',
                        style: _ts(
                          size: 10,
                          weight: FontWeight.w700,
                          color: p.accent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 1),
              Text(
                'URJAA-UNIT-01',
                style: _ts(
                  size: 17,
                  weight: FontWeight.w700,
                  color: p.ink,
                  letterSpacing: -0.25,
                ),
              ),
            ],
          ),
        ),
        if (!isWide) ...[
          _CircleIconButton(
            icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
            onTap: () => ref.read(themeModeProvider.notifier).toggle(),
          ),
          const SizedBox(width: 8),
        ],
        _CircleIconButton(
          icon: Icons.notifications_none_rounded,
          tooltip: 'Alerts',
          showDot: packet?.systemState == 'alert',
          dotColor: p.danger,
          onTap: onOpenAlerts,
        ),
      ],
    );

    final heroCard = _HeroStatusCard(
      packet: packet,
      lastReceived: telemetry.lastReceived,
      now: now,
      onTap: onOpenTelemetry,
    );

    final quickActions = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _QuickActionCircle(
          icon: Icons.alt_route_rounded,
          label: 'Safe Route',
          accent: p.accent,
          onTap: () => _openSafeRoute(context, ref),
        ),
        _QuickActionCircle(
          icon: Icons.call_outlined,
          label: 'Call',
          accent: p.sage,
          onTap: () => _showCallSheet(context),
        ),
        _QuickActionCircle(
          icon: Icons.people_outline_rounded,
          label: 'Contacts',
          accent: p.accent,
          onTap: () => _openEmergencyContacts(context, ref),
        ),
        _QuickActionCircle(
          icon: Icons.notifications_none_rounded,
          label: 'Alerts',
          accent: packet?.systemState == 'alert' ? p.danger : p.warning,
          onTap: onOpenAlerts,
        ),
      ],
    );

    final devicesSection = _SurfaceCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      bleedColor: p.sage,
      bleedIntensity: 0.55,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Connected Devices',
                style: _ts(
                  size: 15.5,
                  weight: FontWeight.w700,
                  color: p.ink,
                  letterSpacing: -0.2,
                ),
              ),
              const Spacer(),
              _TapScale(
                borderRadius: BorderRadius.circular(8),
                rippleColor: p.accent,
                onTap: onOpenNodes,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    'See All',
                    style: _ts(
                      size: 12.5,
                      weight: FontWeight.w600,
                      color: p.accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _BorderlessRow(
            icon: Icons.memory_outlined,
            iconColor: pendant?.online == true ? p.sage : p.inkMuted,
            iconBg: pendant?.online == true ? p.sageSoft : p.surface,
            title: 'Safety Pendant',
            subtitle: pendant?.online == true
                ? 'GPS & Audio · Online'
                : 'GPS & Audio · Offline',
            trailing: pendant?.online == true && pendant?.batteryPct != null
                ? '${pendant!.batteryPct}%'
                : '—',
            trailingColor: pendant?.online == true ? p.sage : p.inkMuted,
            onTap: onOpenNodes,
          ),
          const SizedBox(height: 4),
          _BorderlessRow(
            icon: Icons.watch_outlined,
            iconColor: left?.connected == true ? p.sage : p.inkMuted,
            iconBg: left?.connected == true ? p.sageSoft : p.surface,
            title: 'Smartwatch',
            subtitle: left?.connected == true
                ? 'Pulse & Stress · Online'
                : 'Pulse & Stress · Offline',
            trailing: left?.connected == true && left?.batteryPct != null
                ? '${left!.batteryPct}%'
                : '—',
            trailingColor: left?.connected == true ? p.sage : p.inkMuted,
            onTap: onOpenNodes,
          ),
          const SizedBox(height: 4),
          _BorderlessRow(
            icon: Icons.security_outlined,
            iconColor: right?.connected == true
                ? (right!.cutoffSwitchOn ? p.warning : p.sage)
                : p.inkMuted,
            iconBg: right?.connected == true
                ? (right!.cutoffSwitchOn ? p.warningSoft : p.sageSoft)
                : p.surface,
            title: 'Safety Band',
            subtitle: right?.connected == true
                ? (right!.cutoffSwitchOn
                    ? 'Motion · Switch ON'
                    : 'Motion · Switch Safe')
                : 'Motion · Offline',
            trailing: right?.connected == true && right?.batteryPct != null
                ? '${right!.batteryPct}%'
                : '—',
            trailingColor: right?.connected == true ? p.sage : p.inkMuted,
            onTap: onOpenNodes,
          ),
          const SizedBox(height: 4),
          _BorderlessRow(
            icon: Icons.favorite_border_rounded,
            iconColor: hrVal == null
                ? p.inkMuted
                : hrVal >= hrAlert
                    ? p.danger
                    : p.accent,
            iconBg: hrVal == null
                ? p.surface
                : hrVal >= hrAlert
                    ? p.dangerSoft
                    : p.accentSoft,
            title: 'Heart Rate',
            subtitle: hrSubtitle,
            trailing: hrVal == null ? '—' : '${hrVal.toStringAsFixed(0)} BPM',
            trailingColor: hrColor,
            onTap: onOpenTelemetry,
          ),
        ],
      ),
    );

    if (!isWide) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StaggerIn(order: 0, child: headerRow),
                const SizedBox(height: 22),
                _StaggerIn(order: 1, child: heroCard),
                const SizedBox(height: 22),
                _StaggerIn(order: 2, child: quickActions),
                const SizedBox(height: 24),
                _StaggerIn(
                  order: 3,
                  child: _LocationTelemetryCard(
                    packet: packet,
                    onOpenSafeRoute: () => _openSafeRoute(context, ref),
                  ),
                ),
                const SizedBox(height: 20),
                _StaggerIn(order: 4, child: devicesSection),
              ],
            ),
          ),
        ),
      );
    }

    final riskColor = packet == null
        ? p.inkMuted
        : switch (packet.systemState) {
            'alert' => p.danger,
            'elevated' => p.warning,
            _ => p.sage,
          };

    final rightColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StaggerIn(
          order: 2,
          child: _SurfaceCard(
            onTap: onOpenTelemetry,
            bleedColor: riskColor,
            bleedIntensity: packet?.systemState == 'alert' ? 1.2 : 0.85,
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Recent Trend',
                      style: _ts(
                        size: 15.5,
                        weight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Text(
                          'Open Telemetry',
                          style: _ts(
                            size: 12.5,
                            weight: FontWeight.w600,
                            color: p.accent,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 14,
                          color: p.accent,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  packet == null
                      ? 'Waiting for backend stream'
                      : packet.dataHealth == 'waiting_for_sensors'
                          ? 'Listening for connected devices'
                          : '60-second safety trend',
                  style: _ts(size: 12.5, color: p.inkMuted),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 165,
                  child: CustomPaint(
                    painter: _SmoothSplinePainter(
                      values: history.map((s) => s.fusionScore).toList(),
                      minY: 0.0,
                      maxY: 1.0,
                      color: riskColor,
                      thresholdY: alertThresh,
                      thresholdLabel: alertThresh.toStringAsFixed(2),
                      labelColor: p.inkFaint,
                      dashColor: p.divider,
                      ringColor: p.panel,
                      emptyText: 'No live readings yet',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final lbl in const ['-60s', '-45s', '-30s', '-15s'])
                      Text(
                        lbl,
                        style: _ts(size: 11, color: p.inkFaint, tabular: true),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            p.accent,
                            Color.lerp(p.accent, p.heroBottom, 0.2)!,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: [
                          BoxShadow(
                            color: p.accent.withValues(alpha: 0.30),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        'Now',
                        style: _ts(
                          size: 11,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        _StaggerIn(
          order: 3,
          child: _LocationTelemetryCard(
            packet: packet,
            onOpenSafeRoute: () => _openSafeRoute(context, ref),
          ),
        ),
      ],
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StaggerIn(order: 0, child: headerRow),
              const SizedBox(height: 28),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _StaggerIn(order: 1, child: heroCard),
                        const SizedBox(height: 24),
                        _StaggerIn(order: 2, child: quickActions),
                        const SizedBox(height: 26),
                        _StaggerIn(order: 3, child: devicesSection),
                      ],
                    ),
                  ),
                  const SizedBox(width: 26),
                  Expanded(flex: 5, child: rightColumn),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroStatusCard extends StatelessWidget {
  final TelemetryPacket? packet;
  final DateTime? lastReceived;
  final DateTime now;
  final VoidCallback onTap;

  const _HeroStatusCard({
    required this.packet,
    required this.lastReceived,
    required this.now,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final onlineCount = packet == null
        ? 0
        : (packet!.pendant.online ? 1 : 0) +
            (packet!.leftWatch.connected ? 1 : 0) +
            (packet!.rightBand.connected ? 1 : 0);

    final (title, subtitle, dotColor, animateDot, bottomTint) = switch (packet) {
      null => (
          'Offline',
          'Connecting to backend hub...',
          const Color(0xFF7B8797),
          false,
          const Color(0xFF28303D),
        ),
      final pkt when pkt.systemState == 'alert' => (
          'Alert Active',
          pkt.demoMode
              ? 'Simulated distress condition active'
              : 'Immediate check-in recommended',
          const Color(0xFFF0695F),
          true,
          const Color(0xFF3E2022),
        ),
      final pkt when pkt.systemState == 'elevated' => (
          'Check-in Suggested',
          'Unusual activity or elevated vitals',
          const Color(0xFFF0B44C),
          true,
          const Color(0xFF3A2D1F),
        ),
      final pkt when pkt.dataHealth == 'waiting_for_sensors' => (
          'Waiting for Devices',
          'No devices are reporting right now',
          const Color(0xFF8894A4),
          false,
          const Color(0xFF262E3B),
        ),
      final pkt when pkt.dataHealth == 'partial' => (
          'Partially Connected',
          'Some devices are offline',
          const Color(0xFFF0B44C),
          false,
          const Color(0xFF332D24),
        ),
      _ => (
          'All Safe',
          'No unusual activity detected',
          const Color(0xFF4CA47E),
          false,
          p.heroBottom,
        ),
    };

    String checkInText = '—';
    if (lastReceived != null) {
      final secs = now.difference(lastReceived!).inSeconds;
      checkInText = secs <= 2 ? 'Just now' : '${secs}s ago';
    }

    final locationText = () {
      if (packet == null) return 'Unavailable';
      final g = packet!.pendant.gps;
      if (packet!.pendant.online && g.fix && g.lat != null && g.lng != null) {
        final coords = _formatCoords(packet!.pendant);
        final motion = packet!.leftWatch.connected
            ? _humanMotion(packet!.leftWatch.motionFlag)
            : null;
        return motion == null || motion == '—' ? coords : '$coords · $motion';
      }
      return 'Waiting for GPS fix';
    }();

    final glowColor =
        packet?.systemState == 'alert' || packet?.systemState == 'elevated'
            ? dotColor
            : const Color(0xFFDF6440);

    return _TapScale(
      borderRadius: BorderRadius.circular(24),
      pressedScale: 0.972,
      hoverLift: true,
      rippleColor: Colors.white,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [p.heroTop, bottomTint],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: p.isDark ? 0.09 : 0.12),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: p.isDark ? 0.48 : 0.20),
              blurRadius: 28,
              spreadRadius: -4,
              offset: const Offset(0, 14),
            ),
            BoxShadow(
              color: glowColor.withValues(alpha: p.isDark ? 0.16 : 0.12),
              blurRadius: 26,
              spreadRadius: -10,
              offset: const Offset(0, 18),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(23),
          child: CustomPaint(
            painter: _HeroBackdropPainter(
              primaryBleed: glowColor,
              secondaryBleed: dotColor,
              primaryAlpha: p.isDark ? 0.26 : 0.22,
              secondaryAlpha: 0.11,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        child: Icon(
                          Icons.verified_user_outlined,
                          size: 17,
                          color: p.heroInk.withValues(alpha: 0.85),
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.sensors_rounded,
                        size: 20,
                        color: p.heroMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: dotColor.withValues(alpha: 0.18),
                        ),
                        child: _PulseDot(
                          color: dotColor,
                          animate: animateDot,
                          size: 9,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          title,
                          style: _ts(
                            size: 26,
                            weight: FontWeight.w700,
                            color: p.heroInk,
                            letterSpacing: -0.6,
                            height: 1.08,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: _ts(size: 13, color: p.heroMuted),
                  ),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      Text(
                        'Check-in: $checkInText',
                        style: _ts(
                          size: 12,
                          color: p.heroMuted,
                          tabular: true,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 12,
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                        color: p.heroDivider,
                      ),
                      Flexible(
                        child: Text(
                          'Devices: $onlineCount / 3 online',
                          overflow: TextOverflow.ellipsis,
                          style: _ts(
                            size: 12,
                            color: p.heroMuted,
                            tabular: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Last Location',
                              style: _ts(size: 11, color: p.heroMuted),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              locationText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _ts(
                                size: 13.5,
                                weight: FontWeight.w600,
                                color: p.heroInk,
                                tabular: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 38,
                        height: 24,
                        child: CustomPaint(
                          painter: _InterlockingRingsPainter(
                            leftColor: const Color(0xFFDF6440),
                            rightColor: const Color(0xFF4CA47E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Screen 2: Nodes (Hardware Detail Cards with State-Reactive Light Bleed)
// ─────────────────────────────────────────────────────────────────────────────

class NodesPage extends ConsumerWidget {
  final DateTime now;
  final VoidCallback onBack;

  const NodesPage({
    super.key,
    required this.now,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _Pal.of(context);
    final telemetry = ref.watch(telemetryProvider);
    final packet = telemetry.packet;
    final pendant = packet?.pendant;
    final left = packet?.leftWatch;
    final right = packet?.rightBand;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StaggerIn(
                order: 0,
                child: Row(
                  children: [
                    _CircleIconButton(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Back to Home',
                      onTap: onBack,
                    ),
                    Expanded(
                      child: Text(
                        'Connected Nodes',
                        textAlign: TextAlign.center,
                        style: _ts(
                          size: 16.5,
                          weight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 40),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (packet != null && packet.dataHealth == 'waiting_for_sensors')
                _StaggerIn(
                  order: 1,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.divider),
                    ),
                    child: Text(
                      'Live Mode is waiting for incoming hardware packets. Disconnected devices stay marked Offline with blank readings.',
                      style: _ts(size: 12.5, color: p.inkMuted, height: 1.4),
                    ),
                  ),
                ),
              _StaggerIn(
                order: 1,
                child: _NodeDetailBlock(
                  icon: Icons.memory_outlined,
                  name: 'Safety Pendant',
                  hardware: 'Raspberry Pi Zero 2 W · 4G LTE · GPS · Audio',
                  online: pendant?.online == true,
                  bleedColor: pendant?.online == true ? p.sage : p.inkFaint,
                  batteryPct:
                      pendant?.online == true ? pendant?.batteryPct : null,
                  rows: [
                    (
                      '4G LTE Uplink',
                      pendant?.online == true
                          ? (pendant!.lteConnected ? 'Connected' : 'No signal')
                          : '—',
                      pendant?.online == true && pendant!.lteConnected
                          ? p.sage
                          : null,
                    ),
                    ('GPS Fix', _formatCoords(pendant), null),
                    (
                      'Audio Detector',
                      pendant?.online == true
                          ? (pendant!.audio.keywordHit
                              ? 'Keyword detected'
                              : pendant.audio.detector)
                          : '—',
                      pendant?.audio.keywordHit == true ? p.danger : null,
                    ),
                    (
                      'Distress Confidence',
                      pendant?.online == true && pendant?.audio.confidence != null
                          ? '${(pendant!.audio.confidence! * 100).round()}%'
                          : '—',
                      null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _StaggerIn(
                order: 2,
                child: _NodeDetailBlock(
                  icon: Icons.watch_outlined,
                  name: 'Smartwatch',
                  hardware: 'M5Stack StopWatch · MAX30102 · Grove GSR',
                  online: left?.connected == true,
                  bleedColor: left?.connected == true ? p.accent : p.inkFaint,
                  batteryPct: left?.connected == true ? left?.batteryPct : null,
                  rows: [
                    (
                      'Heart Rate',
                      left?.connected == true && left?.heartRateBpm != null
                          ? '${left!.heartRateBpm!.toStringAsFixed(0)} BPM'
                          : '—',
                      null,
                    ),
                    (
                      'SpO2',
                      left?.connected == true && left?.spo2Pct != null
                          ? '${left!.spo2Pct!.toStringAsFixed(0)}%'
                          : '—',
                      null,
                    ),
                    (
                      'GSR Raw / Stress',
                      left?.connected == true && left?.gsrRaw != null
                          ? '${left!.gsrRaw} ADC · ${left.stressScore == null ? '—' : '${(left.stressScore! * 100).round()}%'}'
                          : '—',
                      null,
                    ),
                    (
                      'Wrist Motion',
                      left?.connected == true
                          ? _humanMotion(left?.motionFlag)
                          : '—',
                      null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _StaggerIn(
                order: 3,
                child: _NodeDetailBlock(
                  icon: Icons.security_outlined,
                  name: 'Safety Band',
                  hardware: 'Seeed XIAO ESP32-S3 · MPU-6050 · Cutoff Switch',
                  online: right?.connected == true,
                  bleedColor: right?.connected == true
                      ? (right!.cutoffSwitchOn ? p.warning : p.sage)
                      : p.inkFaint,
                  batteryPct:
                      right?.connected == true ? right?.batteryPct : null,
                  rows: [
                    (
                      'Safety Cutoff',
                      right?.connected == true
                          ? (right!.cutoffSwitchOn ? 'Switch ON' : 'Locked OFF')
                          : '—',
                      right?.connected == true
                          ? (right!.cutoffSwitchOn ? p.warning : p.sage)
                          : null,
                    ),
                    (
                      'Wrist Motion',
                      right?.connected == true
                          ? _humanMotion(right?.motionFlag)
                          : '—',
                      null,
                    ),
                    (
                      'Armed Status',
                      right?.connected == true
                          ? (right!.armed ? 'Armed' : 'Standby')
                          : '—',
                      right?.connected == true && right!.armed ? p.danger : null,
                    ),
                    (
                      'Manual Trigger',
                      right?.connected == true
                          ? (right!.manualTrigger ? 'Pressed' : 'Idle')
                          : '—',
                      right?.connected == true && right!.manualTrigger
                          ? p.danger
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NodeDetailBlock extends StatelessWidget {
  final IconData icon;
  final String name;
  final String hardware;
  final bool online;
  final Color bleedColor;
  final int? batteryPct;
  final List<(String, String, Color?)> rows;

  const _NodeDetailBlock({
    required this.icon,
    required this.name,
    required this.hardware,
    required this.online,
    required this.bleedColor,
    required this.batteryPct,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final batFrac =
        batteryPct == null ? 0.0 : (batteryPct! / 100.0).clamp(0.0, 1.0);
    final batColor = batteryPct == null
        ? p.divider
        : batteryPct! <= 20
            ? p.danger
            : batteryPct! <= 40
                ? p.warning
                : p.sage;

    return _SurfaceCard(
      bleedColor: bleedColor,
      bleedIntensity: online ? 0.9 : 0.25,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: online ? p.sageSoft : p.surface,
                  shape: BoxShape.circle,
                  boxShadow: online
                      ? [
                          BoxShadow(
                            color: p.sage.withValues(alpha: p.isDark ? 0.22 : 0.14),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Icon(icon, size: 20, color: online ? p.sage : p.inkMuted),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style:
                          _ts(size: 16, weight: FontWeight.w700, color: p.ink),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      hardware,
                      style: _ts(size: 12, color: p.inkMuted),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: online ? p.sageSoft : p.surface,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  online ? 'Online' : 'Offline',
                  style: _ts(
                    size: 11.5,
                    weight: FontWeight.w700,
                    color: online ? p.sage : p.inkMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('Battery', style: _ts(size: 12.5, color: p.inkMuted)),
              const SizedBox(width: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    height: 6,
                    color: p.surface,
                    alignment: Alignment.centerLeft,
                    child: AnimatedFractionallySizedBox(
                      duration: const Duration(milliseconds: 340),
                      curve: Curves.easeOutCubic,
                      widthFactor: batFrac,
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          gradient: LinearGradient(
                            colors: [
                              batColor.withValues(alpha: 0.78),
                              batColor,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                batteryPct == null ? '—' : '$batteryPct%',
                style: _ts(
                  size: 12.5,
                  weight: FontWeight.w700,
                  color: online ? p.ink : p.inkMuted,
                  tabular: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(color: p.divider.withValues(alpha: 0.75)),
          const SizedBox(height: 10),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.5),
              child: _SimpleKeyValue(
                label: row.$1,
                value: row.$2,
                valueColor: row.$3,
                tabular: true,
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Screen 3: Telemetry (Risk Curve, Recessed G-Force Dial, Live Signals)
// ─────────────────────────────────────────────────────────────────────────────

class TelemetryPage extends ConsumerWidget {
  final VoidCallback onBack;
  final VoidCallback onOpenAlerts;

  const TelemetryPage({
    super.key,
    required this.onBack,
    required this.onOpenAlerts,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _Pal.of(context);
    final telemetry = ref.watch(telemetryProvider);
    final history = ref.watch(telemetryHistoryProvider).samples;
    final settings = ref.watch(settingsProvider).asData?.value;
    final packet = telemetry.packet;

    final alertThresh = settings?.alertThreshold ?? 0.70;
    const hrBase = 70.0;
    final hrAlert = settings?.hrAlertBpm ?? 120.0;
    final hrElev = settings?.hrElevatedBpm ?? 100.0;

    final statusColor = packet == null
        ? p.inkMuted
        : switch (packet.systemState) {
            'alert' => p.danger,
            'elevated' => p.warning,
            _ => packet.dataHealth == 'waiting_for_sensors'
                ? p.inkMuted
                : p.sage,
          };

    final statusText = packet == null
        ? 'Offline'
        : switch (packet.systemState) {
            'alert' => 'Alert active · Alert ≥ ${alertThresh.toStringAsFixed(2)}',
            'elevated' =>
              'Elevated · Alert ≥ ${alertThresh.toStringAsFixed(2)}',
            _ => packet.dataHealth == 'waiting_for_sensors'
                ? 'Waiting for devices · Alert ≥ ${alertThresh.toStringAsFixed(2)}'
                : 'Normal · Alert ≥ ${alertThresh.toStringAsFixed(2)}',
          };

    final audio = packet?.pendant.audio;
    final pendantOnline = packet?.pendant.online == true;
    final left = packet?.leftWatch;
    final right = packet?.rightBand;

    final audioScore = !pendantOnline || audio == null
        ? null
        : (audio.keywordHit
                    ? math.max(audio.confidence ?? 0.0, 0.80)
                    : (audio.confidence ?? 0.0))
                .clamp(0.0, 1.0) *
            0.35;

    final hrScore = left?.connected != true || left?.heartRateBpm == null
        ? null
        : ((left!.heartRateBpm! - hrBase) / math.max(hrAlert - hrBase, 1.0))
                .clamp(0.0, 1.0) *
            0.25;

    final gsrScore = left?.connected != true || left?.stressScore == null
        ? null
        : left!.stressScore!.clamp(0.0, 1.0) * 0.20;

    final leftW = left?.connected == true
        ? (_kMotionWeights[(left!.motionFlag ?? 'idle').toLowerCase()] ?? 0.0)
        : 0.0;
    final rightW = right?.connected == true
        ? (_kMotionWeights[(right!.motionFlag ?? 'idle').toLowerCase()] ?? 0.0)
        : 0.0;
    final motionAvailable = left?.connected == true || right?.connected == true;
    final motionScore = motionAvailable ? math.max(leftW, rightW) : null;

    final audioSubtitle = !pendantOnline || audio == null
        ? 'Offline'
        : audio.keywordHit
            ? 'Keyword detected'
            : 'Clear · No keyword';

    final hrSubtitle = left?.connected != true || left?.heartRateBpm == null
        ? 'Offline'
        : '${left!.heartRateBpm!.toStringAsFixed(0)} BPM${left.spo2Pct == null ? '' : ' · SpO2 ${left.spo2Pct!.toStringAsFixed(0)}%'}';

    final gsrSubtitle = left?.connected != true || left?.gsrRaw == null
        ? 'Offline'
        : '${left!.gsrRaw} ADC · ${(left.stressScore ?? 0) >= 0.55 ? 'Elevated' : 'Calm'}';

    final motionSubtitle = !motionAvailable
        ? 'Offline'
        : '${_humanMotion(right?.connected == true ? right!.motionFlag : left?.motionFlag)} · IMU';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StaggerIn(
                order: 0,
                child: Row(
                  children: [
                    _CircleIconButton(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Back to Home',
                      onTap: onBack,
                    ),
                    Expanded(
                      child: Text(
                        'Telemetry',
                        textAlign: TextAlign.center,
                        style: _ts(
                          size: 16.5,
                          weight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                    ),
                    _CircleIconButton(
                      icon: Icons.notifications_none_rounded,
                      tooltip: 'Alerts',
                      showDot: packet?.systemState == 'alert',
                      dotColor: p.danger,
                      onTap: onOpenAlerts,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _StaggerIn(
                order: 1,
                child: _SurfaceCard(
                  bleedColor: statusColor == p.inkMuted ? p.accent : statusColor,
                  bleedAlignment: Alignment.topCenter,
                  bleedIntensity: packet?.systemState == 'alert' ? 1.2 : 0.78,
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Current Risk Score',
                        textAlign: TextAlign.center,
                        style: _ts(size: 13, color: p.inkMuted),
                      ),
                      const SizedBox(height: 6),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.92, end: 1.0)
                                .animate(anim),
                            child: child,
                          ),
                        ),
                        child: Text(
                          packet == null
                              ? '—'
                              : packet.fusionScore.toStringAsFixed(2),
                          key: ValueKey(
                            packet == null
                                ? 'none'
                                : packet.fusionScore.toStringAsFixed(2),
                          ),
                          textAlign: TextAlign.center,
                          style: _ts(
                            size: 42,
                            weight: FontWeight.w700,
                            color: p.ink,
                            letterSpacing: -1.3,
                            tabular: true,
                            height: 1.05,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        statusText,
                        textAlign: TextAlign.center,
                        style: _ts(
                          size: 12.5,
                          weight: FontWeight.w600,
                          color: statusColor,
                          tabular: true,
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 192,
                        child: CustomPaint(
                          painter: _SmoothSplinePainter(
                            values: history.map((s) => s.fusionScore).toList(),
                            minY: 0.0,
                            maxY: 1.0,
                            color: statusColor == p.inkMuted
                                ? p.sage
                                : statusColor,
                            thresholdY: alertThresh,
                            thresholdLabel: alertThresh.toStringAsFixed(2),
                            labelColor: p.inkFaint,
                            dashColor: p.divider,
                            ringColor: p.panel,
                            emptyText: 'Listening for readings...',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final lbl in const [
                            '-60s',
                            '-45s',
                            '-30s',
                            '-15s'
                          ])
                            Text(
                              lbl,
                              style: _ts(
                                size: 11.5,
                                color: p.inkFaint,
                                tabular: true,
                              ),
                            ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: p.accent,
                              borderRadius: BorderRadius.circular(99),
                              boxShadow: [
                                BoxShadow(
                                  color: p.accent.withValues(alpha: 0.28),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              'Now',
                              style: _ts(
                                size: 11.5,
                                weight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (packet?.demoMode == true) ...[
                        const SizedBox(height: 20),
                        _DemoScenarioBar(
                          currentState: packet!.systemState,
                          busy: telemetry.isSwitchingMode,
                          onTrigger: (s) async {
                            try {
                              await ref
                                  .read(telemetryProvider.notifier)
                                  .setScenario(s);
                              if (s == 'alert') ref.invalidate(eventsProvider);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text('$e')));
                              }
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _StaggerIn(order: 2, child: _GForceScopeCard(packet: packet)),
              const SizedBox(height: 20),
              _StaggerIn(
                order: 3,
                child: _SurfaceCard(
                  bleedColor: p.accent,
                  bleedIntensity: 0.45,
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Live Signals',
                            style: _ts(
                              size: 16,
                              weight: FontWeight.w700,
                              color: p.ink,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'Est. contribution',
                            style: _ts(size: 12, color: p.inkFaint),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _BorderlessRow(
                        icon: Icons.graphic_eq_rounded,
                        iconColor: audio?.keywordHit == true ? p.danger : p.ink,
                        iconBg: audio?.keywordHit == true
                            ? p.dangerSoft
                            : p.surface,
                        title: 'Audio Distress',
                        subtitle: audioSubtitle,
                        trailing: audioScore == null
                            ? '—'
                            : '+${audioScore.toStringAsFixed(2)}',
                        trailingColor:
                            audio?.keywordHit == true ? p.danger : p.ink,
                        onTap: () => _showSignalSheet(
                          context,
                          title: 'Audio Distress',
                          maxWeight: '0.35',
                          detail:
                              'Pendant Hub offline distress detection. Current state: $audioSubtitle.',
                        ),
                      ),
                      const SizedBox(height: 4),
                      _BorderlessRow(
                        icon: Icons.favorite_border_rounded,
                        iconColor: (left?.heartRateBpm ?? 0) >= hrElev
                            ? p.accent
                            : p.ink,
                        iconBg: (left?.heartRateBpm ?? 0) >= hrElev
                            ? p.accentSoft
                            : p.surface,
                        title: 'Heart Rate',
                        subtitle: hrSubtitle,
                        trailing: hrScore == null
                            ? '—'
                            : '+${hrScore.toStringAsFixed(2)}',
                        trailingColor: (left?.heartRateBpm ?? 0) >= hrAlert
                            ? p.danger
                            : p.ink,
                        onTap: () => _showSignalSheet(
                          context,
                          title: 'Heart Rate',
                          maxWeight: '0.25',
                          detail:
                              'Smartwatch MAX30102 pulse reading. Elevated at ${hrElev.toStringAsFixed(0)} BPM, alert threshold at ${hrAlert.toStringAsFixed(0)} BPM.',
                        ),
                      ),
                      const SizedBox(height: 4),
                      _BorderlessRow(
                        icon: Icons.water_drop_outlined,
                        iconColor: p.ink,
                        iconBg: p.surface,
                        title: 'GSR Stress',
                        subtitle: gsrSubtitle,
                        trailing: gsrScore == null
                            ? '—'
                            : '+${gsrScore.toStringAsFixed(2)}',
                        trailingColor: p.ink,
                        onTap: () => _showSignalSheet(
                          context,
                          title: 'GSR Stress',
                          maxWeight: '0.20',
                          detail:
                              'Grove skin-conductance sensor tracking stress response relative to the calibrated baseline ADC.',
                        ),
                      ),
                      const SizedBox(height: 4),
                      _BorderlessRow(
                        icon: Icons.show_chart_rounded,
                        iconColor: p.ink,
                        iconBg: p.surface,
                        title: 'Wrist Motion',
                        subtitle: motionSubtitle,
                        trailing: motionScore == null
                            ? '—'
                            : '+${motionScore.toStringAsFixed(2)}',
                        trailingColor: p.ink,
                        onTap: () => _showSignalSheet(
                          context,
                          title: 'Wrist Motion',
                          maxWeight: '0.20',
                          detail:
                              'Combined IMU motion classification across the Smartwatch and Safety Band.',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Channel values are estimated weights out of 1.00. At least two signals must agree at or above ${alertThresh.toStringAsFixed(2)} to trigger a silent alert.',
                        style: _ts(size: 11.5, color: p.inkFaint, height: 1.45),
                      ),
                    ],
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

class _DemoScenarioBar extends StatelessWidget {
  final String currentState;
  final bool busy;
  final ValueChanged<String> onTrigger;

  const _DemoScenarioBar({
    required this.currentState,
    required this.busy,
    required this.onTrigger,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    Widget chip(String key, String label, Color activeBg, Color activeFg) {
      final sel = currentState == key;
      return Expanded(
        child: _TapScale(
          borderRadius: BorderRadius.circular(11),
          pressedScale: 0.94,
          rippleColor: activeFg,
          onTap: busy ? null : () => onTrigger(key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: sel ? activeBg : p.surface,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: sel
                    ? activeFg.withValues(alpha: 0.30)
                    : p.divider.withValues(alpha: 0.7),
              ),
              boxShadow: sel
                  ? [
                      BoxShadow(
                        color: activeFg.withValues(alpha: p.isDark ? 0.22 : 0.14),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: _ts(
                size: 12.5,
                weight: FontWeight.w700,
                color: sel ? activeFg : p.inkMuted,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Simulate scenario (Demo only)',
          style: _ts(size: 11.5, weight: FontWeight.w600, color: p.inkMuted),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            chip('normal', 'Normal', p.sageSoft, p.sage),
            const SizedBox(width: 8),
            chip('elevated', 'Elevated', p.warningSoft, p.warning),
            const SizedBox(width: 8),
            chip('alert', 'Alert', p.dangerSoft, p.danger),
          ],
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Screen 4: Alerts / Incident History
// ─────────────────────────────────────────────────────────────────────────────

class AlertsPage extends ConsumerWidget {
  final bool embedded;
  const AlertsPage({super.key, required this.embedded});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _Pal.of(context);
    final filter = ref.watch(eventsFilterProvider);
    final eventsAsync = ref.watch(eventsProvider);

    final body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (!embedded) ...[
                    _CircleIconButton(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Back',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      'Alerts & History',
                      textAlign: embedded ? TextAlign.left : TextAlign.center,
                      style: _ts(
                        size: embedded ? 22 : 16.5,
                        weight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                  ),
                  _CircleIconButton(
                    icon: Icons.refresh_rounded,
                    tooltip: 'Refresh alerts',
                    onTap: () => ref.invalidate(eventsProvider),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _SegmentedPair<String>(
                      value: filter,
                      options: const [
                        ('all', 'All'),
                        ('live', 'Live'),
                        ('demo', 'Demo'),
                      ],
                      onChanged: (v) =>
                          ref.read(eventsFilterProvider.notifier).setFilter(v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _TapScale(
                    borderRadius: BorderRadius.circular(11),
                    rippleColor: p.accent,
                    onTap: () => _confirmClearDemo(context, ref),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: p.accent.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Text(
                        'Clear demo',
                        style: _ts(
                          size: 12.5,
                          weight: FontWeight.w700,
                          color: p.accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Expanded(
                child: eventsAsync.when(
                  loading: () => Center(
                    child: CircularProgressIndicator(
                      color: p.accent,
                      strokeWidth: 2.4,
                    ),
                  ),
                  error: (err, _) => Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Could not load alert history: $err',
                      style: _ts(size: 13, color: p.danger),
                    ),
                  ),
                  data: (events) {
                    if (events.isEmpty) {
                      return Center(
                        child: _SurfaceCard(
                          bleedColor: p.sage,
                          bleedIntensity: 0.85,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 30, vertical: 34),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: p.sageSoft,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: p.sage.withValues(alpha: 0.20),
                                      blurRadius: 16,
                                      offset: const Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  Icons.verified_user_outlined,
                                  color: p.sage,
                                  size: 26,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'No alerts recorded',
                                style: _ts(
                                  size: 16,
                                  weight: FontWeight.w700,
                                  color: p.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Saved incidents will appear here with sensor snapshots.',
                                textAlign: TextAlign.center,
                                style: _ts(size: 13, color: p.inkMuted),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    return ListView.separated(
                      itemCount: events.length,
                      padding: const EdgeInsets.only(bottom: 16),
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, idx) => _StaggerIn(
                        order: math.min(idx, 5),
                        child: _AlertListRow(event: events[idx]),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (embedded) return body;
    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(child: body),
    );
  }

  Future<void> _confirmClearDemo(BuildContext context, WidgetRef ref) async {
    final p = _Pal.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Clear demo alerts?',
          style: _ts(size: 16.5, weight: FontWeight.w700, color: p.ink),
        ),
        content: Text(
          'Real Live Mode incidents stay untouched in the database.',
          style: _ts(size: 13.5, color: p.inkMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: _ts(color: p.inkMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Clear demo',
              style: _ts(weight: FontWeight.w700, color: p.danger),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final deleted = await ref.read(apiServiceProvider).clearDemoEvents();
      ref.invalidate(eventsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Removed $deleted simulated alert(s).')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }
}

class _AlertListRow extends StatelessWidget {
  final AlertEvent event;
  const _AlertListRow({required this.event});

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final tone = event.demoMode ? p.accent : p.danger;
    return _SurfaceCard(
      bleedColor: tone,
      bleedIntensity: 0.72,
      radius: 18,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: event.demoMode ? p.accentSoft : p.dangerSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              event.demoMode
                  ? Icons.science_outlined
                  : Icons.warning_amber_rounded,
              size: 20,
              color: tone,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      event.demoMode ? 'Demo Alert' : 'Live Alert',
                      style: _ts(
                        size: 14.5,
                        weight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: event.demoMode ? p.accentSoft : p.dangerSoft,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        event.fusionScore.toStringAsFixed(2),
                        style: _ts(
                          size: 12.5,
                          weight: FontWeight.w700,
                          color: tone,
                          tabular: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  _fmtTime(event.timestampIso, full: true),
                  style: _ts(size: 12, color: p.inkMuted, tabular: true),
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    if (event.heartRateBpm != null)
                      '${event.heartRateBpm!.toStringAsFixed(0)} BPM',
                    if (event.gsrRaw != null) '${event.gsrRaw} ADC',
                    if (event.audioConfidence != null)
                      'Audio ${(event.audioConfidence! * 100).round()}%',
                    if (event.triggerSources.isNotEmpty)
                      event.triggerSources.map(_humanTrigger).join(', '),
                  ].join(' · '),
                  style: _ts(size: 12, color: p.inkMuted, tabular: true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Screen 5: Settings (Sculpted Grouped Cards + Sliding Toggles)
// ─────────────────────────────────────────────────────────────────────────────

class SettingsPage extends ConsumerStatefulWidget {
  final VoidCallback onOpenAlerts;
  const SettingsPage({super.key, required this.onOpenAlerts});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _urlCtrl = TextEditingController();
  final _hrElevCtrl = TextEditingController();
  final _hrAlertCtrl = TextEditingController();
  final _gsrBaseCtrl = TextEditingController();
  final _gsrDeltaCtrl = TextEditingController();
  final _elevThreshCtrl = TextEditingController();
  final _alertThreshCtrl = TextEditingController();
  final _audioConfCtrl = TextEditingController();
  final _timeoutCtrl = TextEditingController();

  bool _gsrIncreases = true;
  bool _hydrated = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _urlCtrl.text = ref.read(backendUrlProvider);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _hrElevCtrl.dispose();
    _hrAlertCtrl.dispose();
    _gsrBaseCtrl.dispose();
    _gsrDeltaCtrl.dispose();
    _elevThreshCtrl.dispose();
    _alertThreshCtrl.dispose();
    _audioConfCtrl.dispose();
    _timeoutCtrl.dispose();
    super.dispose();
  }

  void _hydrate(BackendSettings s) {
    _hrElevCtrl.text = s.hrElevatedBpm.toStringAsFixed(0);
    _hrAlertCtrl.text = s.hrAlertBpm.toStringAsFixed(0);
    _gsrBaseCtrl.text = '${s.gsrBaseline}';
    _gsrDeltaCtrl.text = '${s.gsrAlertDelta}';
    _elevThreshCtrl.text = s.elevatedThreshold.toStringAsFixed(2);
    _alertThreshCtrl.text = s.alertThreshold.toStringAsFixed(2);
    _audioConfCtrl.text = s.audioAlertConf.toStringAsFixed(2);
    _timeoutCtrl.text = s.nodeTimeoutSec.toStringAsFixed(1);
    _gsrIncreases = s.gsrIncreasesWithStress;
    _hydrated = true;
  }

  Future<void> _setDataMode(AppMode mode) async {
    try {
      await ref.read(telemetryProvider.notifier).setMode(mode);
      ref.invalidate(eventsProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final telemetry = ref.watch(telemetryProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final packet = telemetry.packet;

    settingsAsync.whenData((s) {
      if (!_hydrated) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_hydrated) setState(() => _hydrate(s));
        });
      }
    });

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StaggerIn(
                order: 0,
                child: Text(
                  'Settings',
                  style: _ts(
                    size: 22,
                    weight: FontWeight.w700,
                    color: p.ink,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const _StaggerIn(order: 1, child: _SessionCard()),
              const SizedBox(height: 16),
              _StaggerIn(
                order: 2,
                child: _SurfaceCard(
                  bleedColor: p.sage,
                  bleedIntensity: 0.55,
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SettingsHeading('Safety & Navigation'),
                      const SizedBox(height: 10),
                      _BorderlessRow(
                        icon: Icons.people_outline_rounded,
                        iconColor: p.accent,
                        iconBg: p.accentSoft,
                        title: 'Emergency Contacts',
                        subtitle: 'Manage up to 3 alert recipients',
                        trailing: 'Open',
                        trailingColor: p.accent,
                        onTap: () => _openEmergencyContacts(context, ref),
                      ),
                      const SizedBox(height: 4),
                      _BorderlessRow(
                        icon: Icons.alt_route_rounded,
                        iconColor: p.sage,
                        iconBg: p.sageSoft,
                        title: 'Safe Route Map',
                        subtitle: 'Interactive route & GPS view',
                        trailing: 'Open',
                        trailingColor: p.sage,
                        onTap: () => _openSafeRoute(context, ref),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _StaggerIn(
                order: 3,
                child: _SurfaceCard(
                  bleedColor: p.accent,
                  bleedIntensity: 0.5,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SettingsHeading('Appearance'),
                      const SizedBox(height: 12),
                      _SegmentedPair<ThemeMode>(
                        value: themeMode,
                        options: const [
                          (ThemeMode.light, 'Light'),
                          (ThemeMode.dark, 'Dark'),
                        ],
                        onChanged: (m) =>
                            ref.read(themeModeProvider.notifier).setMode(m),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _StaggerIn(
                order: 4,
                child: _SurfaceCard(
                  bleedColor: packet?.demoMode == true ? p.accent : p.sage,
                  bleedIntensity: 0.65,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SettingsHeading('Data Source'),
                      const SizedBox(height: 4),
                      Text(
                        'Use Live for real devices. Switch to Demo only when testing scenarios or presenting.',
                        style: _ts(size: 12.5, color: p.inkMuted, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      if (packet != null)
                        _SegmentedPair<AppMode>(
                          value: packet.mode,
                          enabled: !telemetry.isSwitchingMode,
                          options: const [
                            (AppMode.live, 'Live'),
                            (AppMode.demo, 'Demo'),
                          ],
                          onChanged: _setDataMode,
                        )
                      else
                        Text(
                          'Connect to the backend to switch modes.',
                          style: _ts(size: 13, color: p.inkMuted),
                        ),
                      if (packet?.demoMode == true) ...[
                        const SizedBox(height: 14),
                        _DemoScenarioBar(
                          currentState: packet!.systemState,
                          busy: telemetry.isSwitchingMode,
                          onTrigger: (s) async {
                            try {
                              await ref
                                  .read(telemetryProvider.notifier)
                                  .setScenario(s);
                              if (s == 'alert') ref.invalidate(eventsProvider);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text('$e')));
                              }
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _StaggerIn(
                order: 5,
                child: _SurfaceCard(
                  bleedColor: telemetry.wsConnected ? p.sage : p.warning,
                  bleedIntensity: 0.55,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const _SettingsHeading('Backend Endpoint'),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: telemetry.wsConnected
                                  ? p.sageSoft
                                  : p.warningSoft,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              telemetry.wsConnected ? 'Connected' : 'Offline',
                              style: _ts(
                                size: 11.5,
                                weight: FontWeight.w700,
                                color: telemetry.wsConnected
                                    ? p.sage
                                    : p.warning,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _urlCtrl,
                        style: _ts(size: 13.5, color: p.ink, tabular: true),
                        decoration:
                            const InputDecoration(labelText: 'FastAPI Base URL'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _TapScale(
                            borderRadius: BorderRadius.circular(11),
                            rippleColor: p.inkMuted,
                            onTap: () =>
                                _urlCtrl.text = 'http://localhost:8000',
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 13, vertical: 11),
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: p.divider.withValues(alpha: 0.8),
                                ),
                              ),
                              child: Text(
                                'localhost:8000',
                                style: _ts(
                                  size: 12.5,
                                  weight: FontWeight.w600,
                                  color: p.inkMuted,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _TapScale(
                            borderRadius: BorderRadius.circular(11),
                            hoverLift: true,
                            rippleColor: Colors.white,
                            onTap: () {
                              ref
                                  .read(backendUrlProvider.notifier)
                                  .setUrl(_urlCtrl.text);
                              _hydrated = false;
                              ref.invalidate(settingsProvider);
                              ref.invalidate(eventsProvider);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Connecting to ${ref.read(backendUrlProvider)}',
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 17, vertical: 11),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    p.accent,
                                    Color.lerp(p.accent, p.heroTop, 0.16) ??
                                        p.accent,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(11),
                                boxShadow: [
                                  BoxShadow(
                                    color: p.accent.withValues(alpha: 0.28),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Text(
                                'Apply & Reconnect',
                                style: _ts(
                                  size: 12.5,
                                  weight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _StaggerIn(
                order: 6,
                child: _SurfaceCard(
                  bleedColor: p.accent,
                  bleedIntensity: 0.45,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const _SettingsHeading('Sensor Calibration'),
                          const Spacer(),
                          _CircleIconButton(
                            icon: Icons.refresh_rounded,
                            tooltip: 'Reload settings',
                            onTap: () {
                              _hydrated = false;
                              ref.invalidate(settingsProvider);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (settingsAsync.isLoading && !_hydrated)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: CircularProgressIndicator(
                              color: p.accent,
                              strokeWidth: 2.4,
                            ),
                          ),
                        )
                      else if (settingsAsync.hasError && !_hydrated)
                        Text(
                          'Could not load settings: ${settingsAsync.error}',
                          style: _ts(size: 13, color: p.danger),
                        )
                      else ...[
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            _numField('HR Elevated (BPM)', _hrElevCtrl, p),
                            _numField('HR Alert (BPM)', _hrAlertCtrl, p),
                            _numField('GSR Baseline ADC', _gsrBaseCtrl, p),
                            _numField('GSR Alert Delta', _gsrDeltaCtrl, p),
                            _numField('Elevated Score', _elevThreshCtrl, p),
                            _numField('Alert Score', _alertThreshCtrl, p),
                            _numField('Audio Conf (0–1)', _audioConfCtrl, p),
                            _numField('Node Timeout (s)', _timeoutCtrl, p),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: p.divider.withValues(alpha: 0.75),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'GSR rises with stress',
                                      style: _ts(
                                        size: 13.5,
                                        weight: FontWeight.w600,
                                        color: p.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      'Turn off if raw ADC drops when skin gets damp.',
                                      style: _ts(size: 11.5, color: p.inkMuted),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Switch(
                                value: _gsrIncreases,
                                activeThumbColor: p.accent,
                                onChanged: (v) =>
                                    setState(() => _gsrIncreases = v),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _TapScale(
                            borderRadius: BorderRadius.circular(11),
                            hoverLift: true,
                            rippleColor: Colors.white,
                            onTap: _saving ? null : _saveSettings,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 22, vertical: 12),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    p.accent,
                                    Color.lerp(p.accent, p.heroTop, 0.16) ??
                                        p.accent,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(11),
                                boxShadow: [
                                  BoxShadow(
                                    color: p.accent.withValues(alpha: 0.28),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Text(
                                _saving ? 'Saving...' : 'Save Calibration',
                                style: _ts(
                                  size: 13,
                                  weight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _numField(String label, TextEditingController c, _Pal p) {
    return SizedBox(
      width: 148,
      child: TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: _ts(size: 13.5, color: p.ink, tabular: true),
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  Future<void> _saveSettings() async {
    final parsed = BackendSettings(
      hrElevatedBpm: double.tryParse(_hrElevCtrl.text) ?? 100,
      hrAlertBpm: double.tryParse(_hrAlertCtrl.text) ?? 120,
      gsrBaseline: int.tryParse(_gsrBaseCtrl.text) ?? 410,
      gsrAlertDelta: int.tryParse(_gsrDeltaCtrl.text) ?? 350,
      elevatedThreshold: double.tryParse(_elevThreshCtrl.text) ?? 0.38,
      alertThreshold: double.tryParse(_alertThreshCtrl.text) ?? 0.70,
      audioAlertConf: double.tryParse(_audioConfCtrl.text) ?? 0.70,
      nodeTimeoutSec: double.tryParse(_timeoutCtrl.text) ?? 5.0,
      gsrIncreasesWithStress: _gsrIncreases,
    );
    setState(() => _saving = true);
    try {
      final saved = await ref.read(apiServiceProvider).updateSettings(parsed);
      if (mounted) {
        setState(() {
          _hydrate(saved);
          _saving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Calibration saved to backend.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    }
  }
}

class _SettingsHeading extends StatelessWidget {
  final String text;
  const _SettingsHeading(this.text);

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return Text(
      text,
      style: _ts(size: 15, weight: FontWeight.w700, color: p.ink),
    );
  }
}

/// Sliding pill indicator for 2 or 3 options.
class _SegmentedPair<T> extends StatelessWidget {
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final bool enabled;

  const _SegmentedPair({
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final idx = math.max(0, options.indexWhere((o) => o.$1 == value));
    final count = options.length;
    final alignX = count <= 1 ? 0.0 : -1.0 + 2.0 * (idx / (count - 1));

    return Opacity(
      opacity: enabled ? 1.0 : 0.6,
      child: Container(
        height: 44,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: p.divider.withValues(alpha: 0.75)),
        ),
        child: Stack(
          children: [
            AnimatedAlign(
              alignment: Alignment(alignX, 0.0),
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1.0 / count,
                heightFactor: 1.0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: p.isDark
                          ? [const Color(0xFF222B38), const Color(0xFF1A222E)]
                          : [Colors.white, const Color(0xFFFBFBFD)],
                    ),
                    borderRadius: BorderRadius.circular(9.5),
                    border: Border.all(
                      color: p.isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : p.divider.withValues(alpha: 0.65),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.shadowColor
                            .withValues(alpha: p.isDark ? 0.36 : 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final opt in options)
                  Expanded(
                    child: _TapScale(
                      borderRadius: BorderRadius.circular(9.5),
                      pressedScale: 0.94,
                      rippleColor: p.accent,
                      onTap: (!enabled || opt.$1 == value)
                          ? null
                          : () => onChanged(opt.$1),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 180),
                          style: _ts(
                            size: 13,
                            weight: opt.$1 == value
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: opt.$1 == value ? p.ink : p.inkMuted,
                          ),
                          child: Text(opt.$2),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Standalone Feature Navigation & Clean Modal Sheets
// ─────────────────────────────────────────────────────────────────────────────

void _openSafeRoute(BuildContext context, WidgetRef ref) {
  final backendUrl = ref.read(backendUrlProvider);
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SafeRoutePage(
        backendUrl: backendUrl,
        geoapifyApiKey: _kGeoapifyApiKey,
        // Pass authToken once AuthState exposes a session token.
      ),
    ),
  );
}

void _openEmergencyContacts(BuildContext context, WidgetRef ref) {
  final backendUrl = ref.read(backendUrlProvider);
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => EmergencyContactsPage(
        backendUrl: backendUrl,
        // Pass authToken once AuthState exposes a session token.
      ),
    ),
  );
}

Future<void> _showStyledSheet(BuildContext context, Widget child) {
  final p = _Pal.of(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: p.panel,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 480),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: p.divider,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 18),
            child,
          ],
        ),
      ),
    ),
  );
}

void _showMapSheet(
  BuildContext context,
  TelemetryPacket? packet, {
  VoidCallback? onOpenSafeRoute,
}) {
  final p = _Pal.of(context);
  final pendant = packet?.pendant;
  final online = pendant?.online == true;
  final gps = pendant?.gps;
  final double? lat = (online && gps != null && gps.fix) ? gps.lat : null;
  final double? lng = (online && gps != null && gps.fix) ? gps.lng : null;
  final hasFix = lat != null && lng != null;
  final isDemo = packet?.demoMode == true;

  _showStyledSheet(
    context,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Live Location',
          style: _ts(size: 18, weight: FontWeight.w700, color: p.ink),
        ),
        const SizedBox(height: 6),
        Text(
          hasFix
              ? (isDemo
                  ? 'Simulated GPS coordinates (Demo Mode).'
                  : 'Latest coordinates reported by the Safety Pendant.')
              : 'Waiting for the Safety Pendant to report a GPS fix.',
          style: _ts(size: 13, color: p.inkMuted, height: 1.4),
        ),
        const SizedBox(height: 18),
        _SimpleKeyValue(
          label: 'Coordinates',
          value: hasFix ? _formatCoords(pendant) : '—',
          tabular: true,
        ),
        const SizedBox(height: 10),
        _SimpleKeyValue(
          label: 'Mobile Link',
          value: online
              ? (pendant?.lteConnected == true ? '4G Connected' : 'No signal')
              : 'Offline',
        ),
        if (lat != null && lng != null) ...[
          const SizedBox(height: 20),
          Builder(
            builder: (ctx) {
              final url =
                  'https://maps.google.com/?q=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
              return _TapScale(
                borderRadius: BorderRadius.circular(13),
                hoverLift: true,
                rippleColor: Colors.white,
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: url));
                  if (context.mounted) {
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Copied maps link: $url')),
                    );
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        p.accent,
                        Color.lerp(p.accent, p.heroTop, 0.14) ?? p.accent,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: [
                      BoxShadow(
                        color: p.accent.withValues(alpha: 0.28),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Text(
                    'Copy Google Maps Link',
                    textAlign: TextAlign.center,
                    style: _ts(
                      size: 13.5,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
        if (onOpenSafeRoute != null) ...[
          const SizedBox(height: 12),
          Builder(
            builder: (sheetCtx) => _TapScale(
              borderRadius: BorderRadius.circular(13),
              rippleColor: p.accent,
              onTap: () {
                Navigator.of(sheetCtx).pop();
                onOpenSafeRoute();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 13),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: p.divider),
                ),
                child: Text(
                  'Open Safe Route',
                  textAlign: TextAlign.center,
                  style: _ts(
                    size: 13.5,
                    weight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

void _showCallSheet(BuildContext context) {
  final p = _Pal.of(context);
  _showStyledSheet(
    context,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Call Wearer',
          style: _ts(size: 18, weight: FontWeight.w700, color: p.ink),
        ),
        const SizedBox(height: 8),
        Text(
          'Phone numbers are not stored in the backend yet. Once contact storage is connected, tapping Call will open your dialer directly.',
          style: _ts(size: 13.5, color: p.inkMuted, height: 1.45),
        ),
        const SizedBox(height: 18),
        _TapScale(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).pop(),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.divider),
            ),
            child: Text(
              'Got it',
              textAlign: TextAlign.center,
              style: _ts(size: 13.5, weight: FontWeight.w600, color: p.ink),
            ),
          ),
        ),
      ],
    ),
  );
}

void _showSignalSheet(
  BuildContext context, {
  required String title,
  required String maxWeight,
  required String detail,
}) {
  final p = _Pal.of(context);
  _showStyledSheet(
    context,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: _ts(size: 18, weight: FontWeight.w700, color: p.ink),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                'Max +$maxWeight',
                style: _ts(
                  size: 11.5,
                  weight: FontWeight.w700,
                  color: p.inkMuted,
                  tabular: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          detail,
          style: _ts(size: 13.5, color: p.inkMuted, height: 1.45),
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Sculpted Surface Card, Staggered Entrance & Tactile Click Primitives
// ─────────────────────────────────────────────────────────────────────────────

/// Subtle staggered rise-and-fade entrance when a tab mounts.
class _StaggerIn extends StatefulWidget {
  final int order;
  final Widget child;

  const _StaggerIn({required this.order, required this.child});

  @override
  State<_StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<_StaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    final start = (widget.order * 0.11).clamp(0.0, 0.55);
    final end = (start + 0.55).clamp(0.2, 1.0);
    final curve = CurvedAnimation(
      parent: _ctrl,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    _opacity = curve;
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.045),
      end: Offset.zero,
    ).animate(curve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.value = 1.0;
    } else if (_ctrl.status == AnimationStatus.dismissed) {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

/// Sculpted floating card with dual-layer shadow, subtle surface gradient,
/// top specular highlight, and restrained corner light bleed.
class _SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? bleedColor;
  final Alignment bleedAlignment;
  final double bleedIntensity;
  final VoidCallback? onTap;

  const _SurfaceCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 22,
    this.bleedColor,
    this.bleedAlignment = Alignment.topRight,
    this.bleedIntensity = 1.0,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final bleed = bleedColor ?? p.accent;
    final br = BorderRadius.circular(radius);
    final bleedAlpha =
        ((p.isDark ? 0.145 : 0.085) * bleedIntensity).clamp(0.0, 0.24);
    final borderTint = Color.lerp(
          p.divider,
          bleed,
          p.isDark ? 0.18 * bleedIntensity : 0.09 * bleedIntensity,
        ) ??
        p.divider;

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: br,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.panelTop, p.panelBottom],
        ),
        border: Border.all(color: borderTint, width: 1),
        boxShadow: [
          BoxShadow(
            color: p.shadowColor.withValues(alpha: p.isDark ? 0.34 : 0.04),
            blurRadius: p.isDark ? 8 : 6,
            offset: Offset(0, p.isDark ? 3 : 2),
          ),
          BoxShadow(
            color: p.shadowColor.withValues(alpha: p.isDark ? 0.48 : 0.075),
            blurRadius: p.isDark ? 34 : 28,
            spreadRadius: -8,
            offset: Offset(0, p.isDark ? 16 : 12),
          ),
          if (bleedIntensity >= 0.7)
            BoxShadow(
              color: bleed.withValues(
                alpha: (p.isDark ? 0.08 : 0.045) * bleedIntensity,
              ),
              blurRadius: 24,
              spreadRadius: -12,
              offset: const Offset(0, 14),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 1),
        child: CustomPaint(
          painter: _LightBleedPainter(
            primaryColor: bleed,
            primaryAlignment: bleedAlignment,
            primaryAlpha: bleedAlpha,
            secondaryColor: p.isDark ? Colors.white : p.surface,
            secondaryAlignment: Alignment.bottomLeft,
            secondaryAlpha: p.isDark ? 0.025 : 0.25,
            highlightColor: p.cardHighlight,
          ),
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );

    if (onTap == null) return card;
    return _TapScale(
      borderRadius: br,
      pressedScale: 0.976,
      hoverLift: true,
      rippleColor: bleed,
      onTap: onTap,
      child: card,
    );
  }
}

/// Tactile press scale with subtle hover lift, spring settle, light haptic click,
/// and expanding radial tap ripple anchored at the click position.
class _TapScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final bool hoverLift;
  final Color? rippleColor;
  final BorderRadius? borderRadius;

  const _TapScale({
    required this.child,
    this.onTap,
    this.pressedScale = 0.955,
    this.hoverLift = false,
    this.rippleColor,
    this.borderRadius,
  });

  @override
  State<_TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<_TapScale>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;
  bool _hovered = false;
  Offset _tapPos = Offset.zero;
  late final AnimationController _rippleCtrl;

  @override
  void initState() {
    super.initState();
    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _rippleCtrl.dispose();
    super.dispose();
  }

  void _setPressed(bool v) {
    if (_pressed != v && mounted) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final enabled = widget.onTap != null;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final scale = (!enabled || disableAnim)
        ? 1.0
        : _pressed
            ? widget.pressedScale
            : _hovered
                ? 1.014
                : 1.0;

    final offsetY = (!enabled || disableAnim)
        ? 0.0
        : _pressed
            ? 1.0
            : (_hovered && widget.hoverLift)
                ? -2.0
                : 0.0;

    final rippleTone = widget.rippleColor ?? p.accent;
    final br = widget.borderRadius ?? BorderRadius.circular(14);

    return Semantics(
      button: enabled,
      enabled: enabled,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: enabled
            ? (_) => setState(() {
                  _hovered = false;
                  _pressed = false;
                })
            : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled
              ? (details) {
                  _tapPos = details.localPosition;
                  _setPressed(true);
                  if (!disableAnim) {
                    _rippleCtrl.forward(from: 0.0);
                    HapticFeedback.selectionClick();
                  }
                }
              : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Duration(milliseconds: _pressed ? 85 : 220),
            curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
            transform: Matrix4.translationValues(0.0, offsetY, 0.0),
            child: AnimatedScale(
              scale: scale,
              duration: Duration(milliseconds: _pressed ? 85 : 230),
              curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
              child: AnimatedOpacity(
                opacity: (!enabled || disableAnim)
                    ? 1.0
                    : _pressed
                        ? 0.90
                        : 1.0,
                duration: const Duration(milliseconds: 110),
                child: Stack(
                  fit: StackFit.passthrough,
                  children: [
                    widget.child,
                    if (!disableAnim)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: AnimatedBuilder(
                            animation: _rippleCtrl,
                            builder: (context, _) => CustomPaint(
                              painter: _TapRipplePainter(
                                progress: _rippleCtrl.value,
                                center: _tapPos,
                                color: rippleTone,
                                borderRadius: br,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandAvatar extends StatelessWidget {
  final double size;
  final _Pal palette;

  const _BrandAvatar({required this.size, required this.palette});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette.isDark
              ? [palette.accent, Color.lerp(palette.accent, Colors.black, 0.2)!]
              : [palette.accentSoft, const Color(0xFFFFFFFF)],
        ),
        shape: BoxShape.circle,
        border: Border.all(
          color: palette.accent.withValues(alpha: palette.isDark ? 0.45 : 0.22),
        ),
        boxShadow: [
          BoxShadow(
            color: palette.accent.withValues(alpha: palette.isDark ? 0.28 : 0.16),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(
        Icons.shield_outlined,
        size: size * 0.47,
        color: palette.isDark ? Colors.white : palette.accent,
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool showDot;
  final Color? dotColor;

  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.showDot = false,
    this.dotColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return Tooltip(
      message: tooltip,
      child: _TapScale(
        pressedScale: 0.88,
        hoverLift: true,
        borderRadius: BorderRadius.circular(99),
        rippleColor: p.accent,
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [p.panelTop, p.surface],
            ),
            shape: BoxShape.circle,
            border: Border.all(color: p.divider.withValues(alpha: 0.9)),
            boxShadow: [
              BoxShadow(
                color: p.shadowColor.withValues(alpha: p.isDark ? 0.36 : 0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 19, color: p.ink),
              if (showDot)
                Positioned(
                  right: 9,
                  top: 9,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dotColor ?? p.danger,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.panel, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: (dotColor ?? p.danger).withValues(alpha: 0.55),
                          blurRadius: 6,
                        ),
                      ],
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

class _QuickActionCircle extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback onTap;

  const _QuickActionCircle({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return _TapScale(
      pressedScale: 0.89,
      hoverLift: true,
      rippleColor: accent,
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: SizedBox(
        width: 74,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [p.panelTop, p.panelBottom],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : p.divider.withValues(alpha: 0.9),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color:
                          p.shadowColor.withValues(alpha: p.isDark ? 0.42 : 0.07),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                    BoxShadow(
                      color: accent.withValues(alpha: p.isDark ? 0.12 : 0.06),
                      blurRadius: 12,
                      spreadRadius: -4,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Icon(icon, size: 22, color: p.ink),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _ts(
                  size: 12,
                  weight: FontWeight.w600,
                  color: p.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BorderlessRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final String trailing;
  final Color trailingColor;
  final VoidCallback onTap;

  const _BorderlessRow({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.trailingColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return _TapScale(
      pressedScale: 0.975,
      borderRadius: BorderRadius.circular(15),
      rippleColor: iconColor,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    iconBg,
                    Color.lerp(iconBg, iconColor, 0.08) ?? iconBg,
                  ],
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: iconColor.withValues(alpha: p.isDark ? 0.16 : 0.10),
                ),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: _ts(
                      size: 14.5,
                      weight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _ts(size: 12.5, color: p.inkMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              trailing,
              style: _ts(
                size: 14,
                weight: FontWeight.w700,
                color: trailingColor,
                tabular: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SimpleKeyValue extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool tabular;

  const _SimpleKeyValue({
    required this.label,
    required this.value,
    this.valueColor,
    this.tabular = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return Row(
      children: [
        Text(label, style: _ts(size: 13, color: p.inkMuted)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: _ts(
              size: 13,
              weight: FontWeight.w600,
              color: valueColor ?? p.ink,
              tabular: tabular,
            ),
          ),
        ),
      ],
    );
  }
}

class _PulseDot extends StatefulWidget {
  final Color color;
  final bool animate;
  final double size;

  const _PulseDot({
    required this.color,
    required this.animate,
    this.size = 8,
  });

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _PulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    final disable = MediaQuery.disableAnimationsOf(context);
    if (widget.animate && !disable) {
      if (!_ctrl.isAnimating) _ctrl.repeat(reverse: true);
    } else {
      if (_ctrl.isAnimating) _ctrl.stop();
      _ctrl.value = 1.0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final alpha = widget.animate ? 0.45 + 0.55 * _ctrl.value : 1.0;
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: alpha),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.45 * alpha),
                blurRadius: 8,
                spreadRadius: 1,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Continuously pulsing GPS radar pin for the live map preview.
class _LiveMapPin extends StatefulWidget {
  final Color color;
  const _LiveMapPin({required this.color});

  @override
  State<_LiveMapPin> createState() => _LiveMapPinState();
}

class _LiveMapPinState extends State<_LiveMapPin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.stop();
      _ctrl.value = 0.0;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t1 = _ctrl.value;
        final t2 = (_ctrl.value + 0.5) % 1.0;
        return SizedBox(
          width: 72,
          height: 72,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 14 + t1 * 52,
                height: 14 + t1 * 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.color.withValues(alpha: (1.0 - t1) * 0.48),
                    width: 1.6,
                  ),
                  color: widget.color.withValues(alpha: (1.0 - t1) * 0.14),
                ),
              ),
              Container(
                width: 14 + t2 * 52,
                height: 14 + t2 * 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.color.withValues(alpha: (1.0 - t2) * 0.36),
                    width: 1.2,
                  ),
                ),
              ),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: [
                    BoxShadow(
                      color: widget.color.withValues(alpha: 0.48),
                      blurRadius: 10,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Custom Painters (Ripple, Ambient Light Bleed, Hero Backdrop, Spline Chart)
// ─────────────────────────────────────────────────────────────────────────────

class _TapRipplePainter extends CustomPainter {
  final double progress;
  final Offset center;
  final Color color;
  final BorderRadius borderRadius;

  _TapRipplePainter({
    required this.progress,
    required this.center,
    required this.color,
    required this.borderRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0 || progress >= 1.0) return;

    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(borderRadius.toRRect(rect));

    final maxDx = math.max(center.dx, size.width - center.dx);
    final maxDy = math.max(center.dy, size.height - center.dy);
    final maxRadius = math.sqrt(maxDx * maxDx + maxDy * maxDy) * 1.15;

    final eased = Curves.easeOutQuart.transform(progress);
    final fade = (1.0 - progress) * (1.0 - progress * 0.3);
    final radius = maxRadius * eased;

    canvas.drawCircle(
      center,
      radius,
      Paint()..color = color.withValues(alpha: 0.14 * fade),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: 0.22 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TapRipplePainter old) =>
      old.progress != progress ||
      old.center != center ||
      old.color != color ||
      old.borderRadius != borderRadius;
}

class _LightBleedPainter extends CustomPainter {
  final Color primaryColor;
  final Alignment primaryAlignment;
  final double primaryAlpha;
  final Color secondaryColor;
  final Alignment secondaryAlignment;
  final double secondaryAlpha;
  final Color highlightColor;

  _LightBleedPainter({
    required this.primaryColor,
    required this.primaryAlignment,
    required this.primaryAlpha,
    required this.secondaryColor,
    required this.secondaryAlignment,
    required this.secondaryAlpha,
    required this.highlightColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final maxDim = math.max(size.width, size.height);

    // Primary soft corner light bleed
    if (primaryAlpha > 0.001) {
      final pCenter = Offset(
        (primaryAlignment.x + 1.0) * 0.5 * size.width,
        (primaryAlignment.y + 1.0) * 0.5 * size.height,
      );
      final r1 = maxDim * 0.90;
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: Alignment.center,
            radius: 0.5,
            colors: [
              primaryColor.withValues(alpha: primaryAlpha),
              primaryColor.withValues(alpha: primaryAlpha * 0.32),
              primaryColor.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.45, 1.0],
          ).createShader(Rect.fromCircle(center: pCenter, radius: r1)),
      );
    }

    // Subtle secondary counterbalance tint
    if (secondaryAlpha > 0.001) {
      final sCenter = Offset(
        (secondaryAlignment.x + 1.0) * 0.5 * size.width,
        (secondaryAlignment.y + 1.0) * 0.5 * size.height,
      );
      final r2 = maxDim * 0.85;
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              secondaryColor.withValues(alpha: secondaryAlpha),
              secondaryColor.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: sCenter, radius: r2)),
      );
    }

    // Razor-thin top-edge specular sheen
    canvas.drawLine(
      const Offset(24, 0.6),
      Offset(math.max(24, size.width - 24), 0.6),
      Paint()
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          colors: [
            highlightColor.withValues(alpha: 0.0),
            highlightColor,
            highlightColor.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, size.width, 1.2)),
    );
  }

  @override
  bool shouldRepaint(covariant _LightBleedPainter old) =>
      old.primaryColor != primaryColor ||
      old.primaryAlignment != primaryAlignment ||
      old.primaryAlpha != primaryAlpha ||
      old.secondaryColor != secondaryColor ||
      old.secondaryAlpha != secondaryAlpha ||
      old.highlightColor != highlightColor;
}

class _HeroBackdropPainter extends CustomPainter {
  final Color primaryBleed;
  final Color secondaryBleed;
  final double primaryAlpha;
  final double secondaryAlpha;

  _HeroBackdropPainter({
    required this.primaryBleed,
    required this.secondaryBleed,
    required this.primaryAlpha,
    required this.secondaryAlpha,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final brCenter = Offset(size.width * 0.92, size.height * 0.96);
    final brRadius = math.max(size.width, size.height) * 0.88;

    // Warm copper / status light bleed from bottom-right
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            primaryBleed.withValues(alpha: primaryAlpha),
            primaryBleed.withValues(alpha: primaryAlpha * 0.28),
            Colors.transparent,
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(Rect.fromCircle(center: brCenter, radius: brRadius)),
    );

    // Subtle status light bleed from top-left
    final tlCenter = Offset(size.width * 0.12, size.height * 0.08);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            secondaryBleed.withValues(alpha: secondaryAlpha),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(center: tlCenter, radius: size.width * 0.62),
        ),
    );

    // Ultra-subtle concentric radar contour rings in corner
    final arcPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.045)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (final rad in const [68.0, 108.0, 148.0]) {
      canvas.drawCircle(brCenter, rad, arcPaint);
    }

    // Crisp top specular highlight edge
    canvas.drawLine(
      const Offset(24, 0.8),
      Offset(math.max(24, size.width - 24), 0.8),
      Paint()
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.22),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, 1.2)),
    );
  }

  @override
  bool shouldRepaint(covariant _HeroBackdropPainter old) =>
      old.primaryBleed != primaryBleed ||
      old.secondaryBleed != secondaryBleed ||
      old.primaryAlpha != primaryAlpha ||
      old.secondaryAlpha != secondaryAlpha;
}

class _InterlockingRingsPainter extends CustomPainter {
  final Color leftColor;
  final Color rightColor;

  _InterlockingRingsPainter({
    required this.leftColor,
    required this.rightColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.height / 2 - 2, 10.0);
    final cy = size.height / 2;
    final pLeft = Paint()
      ..color = leftColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    final pRight = Paint()
      ..color = rightColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawCircle(Offset(size.width / 2 - r * 0.58, cy), r, pLeft);
    canvas.drawCircle(Offset(size.width / 2 + r * 0.58, cy), r, pRight);
  }

  @override
  bool shouldRepaint(covariant _InterlockingRingsPainter old) =>
      old.leftColor != leftColor || old.rightColor != rightColor;
}

void _flushSplineSegment(
  Canvas canvas,
  double baseY,
  List<Offset> pts,
  Paint linePaint,
  Paint fillPaint,
) {
  if (pts.isEmpty) return;
  if (pts.length == 1) {
    canvas.drawCircle(pts.first, 3.5, Paint()..color = linePaint.color);
    return;
  }

  final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
  final areaPath = Path()..moveTo(pts.first.dx, pts.first.dy);

  for (int i = 1; i < pts.length; i++) {
    final prev = pts[i - 1];
    final curr = pts[i];
    final midX = (prev.dx + curr.dx) / 2.0;
    linePath.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
    areaPath.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
  }

  areaPath
    ..lineTo(pts.last.dx, baseY)
    ..lineTo(pts.first.dx, baseY)
    ..close();

  canvas.drawPath(areaPath, fillPaint);
  canvas.drawPath(linePath, linePaint);
}

class _SmoothSplinePainter extends CustomPainter {
  final List<double?> values;
  final double minY;
  final double maxY;
  final Color color;
  final double thresholdY;
  final String thresholdLabel;
  final Color labelColor;
  final Color dashColor;
  final Color ringColor;
  final String emptyText;

  _SmoothSplinePainter({
    required this.values,
    required this.minY,
    required this.maxY,
    required this.color,
    required this.thresholdY,
    required this.thresholdLabel,
    required this.labelColor,
    required this.dashColor,
    required this.ringColor,
    required this.emptyText,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const padTop = 18.0;
    const padBottom = 10.0;
    final usableH = math.max(size.height - padTop - padBottom, 1.0);
    final baseY = size.height - padBottom;
    final range = math.max(maxY - minY, 0.001);

    double yFor(double v) =>
        padTop + usableH * (1.0 - ((v - minY) / range).clamp(0.0, 1.0));

    final ty = yFor(thresholdY);
    final dashPaint = Paint()
      ..color = dashColor
      ..strokeWidth = 1.2;
    for (double x = 0; x < size.width; x += 9) {
      canvas.drawLine(
        Offset(x, ty),
        Offset(math.min(x + 4.5, size.width), ty),
        dashPaint,
      );
    }

    final tp = TextPainter(
      text: TextSpan(
        text: thresholdLabel,
        style: _ts(size: 11, color: labelColor, tabular: true),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(size.width - tp.width, math.max(0, ty - tp.height - 4)),
    );

    if (values.isEmpty || values.every((v) => v == null)) {
      final emptyTp = TextPainter(
        text: TextSpan(
          text: emptyText,
          style: _ts(size: 12.5, color: labelColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      emptyTp.paint(
        canvas,
        Offset(
          (size.width - emptyTp.width) / 2,
          (size.height - emptyTp.height) / 2,
        ),
      );
      return;
    }

    final stepX =
        values.length == 1 ? 0.0 : (size.width - 8) / (values.length - 1);

    final linePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.25),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, padTop, size.width, usableH + padBottom))
      ..style = PaintingStyle.fill;

    final segment = <Offset>[];
    Offset? latestPt;

    for (int i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) {
        if (segment.isNotEmpty) {
          _flushSplineSegment(canvas, baseY, segment, linePaint, fillPaint);
          segment.clear();
        }
        continue;
      }
      final x = values.length == 1 ? size.width - 6 : i * stepX + 2;
      final pt = Offset(x, yFor(v));
      segment.add(pt);
      latestPt = pt;
    }
    if (segment.isNotEmpty) {
      _flushSplineSegment(canvas, baseY, segment, linePaint, fillPaint);
    }

    if (latestPt != null) {
      canvas.drawCircle(
        latestPt,
        12,
        Paint()..color = color.withValues(alpha: 0.18),
      );
      canvas.drawCircle(latestPt, 6.2, Paint()..color = color);
      canvas.drawCircle(latestPt, 3.2, Paint()..color = ringColor);
    }
  }

  @override
  bool shouldRepaint(covariant _SmoothSplinePainter old) =>
      old.values != values ||
      old.color != color ||
      old.thresholdY != thresholdY ||
      old.ringColor != ringColor ||
      old.dashColor != dashColor;
}

// ─────────────────────────────────────────────────────────────────────────────
// Location Card (Live Sonar Pin + Soft Depth + 2×2 Stat Tiles)
// ─────────────────────────────────────────────────────────────────────────────

class _LocationTelemetryCard extends StatelessWidget {
  final TelemetryPacket? packet;
  final VoidCallback? onOpenSafeRoute;

  const _LocationTelemetryCard({
    required this.packet,
    this.onOpenSafeRoute,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final pendant = packet?.pendant;
    final online = pendant?.online == true;
    final isDemo = packet?.demoMode == true;
    final lteConnected = online && pendant?.lteConnected == true;
    final gps = pendant?.gps;
    final double? lat = (online && gps != null && gps.fix) ? gps.lat : null;
    final double? lng = (online && gps != null && gps.fix) ? gps.lng : null;
    final hasFix = lat != null && lng != null;

    final statusLabel = !online
        ? 'Offline'
        : hasFix
            ? (isDemo ? 'Demo Fix' : 'GPS Locked')
            : 'No Fix';
    final statusBg = !online
        ? p.surface
        : hasFix
            ? (isDemo ? p.accentSoft : p.sageSoft)
            : p.warningSoft;
    final statusFg = !online
        ? p.inkMuted
        : hasFix
            ? (isDemo ? p.accent : p.sage)
            : p.warning;

    Future<void> copyMapsLink() async {
      if (lat == null || lng == null) return;
      final url =
          'https://maps.google.com/?q=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
      await Clipboard.setData(ClipboardData(text: url));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Copied maps link: $url')),
        );
      }
    }

    return _SurfaceCard(
      bleedColor: hasFix ? (isDemo ? p.accent : p.sage) : p.inkFaint,
      bleedIntensity: hasFix ? 0.95 : 0.35,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Location',
                      style: _ts(
                        size: 15.5,
                        weight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasFix
                          ? (isDemo
                              ? 'Simulated coordinates (Demo Mode)'
                              : 'Latest fix from Safety Pendant')
                          : 'Waiting for GPS fix',
                      style: _ts(size: 12, color: p.inkMuted),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: statusFg.withValues(alpha: online ? 0.18 : 0.06),
                  ),
                ),
                child: Text(
                  statusLabel,
                  style: _ts(
                    size: 11,
                    weight: FontWeight.w700,
                    color: statusFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _TapScale(
            borderRadius: BorderRadius.circular(16),
            pressedScale: 0.975,
            hoverLift: true,
            rippleColor: p.accent,
            onTap: () => _showMapSheet(
              context,
              packet,
              onOpenSafeRoute: onOpenSafeRoute,
            ),
            child: Container(
              height: 152,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: p.divider),
                boxShadow: [
                  BoxShadow(
                    color:
                        p.shadowColor.withValues(alpha: p.isDark ? 0.28 : 0.05),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: p.isDark
                      ? [const Color(0xFF17202B), const Color(0xFF11161E)]
                      : [const Color(0xFFEFF2F6), const Color(0xFFE5EAEF)],
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      painter: _VectorGridMapPainter(
                        gridColor: p.divider,
                        roadColor: p.isDark
                            ? const Color(0xFF232E3C)
                            : const Color(0xFFD5DCE4),
                        ringColor: hasFix ? p.accent : p.inkFaint,
                        hasFix: hasFix,
                      ),
                    ),
                    Center(
                      child: hasFix
                          ? _LiveMapPin(color: p.accent)
                          : Text(
                              online ? 'Acquiring GPS signal...' : 'Offline',
                              style: _ts(
                                size: 12,
                                weight: FontWeight.w600,
                                color: p.inkMuted,
                              ),
                            ),
                    ),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: p.panel.withValues(alpha: 0.90),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: p.divider),
                              boxShadow: [
                                BoxShadow(
                                  color: p.shadowColor.withValues(alpha: 0.08),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              'Tap for details',
                              style: _ts(
                                size: 11,
                                weight: FontWeight.w600,
                                color: p.ink,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (hasFix)
                            _TapScale(
                              borderRadius: BorderRadius.circular(99),
                              pressedScale: 0.92,
                              rippleColor: Colors.white,
                              onTap: copyMapsLink,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5.5,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      p.accent,
                                      Color.lerp(p.accent, p.heroTop, 0.14) ??
                                          p.accent,
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(99),
                                  boxShadow: [
                                    BoxShadow(
                                      color: p.accent.withValues(alpha: 0.36),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  'Copy Maps Link',
                                  style: _ts(
                                    size: 11,
                                    weight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MiniStatTile(
                  label: 'Latitude',
                  value: lat != null ? lat.toStringAsFixed(6) : '—',
                  tabular: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStatTile(
                  label: 'Longitude',
                  value: lng != null ? lng.toStringAsFixed(6) : '—',
                  tabular: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MiniStatTile(
                  label: 'GPS Status',
                  value: statusLabel,
                  valueColor: statusFg,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStatTile(
                  label: '4G Uplink',
                  value: !online
                      ? 'Offline'
                      : (lteConnected ? 'Connected' : 'No signal'),
                  valueColor: lteConnected ? p.sage : p.inkMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool tabular;

  const _MiniStatTile({
    required this.label,
    required this.value,
    this.valueColor,
    this.tabular = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: p.isDark
              ? [const Color(0xFF1C2430), const Color(0xFF171E28)]
              : [const Color(0xFFF3F5F8), const Color(0xFFEBEEF3)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: p.isDark
              ? Colors.white.withValues(alpha: 0.05)
              : p.divider.withValues(alpha: 0.85),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _ts(size: 11, color: p.inkMuted)),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _ts(
              size: 13.5,
              weight: FontWeight.w700,
              color: valueColor ?? p.ink,
              tabular: tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _VectorGridMapPainter extends CustomPainter {
  final Color gridColor;
  final Color roadColor;
  final Color ringColor;
  final bool hasFix;

  _VectorGridMapPainter({
    required this.gridColor,
    required this.roadColor,
    required this.ringColor,
    required this.hasFix,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.72)
      ..strokeWidth = 0.8;

    for (double x = 28; x < size.width; x += 34) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 24; y < size.height; y += 30) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final roadPaint = Paint()
      ..color = roadColor
      ..strokeWidth = 4.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(-10, size.height * 0.72),
      Offset(size.width + 10, size.height * 0.28),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.18, -10),
      Offset(size.width * 0.62, size.height + 10),
      roadPaint..strokeWidth = 2.8,
    );

    final center = Offset(size.width / 2, size.height / 2);
    final ringPaint = Paint()
      ..color = ringColor.withValues(alpha: hasFix ? 0.24 : 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    canvas.drawCircle(center, 34, ringPaint);
    canvas.drawCircle(
      center,
      58,
      ringPaint..color = ringColor.withValues(alpha: hasFix ? 0.12 : 0.08),
    );
  }

  @override
  bool shouldRepaint(covariant _VectorGridMapPainter old) =>
      old.gridColor != gridColor ||
      old.roadColor != roadColor ||
      old.ringColor != ringColor ||
      old.hasFix != hasFix;
}

// ─────────────────────────────────────────────────────────────────────────────
// G-Force & Kinematics Shift Circle (Precision Bezel + State Light Bleed)
// ─────────────────────────────────────────────────────────────────────────────

class _GForceScopeCard extends StatefulWidget {
  final TelemetryPacket? packet;

  /// Optional raw MPU-6050 axes in g-units (plug in once FastAPI + models.dart send them).
  final double? gForceX;
  final double? gForceY;
  final double? gForceMag;

  const _GForceScopeCard({
    required this.packet,
    this.gForceX,
    this.gForceY,
    this.gForceMag,
  });

  @override
  State<_GForceScopeCard> createState() => _GForceScopeCardState();
}

class _GForceScopeCardState extends State<_GForceScopeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweepCtrl;

  @override
  void initState() {
    super.initState();
    _sweepCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    );
  }

  bool get _hasActiveMotionNode {
    final p = widget.packet;
    if (p == null) return false;
    return p.leftWatch.connected || p.rightBand.connected;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSweep();
  }

  @override
  void didUpdateWidget(covariant _GForceScopeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSweep();
  }

  void _syncSweep() {
    final disable = MediaQuery.disableAnimationsOf(context);
    if (_hasActiveMotionNode && !disable) {
      if (!_sweepCtrl.isAnimating) _sweepCtrl.repeat();
    } else {
      if (_sweepCtrl.isAnimating) _sweepCtrl.stop();
    }
  }

  @override
  void dispose() {
    _sweepCtrl.dispose();
    super.dispose();
  }

  (double, String, Offset) _estimateFromMotionFlag(String? flag) {
    final key = (flag ?? 'idle').toLowerCase();
    return switch (key) {
      'impact' => (0.90, 'Impact', const Offset(0.68, -0.52)),
      'defensive_swing' => (0.76, 'Swing', const Offset(-0.62, -0.44)),
      'rapid_shake' => (0.66, 'Rapid Shake', const Offset(0.55, 0.34)),
      'running' => (0.46, 'Running', const Offset(0.32, -0.28)),
      'brisk' => (0.34, 'Brisk', const Offset(0.24, -0.18)),
      'walking' => (0.18, 'Walking', const Offset(0.14, 0.08)),
      _ => (0.0, 'Steady', Offset.zero),
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final pkt = widget.packet;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final active = _hasActiveMotionNode;
    final gx = widget.gForceX;
    final gy = widget.gForceY;
    final gMag = widget.gForceMag;
    final hasRawImu = gx != null && gy != null;

    final leftFlag =
        pkt?.leftWatch.connected == true ? pkt!.leftWatch.motionFlag : null;
    final rightFlag =
        pkt?.rightBand.connected == true ? pkt!.rightBand.motionFlag : null;

    final leftEst = _estimateFromMotionFlag(leftFlag);
    final rightEst = _estimateFromMotionFlag(rightFlag);
    final domEst = rightEst.$1 >= leftEst.$1 ? rightEst : leftEst;

    final Offset targetOffset = !active
        ? Offset.zero
        : (gx != null && gy != null)
            ? Offset(
                (gx / 2.0).clamp(-0.92, 0.92),
                (gy / 2.0).clamp(-0.92, 0.92),
              )
            : domEst.$3;

    final Color scopeColor = !active
        ? p.inkFaint
        : hasRawImu && (gMag ?? 1.0) >= 2.2
            ? p.danger
            : domEst.$1 >= 0.65
                ? p.danger
                : domEst.$1 >= 0.32
                    ? p.warning
                    : p.sage;

    final String pillText = !active
        ? 'Offline'
        : hasRawImu && gMag != null
            ? '${gMag.toStringAsFixed(2)} G'
            : (pkt?.demoMode == true ? 'Est. · Demo' : 'Est. · Motion');

    return _SurfaceCard(
      bleedColor: active ? scopeColor : p.inkFaint,
      bleedIntensity: active ? (domEst.$1 >= 0.65 ? 1.3 : 0.9) : 0.28,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Motion & G-Force',
                      style: _ts(
                        size: 15.5,
                        weight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      !active
                          ? 'No motion nodes connected'
                          : hasRawImu
                              ? 'Live 2-axis acceleration shift'
                              : 'Shift estimated from motion flag',
                      style: _ts(size: 12, color: p.inkMuted),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: !active
                      ? p.surface
                      : scopeColor.withValues(alpha: p.isDark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: scopeColor.withValues(alpha: active ? 0.25 : 0.08),
                  ),
                ),
                child: Text(
                  pillText,
                  style: _ts(
                    size: 11,
                    weight: FontWeight.w700,
                    color: scopeColor,
                    tabular: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Center(
            child: Container(
              width: 218,
              height: 218,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.25, -0.3),
                  radius: 0.95,
                  colors: p.isDark
                      ? [const Color(0xFF1E2633), const Color(0xFF11161F)]
                      : [const Color(0xFFFFFFFF), const Color(0xFFE7ECF2)],
                ),
                boxShadow: [
                  BoxShadow(
                    color:
                        p.shadowColor.withValues(alpha: p.isDark ? 0.50 : 0.09),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                  if (active)
                    BoxShadow(
                      color: scopeColor.withValues(
                        alpha: p.isDark ? 0.16 : 0.09,
                      ),
                      blurRadius: 26,
                      spreadRadius: -6,
                    ),
                ],
              ),
              padding: const EdgeInsets.all(6),
              child: TweenAnimationBuilder<Offset>(
                tween: Tween<Offset>(begin: Offset.zero, end: targetOffset),
                duration: disableAnim
                    ? Duration.zero
                    : const Duration(milliseconds: 380),
                curve: Curves.easeOutCubic,
                builder: (context, animatedOffset, _) {
                  return AnimatedBuilder(
                    animation: _sweepCtrl,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _GForceScopePainter(
                          sweepAngle: _sweepCtrl.value * math.pi * 2,
                          dotOffset: animatedOffset,
                          showSweep: active && !disableAnim,
                          showDot: active,
                          accent: scopeColor,
                          dotColor: p.accent,
                          surfaceColor: p.isDark
                              ? const Color(0xFF141A24)
                              : const Color(0xFFF3F6F9),
                          ringColor: p.divider,
                          centerDotRing: p.panel,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _MiniStatTile(
                  label: 'Smartwatch Motion',
                  value: pkt?.leftWatch.connected == true
                      ? _humanMotion(leftFlag)
                      : 'Offline',
                  valueColor:
                      pkt?.leftWatch.connected == true ? p.ink : p.inkMuted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStatTile(
                  label: 'Safety Band Motion',
                  value: pkt?.rightBand.connected == true
                      ? _humanMotion(rightFlag)
                      : 'Offline',
                  valueColor:
                      pkt?.rightBand.connected == true ? p.ink : p.inkMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GForceScopePainter extends CustomPainter {
  final double sweepAngle;
  final Offset dotOffset;
  final bool showSweep;
  final bool showDot;
  final Color accent;
  final Color dotColor;
  final Color surfaceColor;
  final Color ringColor;
  final Color centerDotRing;

  _GForceScopePainter({
    required this.sweepAngle,
    required this.dotOffset,
    required this.showSweep,
    required this.showDot,
    required this.accent,
    required this.dotColor,
    required this.surfaceColor,
    required this.ringColor,
    required this.centerDotRing,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2 - 4;
    final circleRect = Rect.fromCircle(center: center, radius: r);

    // Soft radial recessed dial disc
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.2, -0.25),
          colors: [
            Color.lerp(surfaceColor, Colors.white, 0.06) ?? surfaceColor,
            surfaceColor,
          ],
        ).createShader(circleRect),
    );

    // Rotating translucent sweep wedge
    if (showSweep) {
      const wedge = 1.05;
      final rect = Rect.fromCircle(center: Offset.zero, radius: r);
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(sweepAngle);
      canvas.drawArc(
        rect,
        0.0,
        wedge,
        true,
        Paint()
          ..shader = SweepGradient(
            startAngle: 0.0,
            endAngle: wedge,
            colors: [
              accent.withValues(alpha: 0.0),
              accent.withValues(alpha: 0.24),
            ],
          ).createShader(rect),
      );
      canvas.restore();
    }

    // Concentric solid + dashed rings
    final solidRing = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawCircle(center, r, solidRing);
    canvas.drawCircle(
      center,
      r * 0.66,
      solidRing..color = accent.withValues(alpha: 0.30),
    );

    _drawDashedCircle(
      canvas,
      center,
      r * 0.36,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );

    // Crisp outer degree ticks (12 precision bezel marks)
    final tickPaint = Paint()
      ..color = ringColor
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 12; i++) {
      final angle = i * (math.pi * 2 / 12);
      final isMajor = i % 3 == 0;
      final innerR = r - (isMajor ? 9.0 : 5.0);
      canvas.drawLine(
        Offset(center.dx + math.cos(angle) * innerR,
            center.dy + math.sin(angle) * innerR),
        Offset(center.dx + math.cos(angle) * (r - 1.0),
            center.dy + math.sin(angle) * (r - 1.0)),
        tickPaint,
      );
    }

    // Perpendicular crosshairs
    final crossPaint = Paint()
      ..color = ringColor.withValues(alpha: 0.85)
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(center.dx - r, center.dy),
      Offset(center.dx + r, center.dy),
      crossPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - r),
      Offset(center.dx, center.dy + r),
      crossPaint,
    );

    // Shifting G-force / motion indicator dot
    if (showDot) {
      final dotPos = Offset(
        center.dx + dotOffset.dx * (r - 16),
        center.dy + dotOffset.dy * (r - 16),
      );

      if (dotOffset.distance > 0.05) {
        canvas.drawLine(
          center,
          dotPos,
          Paint()
            ..color = dotColor.withValues(alpha: 0.38)
            ..strokeWidth = 1.6,
        );
      }

      canvas.drawCircle(
        dotPos,
        15,
        Paint()..color = dotColor.withValues(alpha: 0.14),
      );
      canvas.drawCircle(
        dotPos,
        10.5,
        Paint()..color = dotColor.withValues(alpha: 0.25),
      );
      canvas.drawCircle(dotPos, 7.2, Paint()..color = centerDotRing);
      canvas.drawCircle(dotPos, 4.8, Paint()..color = dotColor);
    }
  }

  void _drawDashedCircle(
    Canvas canvas,
    Offset center,
    double radius,
    Paint paint,
  ) {
    const dashes = 28;
    final step = (math.pi * 2) / dashes;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (int i = 0; i < dashes; i++) {
      canvas.drawArc(rect, i * step, step * 0.52, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GForceScopePainter old) =>
      old.sweepAngle != sweepAngle ||
      old.dotOffset != dotOffset ||
      old.showSweep != showSweep ||
      old.showDot != showDot ||
      old.accent != accent ||
      old.dotColor != dotColor ||
      old.surfaceColor != surfaceColor ||
      old.ringColor != ringColor ||
      old.centerDotRing != centerDotRing;
}

// ─────────────────────────────────────────────────────────────────────────────
// Formatting Helpers
// ─────────────────────────────────────────────────────────────────────────────

String _humanMotion(String? flag) {
  if (flag == null || flag.isEmpty) return '—';
  return flag
      .split('_')
      .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

String _humanTrigger(String raw) => switch (raw) {
      'heart_rate_spike' => 'HR Spike',
      'elevated_heart_rate' => 'Elevated HR',
      'gsr_stress_spike' => 'GSR Stress',
      'audio_keyword' => 'Audio Keyword',
      'distress_audio' => 'Distress Audio',
      'rapid_motion' => 'Rapid Motion',
      _ => _humanMotion(raw),
    };

String _formatCoords(PendantData? pendant) {
  if (pendant == null || !pendant.online) return '—';
  final g = pendant.gps;
  if (!g.fix || g.lat == null || g.lng == null) return 'No fix';
  final ns = g.lat! >= 0 ? 'N' : 'S';
  final ew = g.lng! >= 0 ? 'E' : 'W';
  return '${g.lat!.abs().toStringAsFixed(4)}° $ns, ${g.lng!.abs().toStringAsFixed(4)}° $ew';
}

String _fmtTime(String iso, {bool full = false}) {
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return iso;
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final ss = dt.second.toString().padLeft(2, '0');
  if (!full) return '$hh:$mm:$ss';
  final mo = dt.month.toString().padLeft(2, '0');
  final da = dt.day.toString().padLeft(2, '0');
  return '${dt.year}-$mo-$da $hh:$mm:$ss';
}
