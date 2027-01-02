import 'dart:convert';

import 'package:http/http.dart' as http;

import 'safe_route_models.dart';

class SafeRouteApiException implements Exception {
  final String message;
  const SafeRouteApiException(this.message);

  @override
  String toString() => message;
}

class SafeRouteService {
  final String backendUrl;
  final String? authToken;

  SafeRouteService({required this.backendUrl, this.authToken});

  String get _base => backendUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Map<String, String> _headers({bool includeAuth = false}) => {
        'Content-Type': 'application/json',
        if (includeAuth && (authToken ?? '').trim().isNotEmpty)
          'Authorization': 'Bearer ${authToken!.trim()}',
      };

  String _detail(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['detail'] != null) {
        return decoded['detail'].toString();
      }
    } catch (_) {}
    return fallback;
  }

  Future<List<PlaceSuggestion>> autocomplete(
    String query, {
    double? nearLat,
    double? nearLon,
  }) async {
    final params = {
      'q': query,
      if (nearLat != null) 'lat': nearLat.toString(),
      if (nearLon != null) 'lon': nearLon.toString(),
    };
    final uri = Uri.parse('$_base/api/safe-route/autocomplete').replace(queryParameters: params);
    final resp = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) {
      throw SafeRouteApiException(_detail(resp.body, 'Search failed (${resp.statusCode}).'));
    }
    final raw = (jsonDecode(resp.body)['results'] as List?) ?? const [];
    return raw.map((e) => PlaceSuggestion.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<String> reverse(double lat, double lon) async {
    final uri = Uri.parse('$_base/api/safe-route/reverse')
        .replace(queryParameters: {'lat': lat.toString(), 'lon': lon.toString()});
    final resp = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) {
      return '${lat.toStringAsFixed(5)}, ${lon.toStringAsFixed(5)}';
    }
    return (jsonDecode(resp.body)['label'] ?? '${lat.toStringAsFixed(5)}, ${lon.toStringAsFixed(5)}')
        .toString();
  }

  Future<({List<ScoredRoute> routes, List<Helpline> helplines, String mode})> fetchRoutes({
    required double startLat,
    required double startLon,
    required double endLat,
    required double endLon,
    String timeMode = 'auto',
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_base/api/safe-route/routes'),
          headers: _headers(),
          body: jsonEncode({
            'start_lat': startLat,
            'start_lon': startLon,
            'end_lat': endLat,
            'end_lon': endLon,
            'time_mode': timeMode,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) {
      throw SafeRouteApiException(_detail(resp.body, 'Could not fetch routes (${resp.statusCode}).'));
    }
    final j = jsonDecode(resp.body) as Map<String, dynamic>;
    final routes = ((j['routes'] as List?) ?? const [])
        .map((e) => ScoredRoute.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final helplines = ((j['helplines'] as List?) ?? const [])
        .map((e) => Helpline.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return (
      routes: routes,
      helplines: helplines,
      mode: (j['time_mode'] ?? 'day').toString(),
    );
  }

  Future<({List<NearbyPlace> places, List<Helpline> helplines})> fetchNearbyHelp(
    double lat,
    double lon, {
    int radiusM = 1500,
  }) async {
    final uri = Uri.parse('$_base/api/safe-route/nearby-help').replace(queryParameters: {
      'lat': lat.toString(),
      'lon': lon.toString(),
      'radius_m': radiusM.toString(),
    });
    final resp = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) {
      throw SafeRouteApiException(_detail(resp.body, 'Nearby help failed (${resp.statusCode}).'));
    }
    final j = jsonDecode(resp.body) as Map<String, dynamic>;
    return (
      places: ((j['places'] as List?) ?? const [])
          .map((e) => NearbyPlace.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      helplines: ((j['helplines'] as List?) ?? const [])
          .map((e) => Helpline.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  Future<List<HazardReport>> fetchReports(double lat, double lon, {int radiusM = 2500}) async {
    final uri = Uri.parse('$_base/api/safe-route/reports').replace(queryParameters: {
      'lat': lat.toString(),
      'lon': lon.toString(),
      'radius_m': radiusM.toString(),
    });
    final resp = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) {
      throw SafeRouteApiException(_detail(resp.body, 'Reports lookup failed (${resp.statusCode}).'));
    }
    final raw = (jsonDecode(resp.body)['reports'] as List?) ?? const [];
    return raw.map((e) => HazardReport.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<HazardReport> submitReport({
    required String category,
    required int severity,
    required String note,
    required double lat,
    required double lon,
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_base/api/safe-route/reports'),
          headers: _headers(includeAuth: true),
          body: jsonEncode({
            'category': category,
            'severity': severity,
            'note': note,
            'lat': lat,
            'lon': lon,
          }),
        )
        .timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) {
      throw SafeRouteApiException(_detail(resp.body, 'Could not submit report (${resp.statusCode}).'));
    }
    return HazardReport.fromJson(Map<String, dynamic>.from(jsonDecode(resp.body) as Map));
  }
}
