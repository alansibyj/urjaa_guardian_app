import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'providers.dart';

void main() {
  runApp(const ProviderScope(child: UrjaaApp()));
}

class _Palette {
  static const bg = Color(0xFFF6F5F1);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE5E3DC);
  static const ink = Color(0xFF1B1C1E);
  static const muted = Color(0xFF62656C);

  static const normalFg = Color(0xFF1E6B4B);
  static const normalBg = Color(0xFFE7F4EE);
  static const elevatedFg = Color(0xFF9A5B00);
  static const elevatedBg = Color(0xFFFEF3E1);
  static const alertFg = Color(0xFFB42318);
  static const alertBg = Color(0xFFFDECEC);
  static const demoFg = Color(0xFF2F48B0);
  static const demoBg = Color(0xFFEDF1FF);
  static const offlineFg = Color(0xFF555961);
  static const offlineBg = Color(0xFFECECE8);
}

class UrjaaApp extends StatelessWidget {
  const UrjaaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'URJAA Guardian',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: _Palette.bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _Palette.normalFg,
          surface: _Palette.bg,
        ),
        fontFamily: 'Segoe UI',
      ),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final telemetry = ref.watch(telemetryProvider);
    final packet = telemetry.packet;
    final url = ref.watch(backendUrlProvider);

    final pages = [
      const DashboardPage(),
      const MonitoringPage(),
      const HistoryPage(),
      const SettingsPage(),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;

        final headerBadge = packet == null
            ? const _Pill(
                label: 'Offline',
                fg: _Palette.offlineFg,
                bg: _Palette.offlineBg,
              )
            : _Pill(
                label: packet.demoMode ? 'DEMO MODE' : 'LIVE MODE',
                fg: packet.demoMode ? _Palette.demoFg : _Palette.normalFg,
                bg: packet.demoMode ? _Palette.demoBg : _Palette.normalBg,
              );

        final bodyColumn = Column(
          children: [
            if (!telemetry.wsConnected)
              _BannerStrip(
                bg: _Palette.elevatedBg,
                fg: _Palette.elevatedFg,
                icon: Icons.wifi_off,
                text: telemetry.error ?? 'Connecting to $url ...',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(telemetryProvider),
              ),
            if (packet != null && packet.systemState == 'alert')
              _BannerStrip(
                bg: _Palette.alertBg,
                fg: _Palette.alertFg,
                icon: Icons.warning_amber_rounded,
                text:
                    'ALERT ACTIVE — Risk score ${(packet.fusionScore * 100).round()}%${packet.demoMode ? ' (Simulated)' : ''}',
                actionLabel: 'History',
                onAction: () {
                  ref.invalidate(eventsProvider);
                  setState(() => _selectedIndex = 2);
                },
              ),
            Expanded(child: pages[_selectedIndex]),
          ],
        );

        return Scaffold(
          appBar: AppBar(
            backgroundColor: _Palette.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: _Palette.border),
            ),
            title: const Row(
              children: [
                Icon(Icons.shield_outlined, color: _Palette.normalFg, size: 22),
                SizedBox(width: 10),
                Text(
                  'URJAA',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    fontSize: 18,
                    color: _Palette.ink,
                  ),
                ),
                SizedBox(width: 8),
                Text(
                  'Tri-Node Console',
                  style: TextStyle(
                    fontWeight: FontWeight.w400,
                    fontSize: 13,
                    color: _Palette.muted,
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(child: headerBadge),
              ),
            ],
          ),
          body: wide
              ? Row(
                  children: [
                    NavigationRail(
                      backgroundColor: _Palette.surface,
                      selectedIndex: _selectedIndex,
                      onDestinationSelected: (i) {
                        if (i == 2) ref.invalidate(eventsProvider);
                        setState(() => _selectedIndex = i);
                      },
                      labelType: NavigationRailLabelType.all,
                      indicatorColor: _Palette.normalBg,
                      destinations: const [
                        NavigationRailDestination(
                          icon: Icon(Icons.dashboard_outlined),
                          selectedIcon:
                              Icon(Icons.dashboard, color: _Palette.normalFg),
                          label: Text('Dashboard'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.monitor_heart_outlined),
                          selectedIcon: Icon(Icons.monitor_heart,
                              color: _Palette.normalFg),
                          label: Text('Monitor'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.history),
                          selectedIcon:
                              Icon(Icons.history, color: _Palette.normalFg),
                          label: Text('History'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.settings_outlined),
                          selectedIcon:
                              Icon(Icons.settings, color: _Palette.normalFg),
                          label: Text('Settings'),
                        ),
                      ],
                    ),
                    const VerticalDivider(width: 1, color: _Palette.border),
                    Expanded(child: bodyColumn),
                  ],
                )
              : bodyColumn,
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  backgroundColor: _Palette.surface,
                  indicatorColor: _Palette.normalBg,
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (i) {
                    if (i == 2) ref.invalidate(eventsProvider);
                    setState(() => _selectedIndex = i);
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.dashboard_outlined),
                      label: 'Dashboard',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.monitor_heart_outlined),
                      label: 'Monitor',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.history),
                      label: 'History',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.settings_outlined),
                      label: 'Settings',
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetry = ref.watch(telemetryProvider);
    final packet = telemetry.packet;

    if (packet == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _StudioCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.sensors_off, size: 36, color: _Palette.muted),
                const SizedBox(height: 12),
                const Text(
                  'Waiting for URJAA backend',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: _Palette.ink),
                ),
                const SizedBox(height: 6),
                Text(
                  'Make sure FastAPI is running on ${ref.watch(backendUrlProvider)} (or update the URL in Settings).',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: _Palette.muted),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final (stateFg, stateBg, stateLabel) = _stateColors(packet.systemState);
    final healthLabel = switch (packet.dataHealth) {
      'simulated' => 'Simulated Data',
      'live' => 'All 3 Nodes Live',
      'partial' => 'Partial Sensors Live',
      'waiting_for_sensors' => 'Waiting for Hardware',
      _ => packet.dataHealth,
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StudioCard(
                child: Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Data Source Mode',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _Palette.muted),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          healthLabel,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: _Palette.ink),
                        ),
                      ],
                    ),
                    SegmentedButton<AppMode>(
                      segments: const [
                        ButtonSegment(
                          value: AppMode.demo,
                          label: Text('Demo'),
                          icon: Icon(Icons.science_outlined),
                        ),
                        ButtonSegment(
                          value: AppMode.live,
                          label: Text('Live'),
                          icon: Icon(Icons.sensors),
                        ),
                      ],
                      selected: {packet.mode},
                      onSelectionChanged: telemetry.isSwitchingMode
                          ? null
                          : (selection) async {
                              try {
                                await ref
                                    .read(telemetryProvider.notifier)
                                    .setMode(selection.first);
                                ref.invalidate(eventsProvider);
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('$e')),
                                  );
                                }
                              }
                            },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _StudioCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Sensor Fusion Risk',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _Palette.muted),
                        ),
                        _Pill(label: stateLabel, fg: stateFg, bg: stateBg),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          packet.fusionScore.toStringAsFixed(2),
                          style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              color: _Palette.ink),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          '/ 1.00',
                          style: TextStyle(fontSize: 15, color: _Palette.muted),
                        ),
                        const Spacer(),
                        Text(
                          'Updated ${_fmtTime(packet.timestampIso)}',
                          style: const TextStyle(
                              fontSize: 12, color: _Palette.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: packet.fusionScore.clamp(0.0, 1.0),
                      minHeight: 8,
                      color: stateFg,
                      backgroundColor: _Palette.offlineBg,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    const SizedBox(height: 16),
                    if (packet.demoMode)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'Simulate:',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: _Palette.muted),
                          ),
                          _ScenarioButton(
                            label: 'Normal',
                            enabled: !telemetry.isSwitchingMode,
                            onTap: () => _triggerScenario(context, ref, 'normal'),
                          ),
                          _ScenarioButton(
                            label: 'Elevated',
                            enabled: !telemetry.isSwitchingMode,
                            onTap: () =>
                                _triggerScenario(context, ref, 'elevated'),
                          ),
                          _ScenarioButton(
                            label: 'Alert',
                            enabled: !telemetry.isSwitchingMode,
                            destructive: true,
                            onTap: () => _triggerScenario(context, ref, 'alert'),
                          ),
                        ],
                      )
                    else
                      const Text(
                        'Simulated triggers are locked while Live Mode is active.',
                        style: TextStyle(fontSize: 12, color: _Palette.muted),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: 298,
                    child: _NodeCard(
                      title: 'Pendant Hub',
                      subtitle: 'Pi Zero 2 W · 4G · GPS · Audio',
                      online: packet.pendant.online,
                      rows: [
                        ('Battery', _fmtInt(packet.pendant.batteryPct, suffix: '%')),
                        (
                          '4G LTE',
                          packet.pendant.online
                              ? (packet.pendant.lteConnected
                                  ? 'Connected'
                                  : 'Offline')
                              : '—'
                        ),
                        ('GPS', _fmtCoords(packet.pendant.gps)),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 298,
                    child: _NodeCard(
                      title: 'Left Smartwatch',
                      subtitle: 'M5Stack StopWatch · MAX30102 · GSR',
                      online: packet.leftWatch.connected,
                      rows: [
                        (
                          'Battery',
                          _fmtInt(packet.leftWatch.batteryPct, suffix: '%')
                        ),
                        (
                          'Heart Rate',
                          _fmtDouble(packet.leftWatch.heartRateBpm, suffix: ' BPM')
                        ),
                        (
                          'GSR Raw',
                          _fmtInt(packet.leftWatch.gsrRaw)
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 298,
                    child: _NodeCard(
                      title: 'Right Defense Band',
                      subtitle: 'XIAO ESP32-S3 · MPU-6050 · Cutoff',
                      online: packet.rightBand.connected,
                      rows: [
                        (
                          'Battery',
                          _fmtInt(packet.rightBand.batteryPct, suffix: '%')
                        ),
                        (
                          'Motion',
                          packet.rightBand.motionFlag ?? '—'
                        ),
                        (
                          'Safety Cutoff',
                          packet.rightBand.connected
                              ? (packet.rightBand.cutoffSwitchOn
                                  ? 'SWITCH ON'
                                  : 'Locked OFF')
                              : '—'
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _triggerScenario(
    BuildContext context,
    WidgetRef ref,
    String scenario,
  ) async {
    try {
      await ref.read(telemetryProvider.notifier).setScenario(scenario);
      if (scenario == 'alert') {
        ref.invalidate(eventsProvider);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    }
  }
}

class MonitoringPage extends ConsumerWidget {
  const MonitoringPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packet = ref.watch(telemetryProvider).packet;
    if (packet == null) {
      return const Center(
        child: Text(
          'No live stream yet.',
          style: TextStyle(color: _Palette.muted),
        ),
      );
    }

    final left = packet.leftWatch;
    final right = packet.rightBand;
    final audio = packet.pendant.audio;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              SizedBox(
                width: 298,
                child: _MetricCard(
                  icon: Icons.favorite_outline,
                  label: 'Heart Rate',
                  value: _fmtDouble(left.heartRateBpm, suffix: ' BPM'),
                  detail: 'SpO2: ${_fmtDouble(left.spo2Pct, suffix: '%')}',
                ),
              ),
              SizedBox(
                width: 298,
                child: _MetricCard(
                  icon: Icons.water_drop_outlined,
                  label: 'EDA / GSR Stress',
                  value: left.stressScore == null
                      ? '—'
                      : '${(left.stressScore! * 100).round()}%',
                  detail: 'Raw ADC: ${_fmtInt(left.gsrRaw)}',
                ),
              ),
              SizedBox(
                width: 298,
                child: _MetricCard(
                  icon: Icons.mic_outlined,
                  label: 'Offline Audio',
                  value: audio.confidence == null
                      ? '—'
                      : '${(audio.confidence! * 100).round()}%',
                  detail:
                      'Detector: ${audio.detector} · Keyword: ${audio.keywordHit ? 'HIT' : 'No'}',
                ),
              ),
              SizedBox(
                width: 298,
                child: _MetricCard(
                  icon: Icons.back_hand_outlined,
                  label: 'Left Wrist Motion',
                  value: left.motionFlag ?? '—',
                  detail: left.connected ? 'Streaming' : 'Node offline',
                ),
              ),
              SizedBox(
                width: 298,
                child: _MetricCard(
                  icon: Icons.front_hand_outlined,
                  label: 'Right Wrist Motion',
                  value: right.motionFlag ?? '—',
                  detail:
                      'Armed: ${right.connected ? (right.armed ? 'YES' : 'No') : '—'}',
                ),
              ),
              SizedBox(
                width: 298,
                child: _MetricCard(
                  icon: Icons.location_on_outlined,
                  label: 'GPS Coordinates',
                  value: packet.pendant.gps.fix ? 'Locked' : 'No Fix',
                  detail: _fmtCoords(packet.pendant.gps),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HistoryPage extends ConsumerWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(eventsFilterProvider);
    final eventsAsync = ref.watch(eventsProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final entry in const [
                        ('all', 'All'),
                        ('demo', 'Demo'),
                        ('live', 'Live'),
                      ])
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: filter == entry.$1,
                          onSelected: (_) => ref
                              .read(eventsFilterProvider.notifier)
                              .setFilter(entry.$1),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => ref.invalidate(eventsProvider),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Refresh'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          try {
                            final deleted = await ref
                                .read(apiServiceProvider)
                                .clearDemoEvents();
                            ref.invalidate(eventsProvider);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content:
                                        Text('Cleared $deleted demo event(s).')),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('$e')),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Clear demo'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: eventsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(
                    child: Text('Failed to load events: $err',
                        style: const TextStyle(color: _Palette.alertFg)),
                  ),
                  data: (events) {
                    if (events.isEmpty) {
                      return const Center(
                        child: Text(
                          'No logged alerts for this filter.',
                          style: TextStyle(color: _Palette.muted),
                        ),
                      );
                    }
                    return ListView.separated(
                      itemCount: events.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final ev = events[index];
                        return _StudioCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _Pill(
                                    label: ev.severity.toUpperCase(),
                                    fg: _Palette.alertFg,
                                    bg: _Palette.alertBg,
                                  ),
                                  _Pill(
                                    label: ev.demoMode ? 'DEMO' : 'LIVE',
                                    fg: ev.demoMode
                                        ? _Palette.demoFg
                                        : _Palette.normalFg,
                                    bg: ev.demoMode
                                        ? _Palette.demoBg
                                        : _Palette.normalBg,
                                  ),
                                  Text(
                                    'Score ${ev.fusionScore.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: _Palette.ink),
                                  ),
                                  Text(
                                    _fmtTime(ev.timestampIso, full: true),
                                    style: const TextStyle(
                                        fontSize: 12, color: _Palette.muted),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Triggers: ${ev.triggerSources.isEmpty ? 'None' : ev.triggerSources.join(', ')}',
                                style: const TextStyle(
                                    fontSize: 13, color: _Palette.ink),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'HR ${_fmtDouble(ev.heartRateBpm, suffix: ' BPM')} · GSR ${_fmtInt(ev.gsrRaw)} · Audio ${ev.audioConfidence == null ? '—' : '${(ev.audioConfidence! * 100).round()}%'} · SMS ${ev.smsSent ? 'Sent' : 'Pending'}',
                                style: const TextStyle(
                                    fontSize: 12, color: _Palette.muted),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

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

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsProvider);

    settingsAsync.whenData((s) {
      if (!_hydrated) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_hydrated) {
            setState(() => _hydrate(s));
          }
        });
      }
    });

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StudioCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Backend Connection',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: _Palette.ink),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Use http://localhost:8000 on this laptop, or swap in the Raspberry Pi IP (e.g. http://192.168.1.42:8000) later.',
                      style: TextStyle(fontSize: 12, color: _Palette.muted),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _urlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Backend Base URL',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () {
                        ref
                            .read(backendUrlProvider.notifier)
                            .setUrl(_urlCtrl.text);
                        _hydrated = false;
                        ref.invalidate(settingsProvider);
                        ref.invalidate(eventsProvider);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text(
                                  'Connecting to ${ref.read(backendUrlProvider)}')),
                        );
                      },
                      child: const Text('Apply URL & Reconnect'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _StudioCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Fusion & Sensor Calibration',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _Palette.ink),
                        ),
                        IconButton(
                          tooltip: 'Reload from backend',
                          onPressed: () {
                            _hydrated = false;
                            ref.invalidate(settingsProvider);
                          },
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (settingsAsync.isLoading && !_hydrated)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (settingsAsync.hasError && !_hydrated)
                      Text(
                        'Could not load settings from backend: ${settingsAsync.error}',
                        style: const TextStyle(
                            fontSize: 13, color: _Palette.alertFg),
                      )
                    else ...[
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _numField('HR Elevated (BPM)', _hrElevCtrl),
                          _numField('HR Alert (BPM)', _hrAlertCtrl),
                          _numField('GSR Baseline ADC', _gsrBaseCtrl),
                          _numField('GSR Alert Delta', _gsrDeltaCtrl),
                          _numField('Elevated Score (0–1)', _elevThreshCtrl),
                          _numField('Alert Score (0–1)', _alertThreshCtrl),
                          _numField('Audio Alert Conf (0–1)', _audioConfCtrl),
                          _numField('Node Timeout (sec)', _timeoutCtrl),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('GSR rises with stress',
                            style: TextStyle(fontSize: 14)),
                        subtitle: const Text(
                          'Turn off if raw ADC drops when skin becomes damp.',
                          style: TextStyle(fontSize: 12, color: _Palette.muted),
                        ),
                        value: _gsrIncreases,
                        onChanged: (v) => setState(() => _gsrIncreases = v),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _saving ? null : _saveSettings,
                        child: Text(_saving ? 'Saving...' : 'Save Settings'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _numField(String label, TextEditingController controller) {
    return SizedBox(
      width: 196,
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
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
      final saved =
          await ref.read(apiServiceProvider).updateSettings(parsed);
      if (mounted) {
        setState(() {
          _hydrate(saved);
          _saving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Settings saved to backend.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    }
  }
}

class _StudioCard extends StatelessWidget {
  final Widget child;
  const _StudioCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _Palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _Palette.border),
      ),
      child: child,
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Color fg;
  final Color bg;
  const _Pill({required this.label, required this.fg, required this.bg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _BannerStrip extends StatelessWidget {
  final Color bg;
  final Color fg;
  final IconData icon;
  final String text;
  final String actionLabel;
  final VoidCallback onAction;

  const _BannerStrip({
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
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: fg, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                  color: fg, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            onPressed: onAction,
            child: Text(actionLabel, style: TextStyle(color: fg)),
          ),
        ],
      ),
    );
  }
}

class _NodeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool online;
  final List<(String, String)> rows;

  const _NodeCard({
    required this.title,
    required this.subtitle,
    required this.online,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    return _StudioCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: _Palette.ink),
                ),
              ),
              _Pill(
                label: online ? 'ONLINE' : 'OFFLINE',
                fg: online ? _Palette.normalFg : _Palette.offlineFg,
                bg: online ? _Palette.normalBg : _Palette.offlineBg,
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(subtitle,
              style: const TextStyle(fontSize: 11, color: _Palette.muted)),
          const SizedBox(height: 12),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(row.$1,
                      style:
                          const TextStyle(fontSize: 13, color: _Palette.muted)),
                  Text(row.$2,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _Palette.ink)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String detail;

  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return _StudioCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: _Palette.muted),
              const SizedBox(width: 8),
              Text(label,
                  style: const TextStyle(fontSize: 13, color: _Palette.muted)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
                fontSize: 24, fontWeight: FontWeight.w700, color: _Palette.ink),
          ),
          const SizedBox(height: 4),
          Text(detail,
              style: const TextStyle(fontSize: 12, color: _Palette.muted)),
        ],
      ),
    );
  }
}

class _ScenarioButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final bool destructive;
  final VoidCallback onTap;

  const _ScenarioButton({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: enabled ? onTap : null,
      style: destructive
          ? OutlinedButton.styleFrom(
              foregroundColor: _Palette.alertFg,
              side: const BorderSide(color: _Palette.alertFg),
            )
          : null,
      child: Text(label),
    );
  }
}

(Color, Color, String) _stateColors(String state) => switch (state) {
      'alert' => (_Palette.alertFg, _Palette.alertBg, 'ALERT'),
      'elevated' => (_Palette.elevatedFg, _Palette.elevatedBg, 'ELEVATED'),
      _ => (_Palette.normalFg, _Palette.normalBg, 'NORMAL'),
    };

String _fmtInt(int? v, {String suffix = ''}) => v == null ? '—' : '$v$suffix';

String _fmtDouble(double? v, {int decimals = 0, String suffix = ''}) =>
    v == null ? '—' : '${v.toStringAsFixed(decimals)}$suffix';

String _fmtCoords(GpsData g) {
  if (!g.fix || g.lat == null || g.lng == null) return 'No fix';
  return '${g.lat!.toStringAsFixed(4)}, ${g.lng!.toStringAsFixed(4)}';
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
