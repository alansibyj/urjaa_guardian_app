import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class _NavColors {
  static const canvas = Color(0xFFEFECE6);
  static const surface = Color(0xFFF7F5F0);
  static const sage = Color(0xFF2E7D67);
  static const amber = Color(0xFFD97706);
  static const coral = Color(0xFFD95343);
  static const ink = Color(0xFF1F2321);
  static const muted = Color(0xFF666B68);
}

class NavStep {
  final int index;
  final String instruction;
  final String street;
  final int distanceM;
  final int durationS;
  final String maneuver;
  final int coordIndex;

  const NavStep({
    required this.index,
    required this.instruction,
    required this.street,
    required this.distanceM,
    required this.durationS,
    required this.maneuver,
    required this.coordIndex,
  });

  factory NavStep.fromJson(Map<String, dynamic> json, int maxCoordIdx) {
    final rawIdx = (json['coord_index'] as num?)?.toInt() ?? 0;
    return NavStep(
      index: (json['index'] as num?)?.toInt() ?? 0,
      instruction: (json['instruction'] as String? ?? 'Continue ahead').trim(),
      street: (json['street'] as String? ?? '').trim(),
      distanceM: (json['distance_m'] as num?)?.round() ?? 0,
      durationS: (json['duration_s'] as num?)?.round() ?? 0,
      maneuver: (json['maneuver'] as String? ?? 'straight').trim(),
      coordIndex: rawIdx.clamp(0, math.max(0, maxCoordIdx)),
    );
  }

  /// Fallback if the backend only returned plain `instructions` strings.
  static List<NavStep> fromFallbackInstructions(
    List<String> instructions,
    int pointCount,
  ) {
    if (instructions.isEmpty || pointCount < 2) return const [];
    final out = <NavStep>[];
    for (var i = 0; i < instructions.length; i++) {
      final frac = instructions.length == 1
          ? 0.0
          : i / (instructions.length - 1);
      final idx = (frac * (pointCount - 1)).round().clamp(0, pointCount - 1);
      out.add(
        NavStep(
          index: i,
          instruction: instructions[i],
          street: '',
          distanceM: 0,
          durationS: 0,
          maneuver: _inferManeuver(instructions[i]),
          coordIndex: idx,
        ),
      );
    }
    return out;
  }

  static String _inferManeuver(String text) {
    final t = text.toLowerCase();
    if (t.contains('u-turn') || t.contains('uturn')) return 'uturn';
    if (t.contains('sharp left')) return 'sharp_left';
    if (t.contains('slight left') || t.contains('keep left')) {
      return 'slight_left';
    }
    if (t.contains('left')) return 'left';
    if (t.contains('sharp right')) return 'sharp_right';
    if (t.contains('slight right') || t.contains('keep right')) {
      return 'slight_right';
    }
    if (t.contains('right')) return 'right';
    if (t.contains('roundabout') || t.contains('rotary')) return 'roundabout';
    if (t.contains('arrive') || t.contains('destination')) return 'arrive';
    return 'straight';
  }
}

typedef NavStepMap = Map<String, dynamic>;

class SafeRouteNavPage extends StatefulWidget {
  final List<LatLng> points;
  final List<NavStepMap> rawSteps;
  final List<String> fallbackInstructions;
  final String destinationLabel;
  final String routeLabel;
  final int safetyScore;
  final int totalDistanceM;
  final int totalDurationS;
  final Future<void> Function(String text)? onSpeak;
  final VoidCallback? onHelpNearby;
  final VoidCallback? onSos;
  final bool autoStartSimulation;

  const SafeRouteNavPage({
    super.key,
    required this.points,
    this.rawSteps = const [],
    this.fallbackInstructions = const [],
    required this.destinationLabel,
    required this.routeLabel,
    required this.safetyScore,
    required this.totalDistanceM,
    required this.totalDurationS,
    this.onSpeak,
    this.onHelpNearby,
    this.onSos,
    this.autoStartSimulation = false,
  });

  @override
  State<SafeRouteNavPage> createState() => _SafeRouteNavPageState();
}

class _SafeRouteNavPageState extends State<SafeRouteNavPage> {
  static const _distanceCalc = Distance();

  late final MapController _mapController;
  late final List<LatLng> _pts;
  late final List<double> _cumDistM;
  late final List<NavStep> _steps;
  late final double _totalPolyDistM;
  late final double _avgSpeedMps;

  StreamSubscription<Position>? _gpsSub;
  Timer? _simTimer;

  LatLng? _currentPos;
  double _headingDeg = 0;
  int _nearestSegIdx = 0;
  int _activeStepIdx = 0;
  double _alongM = 0;
  double _distanceToNextTurnM = 0;
  double _remainingDistM = 0;
  double _offRouteDistM = 0;

  bool _followUser = true;
  bool _simulating = false;
  bool _simFast = true; // 8x speed for quick laptop/demo walkthroughs
  bool _muted = false;
  bool _arrived = false;
  String? _statusHint;

  final Set<int> _spokenStep = <int>{};
  final Set<int> _spokenApproach = <int>{};
  bool _spokenArrival = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _pts = widget.points.length >= 2
        ? widget.points
        : [const LatLng(22.5726, 88.3639), const LatLng(22.5726, 88.3639)];

    _cumDistM = List<double>.filled(_pts.length, 0);
    for (var i = 1; i < _pts.length; i++) {
      _cumDistM[i] =
          _cumDistM[i - 1] + _distanceCalc.as(LengthUnit.Meter, _pts[i - 1], _pts[i]);
    }
    _totalPolyDistM = math.max(1.0, _cumDistM.last);

    final rawSpeed = widget.totalDistanceM / math.max(1, widget.totalDurationS);
    _avgSpeedMps = rawSpeed.clamp(0.8, 1.8);

    final maxIdx = _pts.length - 1;
    if (widget.rawSteps.isNotEmpty) {
      _steps = widget.rawSteps
          .map((s) => NavStep.fromJson(s, maxIdx))
          .toList()
        ..sort((a, b) => a.coordIndex.compareTo(b.coordIndex));
    } else {
      _steps = NavStep.fromFallbackInstructions(
        widget.fallbackInstructions,
        _pts.length,
      );
    }

    _currentPos = _pts.first;
    _headingDeg = _bearingDeg(_pts.first, _pts[1]);
    _remainingDistM = _totalPolyDistM;
    _updateProgressFor(_currentPos!, moveMap: false);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_steps.isNotEmpty) {
        _speakOnce(_steps.first.index, 'Starting navigation. ${_steps.first.instruction}');
      }
      if (widget.autoStartSimulation) {
        _startSimulation();
      } else {
        _startLiveGps();
      }
    });
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    _simTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Color get _routeColor {
    if (widget.safetyScore >= 70) return _NavColors.sage;
    if (widget.safetyScore >= 45) return _NavColors.amber;
    return _NavColors.coral;
  }

  Future<void> _startLiveGps() async {
    _simTimer?.cancel();
    setState(() {
      _simulating = false;
      _statusHint = 'Waiting for GPS lock...';
    });

    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        setState(() {
          _statusHint = 'Location is off. Turn it on or tap Simulate.';
        });
        return;
      }

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        setState(() {
          _statusHint = 'Location permission denied. Tap Simulate to preview.';
        });
        return;
      }

      await _gpsSub?.cancel();
      _gpsSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 3,
        ),
      ).listen(
        (pos) {
          if (!mounted || _simulating) return;
          final next = LatLng(pos.latitude, pos.longitude);
          final heading = (pos.heading.isFinite && pos.heading >= 0 && pos.speed > 0.5)
              ? pos.heading
              : (_currentPos != null ? _bearingDeg(_currentPos!, next) : _headingDeg);
          setState(() {
            _statusHint = null;
            _headingDeg = heading;
          });
          _updateProgressFor(next, moveMap: _followUser);
        },
        onError: (_) {
          if (!mounted) return;
          setState(() {
            _statusHint = 'GPS unavailable here. Tap Simulate to preview.';
          });
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusHint = 'GPS unavailable here. Tap Simulate to preview.';
      });
    }
  }

  void _startSimulation() {
    _gpsSub?.cancel();
    _simTimer?.cancel();
    if (_arrived) {
      _alongM = 0;
      _arrived = false;
      _spokenStep.clear();
      _spokenApproach.clear();
      _spokenArrival = false;
    }

    setState(() {
      _simulating = true;
      _followUser = true;
      _statusHint = _simFast ? 'Demo walk · 8x speed' : 'Demo walk · 1x speed';
    });

    const tickMs = 500;
    _simTimer = Timer.periodic(const Duration(milliseconds: tickMs), (_) {
      if (!mounted || !_simulating) return;
      final speed = _simFast ? 11.2 : 1.4; // m/s
      final nextAlong = math.min(_totalPolyDistM, _alongM + speed * (tickMs / 1000.0));
      final sample = _sampleAtDistance(nextAlong);
      setState(() => _headingDeg = sample.$2);
      _updateProgressFor(sample.$1, moveMap: _followUser);

      if (nextAlong >= _totalPolyDistM) {
        _simTimer?.cancel();
        setState(() => _simulating = false);
      }
    });
  }

  void _pauseSimulation() {
    _simTimer?.cancel();
    setState(() {
      _simulating = false;
      _statusHint = 'Simulation paused';
    });
  }

  (LatLng, double) _sampleAtDistance(double distM) {
    final target = distM.clamp(0.0, _totalPolyDistM);
    for (var i = 0; i < _pts.length - 1; i++) {
      final d0 = _cumDistM[i];
      final d1 = _cumDistM[i + 1];
      if (target <= d1 || i == _pts.length - 2) {
        final span = math.max(0.001, d1 - d0);
        final t = ((target - d0) / span).clamp(0.0, 1.0);
        final a = _pts[i];
        final b = _pts[i + 1];
        final pos = LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        );
        return (pos, _bearingDeg(a, b));
      }
    }
    return (_pts.last, _headingDeg);
  }

  void _updateProgressFor(LatLng pos, {required bool moveMap}) {
    var bestSeg = 0;
    var bestDist = double.infinity;
    var bestT = 0.0;

    for (var i = 0; i < _pts.length - 1; i++) {
      final proj = _projectToSegment(pos, _pts[i], _pts[i + 1]);
      if (proj.$1 < bestDist) {
        bestDist = proj.$1;
        bestSeg = i;
        bestT = proj.$2;
      }
    }

    final segLen = _cumDistM[bestSeg + 1] - _cumDistM[bestSeg];
    final along = _cumDistM[bestSeg] + bestT * segLen;
    final remaining = math.max(0.0, _totalPolyDistM - along);

    var upcomingIdx = _activeStepIdx;
    var distToTurn = remaining;

    if (_steps.isNotEmpty) {
      var currentIdx = 0;
      for (var i = 0; i < _steps.length; i++) {
        if (_cumDistM[_steps[i].coordIndex] <= along + 10.0) {
          currentIdx = i;
        }
      }
      upcomingIdx = (currentIdx + 1 < _steps.length) ? currentIdx + 1 : currentIdx;
      distToTurn = math.max(0.0, _cumDistM[_steps[upcomingIdx].coordIndex] - along);

      if (upcomingIdx != _activeStepIdx) {
        _speakOnce(upcomingIdx, _steps[upcomingIdx].instruction);
      } else if (distToTurn > 15 && distToTurn <= 55) {
        _speakApproachOnce(
          upcomingIdx,
          'In ${distToTurn.round()} meters, ${_steps[upcomingIdx].instruction}',
        );
      }
    }

    final reachedDest = remaining <= 25.0;
    if (reachedDest && !_spokenArrival) {
      _spokenArrival = true;
      _speakRaw('You have arrived at ${widget.destinationLabel}.');
    }

    setState(() {
      _currentPos = pos;
      _nearestSegIdx = bestSeg;
      _alongM = along;
      _remainingDistM = remaining;
      _offRouteDistM = bestDist;
      _activeStepIdx = upcomingIdx;
      _distanceToNextTurnM = distToTurn;
      _arrived = reachedDest;
    });

    if (moveMap) {
      _mapController.move(pos, math.max(_mapController.camera.zoom, 16.5));
    }
  }

  /// Returns (distance_meters, t in [0, 1]) in local flat-earth meters.
  (double, double) _projectToSegment(LatLng p, LatLng a, LatLng b) {
    final cosLat = math.cos(a.latitude * math.pi / 180.0);
    const mPerDeg = 111320.0;
    final ax = 0.0;
    final ay = 0.0;
    final bx = (b.longitude - a.longitude) * cosLat * mPerDeg;
    final by = (b.latitude - a.latitude) * mPerDeg;
    final px = (p.longitude - a.longitude) * cosLat * mPerDeg;
    final py = (p.latitude - a.latitude) * mPerDeg;

    final dx = bx - ax;
    final dy = by - ay;
    final lenSq = dx * dx + dy * dy;
    final t = lenSq < 1e-6 ? 0.0 : ((px * dx + py * dy) / lenSq).clamp(0.0, 1.0);
    final cx = t * dx;
    final cy = t * dy;
    return (math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy)), t);
  }

  double _bearingDeg(LatLng a, LatLng b) {
    final lat1 = a.latitude * math.pi / 180.0;
    final lat2 = b.latitude * math.pi / 180.0;
    final dLon = (b.longitude - a.longitude) * math.pi / 180.0;
    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final brng = math.atan2(y, x) * 180.0 / math.pi;
    return (brng + 360.0) % 360.0;
  }

  void _speakOnce(int idx, String text) {
    if (_spokenStep.add(idx)) _speakRaw(text);
  }

  void _speakApproachOnce(int idx, String text) {
    if (_spokenApproach.add(idx)) _speakRaw(text);
  }

  void _speakRaw(String text) {
    if (!_muted && widget.onSpeak != null) {
      widget.onSpeak!(text);
    }
  }

  IconData _maneuverIcon(String m) {
    switch (m) {
      case 'left':
        return Icons.turn_left_rounded;
      case 'right':
        return Icons.turn_right_rounded;
      case 'slight_left':
        return Icons.turn_slight_left_rounded;
      case 'slight_right':
        return Icons.turn_slight_right_rounded;
      case 'sharp_left':
        return Icons.turn_sharp_left_rounded;
      case 'sharp_right':
        return Icons.turn_sharp_right_rounded;
      case 'uturn':
        return Icons.u_turn_left_rounded;
      case 'roundabout':
        return Icons.roundabout_left_rounded;
      case 'arrive':
        return Icons.flag_rounded;
      default:
        return Icons.straight_rounded;
    }
  }

  String _fmtDist(double meters) {
    if (meters < 950) {
      final rounded = (meters / 5).round() * 5;
      return '${math.max(0, rounded)} m';
    }
    return '${(meters / 1000.0).toStringAsFixed(1)} km';
  }

  String _fmtEtaClock(int remainingSec) {
    final eta = DateTime.now().add(Duration(seconds: remainingSec));
    final h12 = eta.hour % 12 == 0 ? 12 : eta.hour % 12;
    final m = eta.minute.toString().padLeft(2, '0');
    final suffix = eta.hour >= 12 ? 'PM' : 'AM';
    return '$h12:$m $suffix';
  }

  void _openStepsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _NavColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
              child: Row(
                children: [
                  const Text(
                    'All Steps',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  Text(
                    '${_steps.length} steps',
                    style: const TextStyle(color: _NavColors.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _steps.isEmpty
                  ? const Center(
                      child: Text(
                        'No step breakdown returned for this route.',
                        style: TextStyle(color: _NavColors.muted),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      itemCount: _steps.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final st = _steps[i];
                        final active = i == _activeStepIdx;
                        final done = i < _activeStepIdx;
                        return ListTile(
                          leading: CircleAvatar(
                            radius: 18,
                            backgroundColor: active
                                ? _NavColors.sage
                                : (done ? Colors.black12 : _NavColors.canvas),
                            child: Icon(
                              _maneuverIcon(st.maneuver),
                              size: 19,
                              color: active
                                  ? Colors.white
                                  : (done ? _NavColors.muted : _NavColors.ink),
                            ),
                          ),
                          title: Text(
                            st.instruction,
                            style: TextStyle(
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w500,
                              color: done ? _NavColors.muted : _NavColors.ink,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: st.distanceM > 0
                              ? Text(_fmtDist(st.distanceM.toDouble()))
                              : null,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userPos = _currentPos ?? _pts.first;
    final split = (_nearestSegIdx + 1).clamp(1, _pts.length - 1);
    final walkedPts = <LatLng>[..._pts.take(split), userPos];
    final remainingPts = <LatLng>[userPos, ..._pts.skip(split)];

    final currentStep = _steps.isNotEmpty ? _steps[_activeStepIdx] : null;
    final nextStep = (_activeStepIdx + 1 < _steps.length)
        ? _steps[_activeStepIdx + 1]
        : null;

    final remSec = (_remainingDistM / _avgSpeedMps).round();
    final remMin = math.max(1, (remSec / 60.0).ceil());
    final isOffRoute = !_arrived && _offRouteDistM > 45.0;

    return Scaffold(
      backgroundColor: _NavColors.canvas,
      body: Stack(
        children: [
          // Note: For flutter_map v5, replace initialCenter/initialZoom/child with center/zoom/builder.
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: userPos,
              initialZoom: 16.5,
              onPositionChanged: (_, hasGesture) {
                if (hasGesture && _followUser) {
                  setState(() => _followUser = false);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.urjaa.guardian',
              ),
              PolylineLayer(
                polylines: [
                  if (walkedPts.length >= 2)
                    Polyline(
                      points: walkedPts,
                      strokeWidth: 7,
                      color: Colors.black26,
                    ),
                  if (remainingPts.length >= 2)
                    Polyline(
                      points: remainingPts,
                      strokeWidth: 8,
                      color: _routeColor,
                    ),
                ],
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _pts.last,
                    width: 36,
                    height: 36,
                    child: Container(
                      decoration: BoxDecoration(
                        color: _NavColors.ink,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                      child: const Icon(
                        Icons.flag_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                  Marker(
                    point: userPos,
                    width: 44,
                    height: 44,
                    child: Transform.rotate(
                      angle: _headingDeg * math.pi / 180.0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: _NavColors.sage,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.navigation_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Top turn-by-turn banner
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: _arrived ? _NavColors.sage : const Color(0xFF1F4E42),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _arrived
                                ? Icons.flag_rounded
                                : _maneuverIcon(
                                    currentStep?.maneuver ?? 'straight',
                                  ),
                            color: Colors.white,
                            size: 38,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _arrived
                                      ? 'Arrived'
                                      : _fmtDist(_distanceToNextTurnM),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _arrived
                                      ? widget.destinationLabel
                                      : (currentStep?.instruction ??
                                          'Follow the highlighted route'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: _muted ? 'Unmute voice' : 'Mute voice',
                            onPressed: () => setState(() => _muted = !_muted),
                            icon: Icon(
                              _muted
                                  ? Icons.volume_off_rounded
                                  : Icons.volume_up_rounded,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!_arrived && nextStep != null)
                      Container(
                        margin: const EdgeInsets.only(top: 6, left: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _NavColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 6),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Then ',
                              style: TextStyle(
                                color: _NavColors.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Icon(
                              _maneuverIcon(nextStep.maneuver),
                              size: 16,
                              color: _NavColors.ink,
                            ),
                            const SizedBox(width: 6),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 230),
                              child: Text(
                                nextStep.street.isNotEmpty
                                    ? nextStep.street
                                    : nextStep.instruction,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (isOffRoute || _statusHint != null)
                      Container(
                        margin: const EdgeInsets.only(top: 6, left: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isOffRoute
                              ? _NavColors.coral
                              : _NavColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 6),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isOffRoute
                                  ? Icons.warning_amber_rounded
                                  : Icons.info_outline_rounded,
                              size: 15,
                              color:
                                  isOffRoute ? Colors.white : _NavColors.muted,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isOffRoute
                                  ? 'Off route (${_offRouteDistM.round()} m away)'
                                  : _statusHint!,
                              style: TextStyle(
                                color: isOffRoute
                                    ? Colors.white
                                    : _NavColors.ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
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

          // Re-center FAB (appears when user pans away)
          if (!_followUser)
            Positioned(
              right: 14,
              bottom: 168,
              child: FloatingActionButton.small(
                heroTag: 'recenter_nav',
                backgroundColor: _NavColors.surface,
                foregroundColor: _NavColors.sage,
                onPressed: () {
                  setState(() => _followUser = true);
                  _mapController.move(userPos, 16.5);
                },
                child: const Icon(Icons.my_location_rounded),
              ),
            ),

          // Bottom ETA & control sheet
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              decoration: const BoxDecoration(
                color: _NavColors.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 14,
                    offset: Offset(0, -3),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _routeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _routeColor),
                          ),
                          child: Text(
                            '${widget.safetyScore}',
                            style: TextStyle(
                              color: _routeColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _arrived
                                    ? 'You made it'
                                    : '$remMin min · ${_fmtDist(_remainingDistM)}',
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: _NavColors.ink,
                                ),
                              ),
                              Text(
                                _arrived
                                    ? widget.destinationLabel
                                    : '${widget.routeLabel} · ETA ${_fmtEtaClock(remSec)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: _NavColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: _NavColors.coral,
                            backgroundColor:
                                _NavColors.coral.withValues(alpha: 0.1),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded, size: 18),
                          label: Text(_arrived ? 'Done' : 'Exit'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ActionChip(
                            avatar: Icon(
                              _simulating
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 18,
                              color: _NavColors.sage,
                            ),
                            label: Text(_simulating ? 'Pause' : 'Simulate'),
                            onPressed: _simulating
                                ? _pauseSimulation
                                : _startSimulation,
                          ),
                          const SizedBox(width: 8),
                          if (_simulating) ...[
                            ActionChip(
                              label: Text(_simFast ? '8x' : '1x'),
                              onPressed: () => setState(() {
                                _simFast = !_simFast;
                                _statusHint = _simFast
                                    ? 'Demo walk · 8x speed'
                                    : 'Demo walk · 1x speed';
                              }),
                            ),
                            const SizedBox(width: 8),
                          ],
                          ActionChip(
                            avatar: const Icon(Icons.my_location_rounded, size: 16),
                            label: const Text('Live GPS'),
                            onPressed: _startLiveGps,
                          ),
                          const SizedBox(width: 8),
                          ActionChip(
                            avatar: const Icon(Icons.list_rounded, size: 18),
                            label: const Text('Steps'),
                            onPressed: _openStepsSheet,
                          ),
                          if (widget.onHelpNearby != null) ...[
                            const SizedBox(width: 8),
                            ActionChip(
                              avatar: const Icon(
                                Icons.local_hospital_rounded,
                                size: 16,
                                color: _NavColors.sage,
                              ),
                              label: const Text('Help'),
                              onPressed: widget.onHelpNearby,
                            ),
                          ],
                          if (widget.onSos != null) ...[
                            const SizedBox(width: 8),
                            ActionChip(
                              backgroundColor: _NavColors.coral,
                              labelStyle: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                              avatar: const Icon(
                                Icons.sos_rounded,
                                size: 18,
                                color: Colors.white,
                              ),
                              label: const Text('SOS'),
                              onPressed: widget.onSos,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
