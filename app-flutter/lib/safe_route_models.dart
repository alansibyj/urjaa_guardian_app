import 'package:latlong2/latlong.dart';
typedef ScoredStepMap = Map<String, dynamic>;


class PlaceSuggestion {
  final String label;
  final double lat;
  final double lon;

  const PlaceSuggestion({
    required this.label,
    required this.lat,
    required this.lon,
  });

  LatLng get point => LatLng(lat, lon);

  factory PlaceSuggestion.fromJson(Map<String, dynamic> j) => PlaceSuggestion(
        label: (j['label'] ?? 'Place').toString(),
        lat: (j['lat'] as num).toDouble(),
        lon: (j['lon'] as num).toDouble(),
      );
}

class RouteSegment {
  final String tier; // safe | caution | risk
  final List<LatLng> points;

  const RouteSegment({required this.tier, required this.points});

  factory RouteSegment.fromJson(Map<String, dynamic> j) => RouteSegment(
        tier: (j['tier'] ?? 'caution').toString(),
        points: ((j['points'] as List?) ?? const [])
            .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
            .toList(),
      );
}

class ScoredRoute {
  final String id;
  final String label; // Safest | Balanced | Fastest
  final String provider;
  final int distanceM;
  final int durationS;
  final double safetyScore;
  final String tier;
  final String mode;
  final double lightingScore;
  final double activityScore;
  final double roadScore;
  final double hazardPenalty;
  final List<String> warnings;
  final List<String> instructions;
  final List<ScoredStepMap> steps;

  final List<LatLng> points;
  final List<RouteSegment> segments;

  const ScoredRoute({
    required this.id,
    required this.label,
    required this.provider,
    required this.distanceM,
    required this.durationS,
    required this.safetyScore,
    required this.tier,
    required this.mode,
    required this.lightingScore,
    required this.activityScore,
    required this.roadScore,
    required this.hazardPenalty,
    required this.warnings,
    required this.instructions,
    this.steps = const [],
    required this.points,
    required this.segments,
  });

  factory ScoredRoute.fromJson(Map<String, dynamic> j) {
    final bd = Map<String, dynamic>.from((j['breakdown'] as Map?) ?? const {});
    return ScoredRoute(
      id: (j['id'] ?? '').toString(),
      label: (j['label'] ?? 'Route').toString(),
      provider: (j['provider'] ?? '').toString(),
      distanceM: ((j['distance_m'] ?? 0) as num).round(),
      durationS: ((j['duration_s'] ?? 0) as num).round(),
      safetyScore: ((j['safety_score'] ?? 50) as num).toDouble(),
      tier: (j['tier'] ?? 'caution').toString(),
      mode: (j['mode'] ?? 'day').toString(),
      lightingScore: ((bd['lighting'] ?? 50) as num).toDouble(),
      activityScore: ((bd['activity'] ?? 50) as num).toDouble(),
      roadScore: ((bd['road'] ?? 50) as num).toDouble(),
      hazardPenalty: ((bd['hazard_penalty'] ?? 0) as num).toDouble(),
      warnings: ((j['warnings'] as List?) ?? const []).map((e) => e.toString()).toList(),
      instructions: ((j['instructions'] as List?) ?? const []).map((e) => e.toString()).toList(),
      steps: ((j['steps'] as List?) ?? const [])
          .whereType()
          .map((s) => Map<String, dynamic>.from(s))
          .toList(),
      points: ((j['points'] as List?) ?? const [])
          .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
          .toList(),
      segments: ((j['segments'] as List?) ?? const [])
          .map((s) => RouteSegment.fromJson(Map<String, dynamic>.from(s as Map)))
          .toList(),
    );
  }
}

class NearbyPlace {
  final String category;
  final String name;
  final double lat;
  final double lon;
  final int distanceM;
  final String openingHours;
  final String phone;

  const NearbyPlace({
    required this.category,
    required this.name,
    required this.lat,
    required this.lon,
    required this.distanceM,
    required this.openingHours,
    required this.phone,
  });

  factory NearbyPlace.fromJson(Map<String, dynamic> j) => NearbyPlace(
        category: (j['category'] ?? '').toString(),
        name: (j['name'] ?? 'Place').toString(),
        lat: (j['lat'] as num).toDouble(),
        lon: (j['lon'] as num).toDouble(),
        distanceM: ((j['distance_m'] ?? 0) as num).round(),
        openingHours: (j['opening_hours'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
      );
}

class Helpline {
  final String label;
  final String number;
  final String desc;

  const Helpline({required this.label, required this.number, required this.desc});

  factory Helpline.fromJson(Map<String, dynamic> j) => Helpline(
        label: (j['label'] ?? '').toString(),
        number: (j['number'] ?? '').toString(),
        desc: (j['desc'] ?? '').toString(),
      );
}

class HazardReport {
  final int id;
  final String category;
  final int severity;
  final String note;
  final double lat;
  final double lon;
  final int distanceM;
  final String createdAt;

  const HazardReport({
    required this.id,
    required this.category,
    required this.severity,
    required this.note,
    required this.lat,
    required this.lon,
    required this.distanceM,
    required this.createdAt,
  });

  factory HazardReport.fromJson(Map<String, dynamic> j) => HazardReport(
        id: ((j['id'] ?? 0) as num).toInt(),
        category: (j['category'] ?? '').toString(),
        severity: ((j['severity'] ?? 3) as num).toInt(),
        note: (j['note'] ?? '').toString(),
        lat: (j['lat'] as num).toDouble(),
        lon: (j['lon'] as num).toDouble(),
        distanceM: ((j['distance_m'] ?? 0) as num).round(),
        createdAt: (j['created_at'] ?? '').toString(),
      );
}
