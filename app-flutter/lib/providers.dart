import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_service.dart';
import 'models.dart';

class BackendUrlNotifier extends Notifier<String> {
  @override
  String build() => 'http://localhost:8000';

  void setUrl(String raw) {
    state = normalizeBaseUrl(raw);
  }
}

final backendUrlProvider = NotifierProvider<BackendUrlNotifier, String>(
  BackendUrlNotifier.new,
);

final apiServiceProvider = Provider<ApiService>((ref) {
  return ApiService(ref.watch(backendUrlProvider));
});

class TelemetryState {
  final TelemetryPacket? packet;
  final bool wsConnected;
  final bool isSwitchingMode;
  final String? error;
  final DateTime? lastReceived;

  const TelemetryState({
    this.packet,
    this.wsConnected = false,
    this.isSwitchingMode = false,
    this.error,
    this.lastReceived,
  });

  TelemetryState copyWith({
    TelemetryPacket? packet,
    bool? wsConnected,
    bool? isSwitchingMode,
    String? error,
    bool clearError = false,
    DateTime? lastReceived,
  }) =>
      TelemetryState(
        packet: packet ?? this.packet,
        wsConnected: wsConnected ?? this.wsConnected,
        isSwitchingMode: isSwitchingMode ?? this.isSwitchingMode,
        error: clearError ? null : (error ?? this.error),
        lastReceived: lastReceived ?? this.lastReceived,
      );
}

class TelemetryNotifier extends Notifier<TelemetryState> {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;

  @override
  TelemetryState build() {
    final baseUrl = ref.watch(backendUrlProvider);
    var disposed = false;

    ref.onDispose(() {
      disposed = true;
      _cleanupSocket();
    });

    Future.microtask(() {
      if (!disposed) {
        _connect(baseUrl, () => disposed);
      }
    });

    return const TelemetryState();
  }

  void _cleanupSocket() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _subscription?.cancel();
    _subscription = null;
    _channel?.sink.close();
    _channel = null;
  }

  void _scheduleReconnect(String baseUrl, bool Function() isDisposed) {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 2), () {
      if (!isDisposed()) {
        _connect(baseUrl, isDisposed);
      }
    });
  }

  void _connect(String baseUrl, bool Function() isDisposed) {
    _cleanupSocket();
    try {
      final wsUrl = buildWebSocketUrl(baseUrl);
      final channel = WebSocketChannel.connect(Uri.parse(wsUrl));
      _channel = channel;

      _subscription = channel.stream.listen(
        (raw) {
          if (isDisposed()) return;
          try {
            final decoded = jsonDecode(raw.toString()) as Map;
            final packet = TelemetryPacket.fromJson(
              Map<String, dynamic>.from(decoded),
            );
            state = state.copyWith(
              packet: packet,
              wsConnected: true,
              clearError: true,
              lastReceived: DateTime.now(),
            );
          } catch (_) {
            state = state.copyWith(error: 'Invalid packet format received.');
          }
        },
        onError: (_) {
          if (isDisposed()) return;
          state = state.copyWith(
            wsConnected: false,
            error: 'Cannot reach backend — retrying...',
          );
          _scheduleReconnect(baseUrl, isDisposed);
        },
        onDone: () {
          if (isDisposed()) return;
          state = state.copyWith(
            wsConnected: false,
            error: 'Stream disconnected — retrying...',
          );
          _scheduleReconnect(baseUrl, isDisposed);
        },
        cancelOnError: true,
      );
    } catch (_) {
      if (isDisposed()) return;
      state = state.copyWith(
        wsConnected: false,
        error: 'WebSocket connection failed — retrying...',
      );
      _scheduleReconnect(baseUrl, isDisposed);
    }
  }

  Future<void> setMode(AppMode mode) async {
    state = state.copyWith(isSwitchingMode: true, clearError: true);
    try {
      final latest = await ref.read(apiServiceProvider).setMode(mode);
      state = state.copyWith(
        packet: latest,
        isSwitchingMode: false,
        lastReceived: DateTime.now(),
      );
    } catch (e) {
      state = state.copyWith(isSwitchingMode: false, error: '$e');
      rethrow;
    }
  }

  Future<void> setScenario(String scenario) async {
    state = state.copyWith(isSwitchingMode: true, clearError: true);
    try {
      final latest =
          await ref.read(apiServiceProvider).setDemoScenario(scenario);
      state = state.copyWith(
        packet: latest,
        isSwitchingMode: false,
        lastReceived: DateTime.now(),
      );
    } catch (e) {
      state = state.copyWith(isSwitchingMode: false, error: '$e');
      rethrow;
    }
  }
}

final telemetryProvider = NotifierProvider<TelemetryNotifier, TelemetryState>(
  TelemetryNotifier.new,
);

class EventsFilterNotifier extends Notifier<String> {
  @override
  String build() => 'all';

  void setFilter(String filter) => state = filter;
}

final eventsFilterProvider = NotifierProvider<EventsFilterNotifier, String>(
  EventsFilterNotifier.new,
);

final eventsProvider = FutureProvider<List<AlertEvent>>((ref) async {
  final filter = ref.watch(eventsFilterProvider);
  final api = ref.watch(apiServiceProvider);
  bool? demoOnly;
  if (filter == 'demo') demoOnly = true;
  if (filter == 'live') demoOnly = false;
  return api.fetchEvents(demoMode: demoOnly);
});

final settingsProvider = FutureProvider<BackendSettings>((ref) async {
  return ref.watch(apiServiceProvider).fetchSettings();
});
