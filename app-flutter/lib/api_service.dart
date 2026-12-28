import 'package:dio/dio.dart';
import 'models.dart';

String normalizeBaseUrl(String raw) {
  final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
  return trimmed.isEmpty ? 'http://localhost:8000' : trimmed;
}

String buildWebSocketUrl(String baseUrl) {
  final uri = Uri.parse(normalizeBaseUrl(baseUrl));
  final wsScheme = uri.scheme == 'https' ? 'wss' : 'ws';
  return uri
      .replace(scheme: wsScheme, path: '${uri.path}/ws/telemetry')
      .toString();
}

class ApiService {
  final String baseUrl;
  final Dio _dio;

  ApiService(String rawBaseUrl)
      : baseUrl = normalizeBaseUrl(rawBaseUrl),
        _dio = Dio(
          BaseOptions(
            baseUrl: normalizeBaseUrl(rawBaseUrl),
            connectTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
          ),
        );

  String _readableError(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['detail'] != null) {
        return data['detail'].toString();
      }
      return e.message ?? 'Network error communicating with backend.';
    }
    return e.toString();
  }

  Future<TelemetryPacket> setMode(AppMode mode) async {
    try {
      final res = await _dio.post(
        '/api/v1/mode',
        data: {'mode': mode.name},
      );
      final body = Map<String, dynamic>.from(res.data as Map);
      return TelemetryPacket.fromJson(
        Map<String, dynamic>.from(body['latest'] as Map),
      );
    } catch (e) {
      throw Exception(_readableError(e));
    }
  }

  Future<TelemetryPacket> setDemoScenario(String scenario) async {
    try {
      final res = await _dio.post(
        '/api/v1/demo/scenario',
        data: {'scenario': scenario},
      );
      final body = Map<String, dynamic>.from(res.data as Map);
      return TelemetryPacket.fromJson(
        Map<String, dynamic>.from(body['latest'] as Map),
      );
    } catch (e) {
      throw Exception(_readableError(e));
    }
  }

  Future<List<AlertEvent>> fetchEvents({bool? demoMode, int limit = 50}) async {
    try {
      final params = <String, dynamic>{'limit': limit};
      if (demoMode != null) params['demo_mode'] = demoMode;
      final res = await _dio.get('/api/v1/events', queryParameters: params);
      final rows = res.data as List;
      return rows
          .map((e) => AlertEvent.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw Exception(_readableError(e));
    }
  }

  Future<int> clearDemoEvents() async {
    try {
      final res = await _dio.delete(
        '/api/v1/events',
        queryParameters: {'demo_only': true},
      );
      final body = Map<String, dynamic>.from(res.data as Map);
      return (body['deleted'] as num?)?.toInt() ?? 0;
    } catch (e) {
      throw Exception(_readableError(e));
    }
  }

  Future<BackendSettings> fetchSettings() async {
    try {
      final res = await _dio.get('/api/v1/settings');
      return BackendSettings.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      throw Exception(_readableError(e));
    }
  }

  Future<BackendSettings> updateSettings(BackendSettings settings) async {
    try {
      final res = await _dio.put('/api/v1/settings', data: settings.toJson());
      return BackendSettings.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } catch (e) {
      throw Exception(_readableError(e));
    }
  }
}
