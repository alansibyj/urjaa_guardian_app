enum AppMode { demo, live }

double? _toDouble(dynamic v) => (v as num?)?.toDouble();
int? _toInt(dynamic v) => (v as num?)?.toInt();
String? _toString(dynamic v) => v is String ? v : null;
bool _toBool(dynamic v, {bool fallback = false}) => v is bool ? v : fallback;

Map<String, dynamic> _toMap(dynamic v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return Map<String, dynamic>.from(v);
  return <String, dynamic>{};
}

class GpsData {
  final bool fix;
  final double? lat;
  final double? lng;

  const GpsData({required this.fix, this.lat, this.lng});

  factory GpsData.fromJson(Map<String, dynamic> json) => GpsData(
        fix: _toBool(json['fix']),
        lat: _toDouble(json['lat']),
        lng: _toDouble(json['lng']),
      );
}

class AudioData {
  final String detector;
  final bool keywordHit;
  final double? confidence;

  const AudioData({
    required this.detector,
    required this.keywordHit,
    this.confidence,
  });

  factory AudioData.fromJson(Map<String, dynamic> json) => AudioData(
        detector: _toString(json['detector']) ?? 'none',
        keywordHit: _toBool(json['keyword_hit']),
        confidence: _toDouble(json['confidence']),
      );
}

class PendantData {
  final bool online;
  final int? batteryPct;
  final bool lteConnected;
  final GpsData gps;
  final AudioData audio;

  const PendantData({
    required this.online,
    this.batteryPct,
    required this.lteConnected,
    required this.gps,
    required this.audio,
  });

  factory PendantData.fromJson(Map<String, dynamic> json) => PendantData(
        online: _toBool(json['online']),
        batteryPct: _toInt(json['battery_pct']),
        lteConnected: _toBool(json['lte_connected']),
        gps: GpsData.fromJson(_toMap(json['gps'])),
        audio: AudioData.fromJson(_toMap(json['audio'])),
      );
}

class LeftWatchData {
  final bool connected;
  final int? batteryPct;
  final double? heartRateBpm;
  final double? spo2Pct;
  final int? gsrRaw;
  final double? stressScore;
  final String? motionFlag;

  const LeftWatchData({
    required this.connected,
    this.batteryPct,
    this.heartRateBpm,
    this.spo2Pct,
    this.gsrRaw,
    this.stressScore,
    this.motionFlag,
  });

  factory LeftWatchData.fromJson(Map<String, dynamic> json) => LeftWatchData(
        connected: _toBool(json['connected']),
        batteryPct: _toInt(json['battery_pct']),
        heartRateBpm: _toDouble(json['heart_rate_bpm']),
        spo2Pct: _toDouble(json['spo2_pct']),
        gsrRaw: _toInt(json['gsr_raw']),
        stressScore: _toDouble(json['stress_score']),
        motionFlag: _toString(json['motion_flag']),
      );
}

class RightBandData {
  final bool connected;
  final int? batteryPct;
  final String? motionFlag;
  final bool cutoffSwitchOn;
  final bool armed;
  final bool manualTrigger;

  const RightBandData({
    required this.connected,
    this.batteryPct,
    this.motionFlag,
    required this.cutoffSwitchOn,
    required this.armed,
    required this.manualTrigger,
  });

  factory RightBandData.fromJson(Map<String, dynamic> json) => RightBandData(
        connected: _toBool(json['connected']),
        batteryPct: _toInt(json['battery_pct']),
        motionFlag: _toString(json['motion_flag']),
        cutoffSwitchOn: _toBool(json['cutoff_switch_on']),
        armed: _toBool(json['armed']),
        manualTrigger: _toBool(json['manual_trigger']),
      );
}

class TelemetryPacket {
  final String timestampIso;
  final AppMode mode;
  final bool demoMode;
  final String dataHealth;
  final String systemState;
  final double fusionScore;
  final PendantData pendant;
  final LeftWatchData leftWatch;
  final RightBandData rightBand;

  const TelemetryPacket({
    required this.timestampIso,
    required this.mode,
    required this.demoMode,
    required this.dataHealth,
    required this.systemState,
    required this.fusionScore,
    required this.pendant,
    required this.leftWatch,
    required this.rightBand,
  });

  factory TelemetryPacket.fromJson(Map<String, dynamic> json) {
    final modeStr = _toString(json['mode']);
    final isDemo = _toBool(json['demo_mode'], fallback: modeStr != 'live');
    return TelemetryPacket(
      timestampIso: _toString(json['timestamp_iso']) ?? '',
      mode: (modeStr == 'live' || !isDemo) ? AppMode.live : AppMode.demo,
      demoMode: isDemo,
      dataHealth: _toString(json['data_health']) ?? 'unknown',
      systemState: _toString(json['system_state']) ?? 'normal',
      fusionScore: _toDouble(json['fusion_score']) ?? 0.0,
      pendant: PendantData.fromJson(_toMap(json['pendant'])),
      leftWatch: LeftWatchData.fromJson(_toMap(json['left_watch'])),
      rightBand: RightBandData.fromJson(_toMap(json['right_band'])),
    );
  }
}

class AlertEvent {
  final String eventId;
  final String timestampIso;
  final bool demoMode;
  final String severity;
  final double fusionScore;
  final List<String> triggerSources;
  final double? lat;
  final double? lng;
  final double? heartRateBpm;
  final int? gsrRaw;
  final double? audioConfidence;
  final bool smsSent;
  final bool cloudUploaded;
  final bool watchHaptic;

  const AlertEvent({
    required this.eventId,
    required this.timestampIso,
    required this.demoMode,
    required this.severity,
    required this.fusionScore,
    required this.triggerSources,
    this.lat,
    this.lng,
    this.heartRateBpm,
    this.gsrRaw,
    this.audioConfidence,
    required this.smsSent,
    required this.cloudUploaded,
    required this.watchHaptic,
  });

  factory AlertEvent.fromJson(Map<String, dynamic> json) {
    final loc = _toMap(json['location']);
    final snap = _toMap(json['snapshot']);
    final actions = _toMap(json['actions_taken']);
    final sources = (json['trigger_sources'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        const <String>[];
    return AlertEvent(
      eventId: _toString(json['event_id']) ?? '',
      timestampIso: _toString(json['timestamp_iso']) ?? '',
      demoMode: _toBool(json['demo_mode']),
      severity: _toString(json['severity']) ?? 'alert',
      fusionScore: _toDouble(json['fusion_score']) ?? 0.0,
      triggerSources: sources,
      lat: _toDouble(loc['lat']),
      lng: _toDouble(loc['lng']),
      heartRateBpm: _toDouble(snap['heart_rate_bpm']),
      gsrRaw: _toInt(snap['gsr_raw']),
      audioConfidence: _toDouble(snap['audio_confidence']),
      smsSent: _toBool(actions['sms_sent']),
      cloudUploaded: _toBool(actions['cloud_uploaded']),
      watchHaptic: _toBool(actions['watch_haptic']),
    );
  }
}

class BackendSettings {
  final double hrElevatedBpm;
  final double hrAlertBpm;
  final double elevatedThreshold;
  final double alertThreshold;
  final int gsrBaseline;
  final int gsrAlertDelta;
  final bool gsrIncreasesWithStress;
  final double audioAlertConf;
  final double nodeTimeoutSec;

  const BackendSettings({
    required this.hrElevatedBpm,
    required this.hrAlertBpm,
    required this.elevatedThreshold,
    required this.alertThreshold,
    required this.gsrBaseline,
    required this.gsrAlertDelta,
    required this.gsrIncreasesWithStress,
    required this.audioAlertConf,
    required this.nodeTimeoutSec,
  });

  factory BackendSettings.fromJson(Map<String, dynamic> json) =>
      BackendSettings(
        hrElevatedBpm: _toDouble(json['hr_elevated_bpm']) ?? 100,
        hrAlertBpm: _toDouble(json['hr_alert_bpm']) ?? 120,
        elevatedThreshold: _toDouble(json['elevated_threshold']) ?? 0.38,
        alertThreshold: _toDouble(json['alert_threshold']) ?? 0.70,
        gsrBaseline: _toInt(json['gsr_baseline']) ?? 410,
        gsrAlertDelta: _toInt(json['gsr_alert_delta']) ?? 350,
        gsrIncreasesWithStress:
            _toBool(json['gsr_increases_with_stress'], fallback: true),
        audioAlertConf: _toDouble(json['audio_alert_conf']) ?? 0.70,
        nodeTimeoutSec: _toDouble(json['node_timeout_sec']) ?? 5.0,
      );

  Map<String, dynamic> toJson() => {
        'hr_elevated_bpm': hrElevatedBpm,
        'hr_alert_bpm': hrAlertBpm,
        'elevated_threshold': elevatedThreshold,
        'alert_threshold': alertThreshold,
        'gsr_baseline': gsrBaseline,
        'gsr_alert_delta': gsrAlertDelta,
        'gsr_increases_with_stress': gsrIncreasesWithStress,
        'audio_alert_conf': audioAlertConf,
        'node_timeout_sec': nodeTimeoutSec,
      };
}
