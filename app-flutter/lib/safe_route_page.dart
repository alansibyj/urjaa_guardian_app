import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'safe_route_models.dart';
import 'safe_route_nav_page.dart';
import 'safe_route_service.dart';

class SafeRoutePage extends StatefulWidget {
  final String backendUrl;
  final String? authToken;
  final String geoapifyApiKey;

  const SafeRoutePage({
    super.key,
    required this.backendUrl,
    this.authToken,
    this.geoapifyApiKey = const String.fromEnvironment('GEOAPIFY_API_KEY'),
  });

  @override
  State<SafeRoutePage> createState() => _SafeRoutePageState();
}

class _SafeRoutePageState extends State<SafeRoutePage> {
  static const _defaultCenter = LatLng(22.5726, 88.3639); // Kolkata
  static const _accent = Color(0xFF18181B);

  final MapController _mapCtrl = MapController();
  final FlutterTts _tts = FlutterTts();
  final TextEditingController _fromCtrl = TextEditingController();
  final TextEditingController _toCtrl = TextEditingController();
  final TextEditingController _reportNoteCtrl = TextEditingController();

  late SafeRouteService _api;
  Timer? _debounce;
  int _searchSeq = 0;

  int _tabIndex = 0; // 0: Route, 1: Help Nearby, 2: Reports
  String _timeMode = 'auto'; // auto | day | night
  bool _pickingStartOnMap = true;
  bool _editingStart = true;

  LatLng? _startPoint;
  LatLng? _endPoint;
  List<PlaceSuggestion> _suggestions = const [];

  List<ScoredRoute> _routes = const [];
  String? _selectedRouteId;
  String _effectiveMode = 'auto';
  bool _loadingRoutes = false;

  List<NearbyPlace> _nearbyPlaces = const [];
  List<Helpline> _helplines = const [];
  bool _loadingHelp = false;

  List<HazardReport> _reports = const [];
  bool _loadingReports = false;
  String _reportCategory = 'No streetlights';
  int _reportSeverity = 3;
  bool _submittingReport = false;

  String? _statusMsg;
  bool _statusIsError = false;
  bool _speaking = false;

  @override
  void initState() {
    super.initState();
    _api = SafeRouteService(backendUrl: widget.backendUrl, authToken: widget.authToken);
    _initTts();
    _bootstrapLocation();
  }

  @override
  void didUpdateWidget(covariant SafeRoutePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.backendUrl != widget.backendUrl || oldWidget.authToken != widget.authToken) {
      _api = SafeRouteService(backendUrl: widget.backendUrl, authToken: widget.authToken);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _fromCtrl.dispose();
    _toCtrl.dispose();
    _reportNoteCtrl.dispose();
    _mapCtrl.dispose();
    _tts.stop();
    super.dispose();
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage('en-IN');
      await _tts.setSpeechRate(0.48);
      _tts.setCompletionHandler(() {
        if (mounted) setState(() => _speaking = false);
      });
    } catch (_) {}
  }

  String get _tileUrl {
    final key = widget.geoapifyApiKey.trim();
    if (key.isNotEmpty) {
      return 'https://maps.geoapify.com/v1/tile/osm-bright/{z}/{x}/{y}.png?apiKey=$key';
    }
    return 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  }

  String get _attributionText => widget.geoapifyApiKey.trim().isNotEmpty
      ? 'Powered by Geoapify | © OpenMapTiles © OpenStreetMap contributors'
      : '© OpenStreetMap contributors';

  Color _tierColor(String tier) => switch (tier) {
        'safe' => const Color(0xFF15803D),
        'risk' => const Color(0xFFDC2626),
        _ => const Color(0xFFD97706),
      };

  LatLng get _focusPoint => _startPoint ?? _endPoint ?? _defaultCenter;

  ScoredRoute? get _selectedRoute {
    if (_routes.isEmpty) return null;
    for (final r in _routes) {
      if (r.id == _selectedRouteId) return r;
    }
    return _routes.first;
  }

  void _setStatus(String msg, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _statusMsg = msg;
      _statusIsError = isError;
    });
  }

  Future<void> _bootstrapLocation() async {
    await _useCurrentGps(quiet: true);
    await Future.wait([_loadNearbyHelp(), _loadReports()]);
  }

  Future<void> _useCurrentGps({bool quiet = false}) async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        if (!quiet) _setStatus('Location services are turned off.', isError: true);
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (!quiet) _setStatus('Location permission denied — tap the map to pick pins.', isError: true);
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      final pt = LatLng(pos.latitude, pos.longitude);
      final label = await _api.reverse(pt.latitude, pt.longitude);
      if (!mounted) return;
      setState(() {
        _startPoint = pt;
        _fromCtrl.text = label;
        _pickingStartOnMap = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          _mapCtrl.move(pt, 14.5);
        } catch (_) {}
      });
    } catch (_) {
      if (!quiet) _setStatus('Could not acquire GPS fix — tap the map to set From/To.', isError: true);
    }
  }

  void _onSearchChanged(String text, {required bool isStart}) {
    _editingStart = isStart;
    _debounce?.cancel();
    final seq = ++_searchSeq;
    // Clear previously pinned coordinates so edited text never routes to a stale point.
    setState(() {
      if (isStart) {
        _startPoint = null;
      } else {
        _endPoint = null;
      }
      if (text.trim().length < 2) {
        _suggestions = const [];
      }
    });
    final trimmed = text.trim();
    if (trimmed.length < 2) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final hits = await _api.autocomplete(
          trimmed,
          nearLat: _focusPoint.latitude,
          nearLon: _focusPoint.longitude,
        );
        if (!mounted || seq != _searchSeq) return;
        setState(() => _suggestions = hits);
      } catch (e) {
        if (!mounted || seq != _searchSeq) return;
        _setStatus(e.toString(), isError: true);
      }
    });
  }

  LatLng? _tryParseCoords(String raw) {
    final match = RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$')
        .firstMatch(raw);
    if (match == null) return null;
    final lat = double.tryParse(match.group(1)!);
    final lon = double.tryParse(match.group(2)!);
    if (lat == null || lon == null) return null;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return null;
    return LatLng(lat, lon);
  }

  Future<LatLng?> _resolveTypedPoint(
    String raw, {
    required bool isStart,
    required LatLng bias,
  }) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final parsed = _tryParseCoords(trimmed);
    if (parsed != null) {
      if (!mounted) return null;
      setState(() {
        if (isStart) {
          _startPoint = parsed;
          _pickingStartOnMap = false;
        } else {
          _endPoint = parsed;
        }
      });
      return parsed;
    }

    final hits = await _api.autocomplete(
      trimmed,
      nearLat: bias.latitude,
      nearLon: bias.longitude,
    );
    if (hits.isEmpty) return null;
    final best = hits.first;
    if (!mounted) return null;
    setState(() {
      if (isStart) {
        _startPoint = best.point;
        _fromCtrl.text = best.label;
        _pickingStartOnMap = false;
      } else {
        _endPoint = best.point;
        _toCtrl.text = best.label;
      }
    });
    return best.point;
  }

  void _applySuggestion(PlaceSuggestion s) {
    setState(() {
      if (_editingStart) {
        _startPoint = s.point;
        _fromCtrl.text = s.label;
        _pickingStartOnMap = false;
      } else {
        _endPoint = s.point;
        _toCtrl.text = s.label;
      }
      _suggestions = const [];
    });
    try {
      _mapCtrl.move(s.point, 15.0);
    } catch (_) {}
  }

  Future<void> _onMapTap(TapPosition _, LatLng pt) async {
    final setStart = _tabIndex == 0 ? _pickingStartOnMap : true;
    if (_tabIndex == 2) {
      // On Reports tab, tapping moves the report pin to the tapped spot.
      setState(() => _startPoint = pt);
      _setStatus('Report pin moved to ${pt.latitude.toStringAsFixed(4)}, ${pt.longitude.toStringAsFixed(4)}.');
      return;
    }
    setState(() {
      if (setStart) {
        _startPoint = pt;
        _fromCtrl.text = '${pt.latitude.toStringAsFixed(5)}, ${pt.longitude.toStringAsFixed(5)}';
        _pickingStartOnMap = false;
      } else {
        _endPoint = pt;
        _toCtrl.text = '${pt.latitude.toStringAsFixed(5)}, ${pt.longitude.toStringAsFixed(5)}';
      }
    });
    final label = await _api.reverse(pt.latitude, pt.longitude);
    if (!mounted) return;
    setState(() {
      if (setStart) {
        _fromCtrl.text = label;
      } else {
        _toCtrl.text = label;
      }
    });
  }

  Future<void> _computeRoutes() async {
    _debounce?.cancel();
    _searchSeq++;

    var start = _startPoint;
    var end = _endPoint;
    final fromText = _fromCtrl.text.trim();
    final toText = _toCtrl.text.trim();

    if ((start == null && fromText.isEmpty) || (end == null && toText.isEmpty)) {
      _setStatus('Set both From and To points (search, GPS, or tap the map).', isError: true);
      return;
    }

    setState(() {
      _loadingRoutes = true;
      _statusMsg = null;
      _suggestions = const [];
    });

    if (start == null) {
      try {
        start = await _resolveTypedPoint(fromText, isStart: true, bias: _focusPoint);
      } catch (e) {
        if (!mounted) return;
        setState(() => _loadingRoutes = false);
        _setStatus(
          'Could not resolve From "$fromText" — pick a suggestion, tap the map, or enter lat, lon. ($e)',
          isError: true,
        );
        return;
      }
      if (start == null) {
        if (!mounted) return;
        setState(() => _loadingRoutes = false);
        _setStatus(
          'No place found for From "$fromText" — pick a suggestion, tap the map, or enter lat, lon.',
          isError: true,
        );
        return;
      }
    }

    if (end == null) {
      try {
        end = await _resolveTypedPoint(toText, isStart: false, bias: start);
      } catch (e) {
        if (!mounted) return;
        setState(() => _loadingRoutes = false);
        _setStatus(
          'Could not resolve To "$toText" — pick a suggestion, tap the map, or enter lat, lon. ($e)',
          isError: true,
        );
        return;
      }
      if (end == null) {
        if (!mounted) return;
        setState(() => _loadingRoutes = false);
        _setStatus(
          'No place found for To "$toText" — pick a suggestion, tap the map, or enter lat, lon.',
          isError: true,
        );
        return;
      }
    }

    try {
      final res = await _api.fetchRoutes(
        startLat: start.latitude,
        startLon: start.longitude,
        endLat: end.latitude,
        endLon: end.longitude,
        timeMode: _timeMode,
      );
      if (!mounted) return;
      setState(() {
        _routes = res.routes;
        _helplines = res.helplines;
        _effectiveMode = res.mode;
        _selectedRouteId = res.routes.isNotEmpty ? res.routes.first.id : null;
        _loadingRoutes = false;
      });
      _fitSelectedRoute();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingRoutes = false);
      _setStatus(e.toString(), isError: true);
    }
  }

  void _fitSelectedRoute() {
    final pts = _selectedRoute?.points ?? const [];
    if (pts.length < 2) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        _mapCtrl.fitCamera(
          CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(42)),
        );
      } catch (_) {}
    });
  }

  Future<void> _loadNearbyHelp() async {
    setState(() => _loadingHelp = true);
    try {
      final res = await _api.fetchNearbyHelp(_focusPoint.latitude, _focusPoint.longitude);
      if (!mounted) return;
      setState(() {
        _nearbyPlaces = res.places;
        _helplines = res.helplines;
        _loadingHelp = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingHelp = false);
      _setStatus(e.toString(), isError: true);
    }
  }

  Future<void> _loadReports() async {
    setState(() => _loadingReports = true);
    try {
      final list = await _api.fetchReports(_focusPoint.latitude, _focusPoint.longitude);
      if (!mounted) return;
      setState(() {
        _reports = list;
        _loadingReports = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingReports = false);
      _setStatus(e.toString(), isError: true);
    }
  }

  Future<void> _submitHazardReport() async {
    setState(() => _submittingReport = true);
    try {
      await _api.submitReport(
        category: _reportCategory,
        severity: _reportSeverity,
        note: _reportNoteCtrl.text.trim(),
        lat: _focusPoint.latitude,
        lon: _focusPoint.longitude,
      );
      _reportNoteCtrl.clear();
      _setStatus('Hazard report submitted.');
      await _loadReports();
    } catch (e) {
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _submittingReport = false);
    }
  }

  Future<void> _toggleSpeakRoute() async {
    if (_speaking) {
      await _tts.stop();
      if (mounted) setState(() => _speaking = false);
      return;
    }
    final r = _selectedRoute;
    if (r == null) return;
    final mins = (r.durationS / 60).ceil();
    final preview = r.instructions.isNotEmpty
        ? 'First step: ${r.instructions.first}.'
        : 'Follow the highlighted path on the map.';
    final line =
        '${r.label} route selected. Safety score ${r.safetyScore.round()} out of 100 in ${r.mode} mode. '
        'Estimated walk time $mins minutes. $preview';
    try {
      setState(() => _speaking = true);
      await _tts.speak(line);
    } catch (_) {
      setState(() => _speaking = false);
      _setStatus('Voice preview unavailable in this browser/device.', isError: true);
    }
  }

  Future<void> _startNavigation(ScoredRoute route) async {
    if (route.points.length < 2) {
      _setStatus('This route has too few coordinates to navigate.', isError: true);
      return;
    }
    if (_speaking) {
      await _tts.stop();
      if (mounted) setState(() => _speaking = false);
    }
    if (!mounted) return;
    final dest = _toCtrl.text.trim().isNotEmpty ? _toCtrl.text.trim() : 'Destination';
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (navCtx) => SafeRouteNavPage(
          points: route.points,
          rawSteps: route.steps,
          fallbackInstructions: route.instructions,
          destinationLabel: dest,
          routeLabel: route.label,
          safetyScore: route.safetyScore.round(),
          totalDistanceM: route.distanceM,
          totalDurationS: route.durationS,
          onSpeak: (text) async {
            try {
              await _tts.stop();
              await _tts.speak(text);
            } catch (_) {}
          },
          onHelpNearby: () {
            Navigator.of(navCtx).pop();
            if (!mounted) return;
            setState(() => _tabIndex = 1);
            _loadNearbyHelp();
          },
        ),
      ),
    );
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> _copyNumber(String number) async {
    await Clipboard.setData(ClipboardData(text: number));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copied $number'), duration: const Duration(seconds: 2)),
    );
  }

  List<Polyline> _buildPolylines() {
    final lines = <Polyline>[];
    final selected = _selectedRoute;
    for (final r in _routes) {
      if (selected != null && r.id != selected.id) {
        lines.add(
          Polyline(
            points: r.points,
            strokeWidth: 4.0,
            color: const Color(0xFF6B7280).withValues(alpha: 0.45),
          ),
        );
      }
    }
    if (selected != null) {
      if (selected.segments.isNotEmpty) {
        for (final seg in selected.segments) {
          if (seg.points.length >= 2) {
            lines.add(
              Polyline(
                points: seg.points,
                strokeWidth: 6.0,
                color: _tierColor(seg.tier),
              ),
            );
          }
        }
      } else if (selected.points.length >= 2) {
        lines.add(
          Polyline(
            points: selected.points,
            strokeWidth: 6.0,
            color: _tierColor(selected.tier),
          ),
        );
      }
    }
    return lines;
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];
    if (_startPoint != null) {
      markers.add(
        Marker(
          point: _startPoint!,
          width: 34,
          height: 34,
          child: const _PinBadge(label: 'A', color: Color(0xFF15803D)),
        ),
      );
    }
    if (_endPoint != null) {
      markers.add(
        Marker(
          point: _endPoint!,
          width: 34,
          height: 34,
          child: const _PinBadge(label: 'B', color: Color(0xFF18181B)),
        ),
      );
    }
    if (_tabIndex == 1) {
      for (final p in _nearbyPlaces.take(20)) {
        markers.add(
          Marker(
            point: LatLng(p.lat, p.lon),
            width: 28,
            height: 28,
            child: Tooltip(
              message: '${p.name} (${p.distanceM} m)',
              child: const CircleAvatar(
                backgroundColor: Color(0xFF0F766E),
                child: Icon(Icons.local_hospital, size: 15, color: Colors.white),
              ),
            ),
          ),
        );
      }
    }
    if (_tabIndex == 2) {
      for (final rep in _reports.take(25)) {
        markers.add(
          Marker(
            point: LatLng(rep.lat, rep.lon),
            width: 26,
            height: 26,
            child: Tooltip(
              message: '${rep.category} (severity ${rep.severity})',
              child: const CircleAvatar(
                backgroundColor: Color(0xFFDC2626),
                child: Icon(Icons.warning_amber_rounded, size: 15, color: Colors.white),
              ),
            ),
          ),
        );
      }
    }
    return markers;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0E0F12) : const Color(0xFFF6F6F7);
    final surface = isDark ? const Color(0xFF16171B) : Colors.white;
    final ink = isDark ? const Color(0xFFF3F4F6) : const Color(0xFF18181B);
    final muted = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    final hairline = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        title: Text('Safe Route', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: hairline),
        ),
        actions: [
          IconButton(
            tooltip: 'Center on GPS',
            icon: Icon(Icons.my_location, size: 20, color: ink),
            onPressed: () => _useCurrentGps(quiet: false),
          ),
        ],
      ),
      body: Column(
        children: [
          // Interactive map pane
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.42,
            child: FlutterMap(
              mapController: _mapCtrl,
              options: MapOptions(
                initialCenter: _defaultCenter,
                initialZoom: 13.5,
                onTap: _onMapTap,
              ),
              children: [
                TileLayer(
                  urlTemplate: _tileUrl,
                  maxZoom: 20,
                  userAgentPackageName: 'in.urjaa.guardian',
                ),
                PolylineLayer(polylines: _buildPolylines()),
                MarkerLayer(markers: _buildMarkers()),
                Align(
                  alignment: Alignment.bottomRight,
                  child: Container(
                    margin: const EdgeInsets.all(6),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      _attributionText,
                      style: const TextStyle(fontSize: 9.5, color: Color(0xFF27272A)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Mode tabs
          Container(
            color: surface,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                for (final item in const [(0, 'Route'), (1, 'Help Nearby'), (2, 'Reports')])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        label: Text(item.$2, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                        selected: _tabIndex == item.$1,
                        showCheckmark: false,
                        onSelected: (_) {
                          setState(() => _tabIndex = item.$1);
                          if (item.$1 == 1) _loadNearbyHelp();
                          if (item.$1 == 2) _loadReports();
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(height: 1, color: hairline),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                if (_statusMsg != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: _statusIsError ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _statusIsError ? const Color(0xFFFECACA) : const Color(0xFFBBF7D0),
                      ),
                    ),
                    child: Text(
                      _statusMsg!,
                      style: TextStyle(
                        fontSize: 12,
                        color: _statusIsError ? const Color(0xFF991B1B) : const Color(0xFF166534),
                      ),
                    ),
                  ),
                if (_tabIndex == 0) _buildRouteTab(surface, ink, muted, hairline),
                if (_tabIndex == 1) _buildHelpTab(surface, ink, muted, hairline),
                if (_tabIndex == 2) _buildReportsTab(surface, ink, muted, hairline),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteTab(Color surface, Color ink, Color muted, Color hairline) {
    final sel = _selectedRoute;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _fromCtrl,
          onTap: () => setState(() => _pickingStartOnMap = true),
          onChanged: (v) => _onSearchChanged(v, isStart: true),
          style: TextStyle(fontSize: 13, color: ink),
          decoration: InputDecoration(
            labelText: 'From (search or tap map for A)',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            suffixIcon: IconButton(
              icon: const Icon(Icons.my_location, size: 18),
              onPressed: () => _useCurrentGps(quiet: false),
            ),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _toCtrl,
          onTap: () => setState(() => _pickingStartOnMap = false),
          onChanged: (v) => _onSearchChanged(v, isStart: false),
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _computeRoutes(),
          style: TextStyle(fontSize: 13, color: ink),
          decoration: InputDecoration(
            labelText: 'To (search or tap map for B)',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        if (_suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: hairline),
            ),
            child: Column(
              children: [
                for (final s in _suggestions)
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.place_outlined, size: 18, color: muted),
                    title: Text(s.label, style: TextStyle(fontSize: 12.5, color: ink)),
                    onTap: () => _applySuggestion(s),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final m in const [('auto', 'Auto'), ('day', 'Day'), ('night', 'Night')])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(m.$2, style: const TextStyle(fontSize: 12)),
                  selected: _timeMode == m.$1,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _timeMode = m.$1),
                ),
              ),
            const Spacer(),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _accent),
              onPressed: _loadingRoutes ? null : _computeRoutes,
              child: Text(_loadingRoutes ? 'Scoring...' : 'Find Safe Route', style: const TextStyle(fontSize: 13)),
            ),
          ],
        ),
        if (_routes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Scored routes (${_effectiveMode.toUpperCase()} weights)', style: TextStyle(fontSize: 12, color: muted)),
          const SizedBox(height: 6),
          for (final r in _routes)
            GestureDetector(
              onTap: () {
                setState(() => _selectedRouteId = r.id);
                _fitSelectedRoute();
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: r.id == sel?.id ? _tierColor(r.tier) : hairline,
                    width: r.id == sel?.id ? 1.8 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _tierColor(r.tier).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${r.safetyScore.round()}',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _tierColor(r.tier),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${r.label} · ${(r.durationS / 60).ceil()} min · ${(r.distanceM / 1000).toStringAsFixed(2)} km',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Light ${r.lightingScore.round()} · Activity ${r.activityScore.round()} · Road ${r.roadScore.round()}',
                            style: TextStyle(fontSize: 11.5, color: muted),
                          ),
                          for (final w in r.warnings)
                            Text('• $w', style: const TextStyle(fontSize: 11.5, color: Color(0xFFB45309))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (sel != null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D67),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.navigation_rounded, size: 18),
                  label: const Text('Start Navigation'),
                  onPressed: () => _startNavigation(sel),
                ),
                OutlinedButton.icon(
                  icon: Icon(_speaking ? Icons.stop : Icons.volume_up_outlined, size: 18),
                  label: Text(_speaking ? 'Stop Voice Preview' : 'Read Route Aloud'),
                  onPressed: _toggleSpeakRoute,
                ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _buildHelpTab(Color surface, Color ink, Color muted, Color hairline) {
    if (_loadingHelp) {
      return const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_helplines.isNotEmpty) ...[
          Text('Emergency Helplines (tap to copy)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ink)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final h in _helplines)
                ActionChip(
                  label: Text('${h.label}: ${h.number}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  onPressed: () => _copyNumber(h.number),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        Text('Nearby Safe Places (within 1.5 km)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ink)),
        const SizedBox(height: 6),
        if (_nearbyPlaces.isEmpty)
          Text(
            'No local places found yet. Make sure build_safety_db.py has populated data/safe_route.db for this area.',
            style: TextStyle(fontSize: 12.5, color: muted),
          ),
        for (final p in _nearbyPlaces)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: hairline),
            ),
            child: ListTile(
              dense: true,
              title: Text(p.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
              subtitle: Text(
                '${p.category.toUpperCase()} · ${p.distanceM} m${p.phone.isNotEmpty ? " · ${p.phone}" : ""}',
                style: TextStyle(fontSize: 11.5, color: muted),
              ),
              trailing: p.phone.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.copy, size: 17),
                      onPressed: () => _copyNumber(p.phone),
                    )
                  : null,
              onTap: () {
                try {
                  _mapCtrl.move(LatLng(p.lat, p.lon), 16.0);
                } catch (_) {}
              },
            ),
          ),
      ],
    );
  }

  Widget _buildReportsTab(Color surface, Color ink, Color muted, Color hairline) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Report a hazard at the current A pin (${_focusPoint.latitude.toStringAsFixed(4)}, ${_focusPoint.longitude.toStringAsFixed(4)}). Tap the map to move the pin.',
          style: TextStyle(fontSize: 12, color: muted),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _reportCategory,
          items: const [
            'No streetlights',
            'Isolated stretch',
            'Unsafe junction',
            'Harassment reported',
            'Road blocked',
          ].map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13)))).toList(),
          onChanged: (v) => setState(() => _reportCategory = v ?? _reportCategory),
          decoration: InputDecoration(
            labelText: 'Hazard type',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text('Severity: $_reportSeverity / 5', style: TextStyle(fontSize: 12.5, color: ink)),
            Expanded(
              child: Slider(
                value: _reportSeverity.toDouble(),
                min: 1,
                max: 5,
                divisions: 4,
                onChanged: (v) => setState(() => _reportSeverity = v.round()),
              ),
            ),
          ],
        ),
        TextField(
          controller: _reportNoteCtrl,
          style: TextStyle(fontSize: 13, color: ink),
          decoration: InputDecoration(
            labelText: 'Optional note',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
          onPressed: _submittingReport ? null : _submitHazardReport,
          child: Text(_submittingReport ? 'Submitting...' : 'Submit Hazard Report'),
        ),
        const SizedBox(height: 14),
        Text('Recent Reports Nearby', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ink)),
        const SizedBox(height: 6),
        if (_loadingReports)
          const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
        else if (_reports.isEmpty)
          Text('No hazard reports in this radius.', style: TextStyle(fontSize: 12.5, color: muted))
        else
          for (final rep in _reports)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: hairline),
              ),
              child: ListTile(
                dense: true,
                title: Text('${rep.category} · Severity ${rep.severity}/5', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
                subtitle: Text(
                  '${rep.distanceM} m away${rep.note.isNotEmpty ? " · ${rep.note}" : ""}',
                  style: TextStyle(fontSize: 11.5, color: muted),
                ),
              ),
            ),
      ],
    );
  }
}

class _PinBadge extends StatelessWidget {
  final String label;
  final Color color;
  const _PinBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
      ),
    );
  }
}
