from __future__ import annotations

from typing import Any, Optional

MOTION_WEIGHTS: dict[str, float] = {
    "idle": 0.0,
    "walking": 0.02,
    "brisk": 0.08,
    "running": 0.10,
    "rapid_shake": 0.18,
    "defensive_swing": 0.20,
    "impact": 0.20,
}

HIGH_MOTION_FLAGS = {"rapid_shake", "defensive_swing", "impact"}


def _clamp(value: float, low: float = 0.0, high: float = 1.0) -> float:
    return max(low, min(high, value))


def compute_stress_score(
    gsr_raw: Optional[int | float],
    existing_stress: Optional[float],
    settings: dict[str, Any],
) -> Optional[float]:
    if existing_stress is not None:
        return round(_clamp(float(existing_stress)), 2)
    if gsr_raw is None:
        return None

    baseline = float(settings.get("gsr_baseline", 410))
    alert_delta = max(float(settings.get("gsr_alert_delta", 350)), 1.0)
    raw = float(gsr_raw)
    delta = (raw - baseline) if settings.get("gsr_increases_with_stress", True) else (baseline - raw)
    return round(_clamp(delta / alert_delta), 2)


def evaluate_fusion(
    packet: dict[str, Any],
    settings: dict[str, Any],
) -> tuple[dict[str, Any], list[str]]:
    """Scores a telemetry frame (Demo or Live) and populates fusion_score & system_state."""
    trigger_sources: list[str] = []
    score = 0.0

    hr_elevated = float(settings.get("hr_elevated_bpm", 100))
    hr_alert = float(settings.get("hr_alert_bpm", 120))
    audio_alert_conf = float(settings.get("audio_alert_conf", 0.70))
    elevated_thresh = float(settings.get("elevated_threshold", 0.38))
    alert_thresh = float(settings.get("alert_threshold", 0.70))

    left = packet["left_watch"]
    right = packet["right_band"]
    pendant = packet["pendant"]

    # 1. Heart rate (up to 0.25)
    bpm = left.get("heart_rate_bpm")
    if bpm is not None:
        bpm_val = float(bpm)
        score += _clamp((bpm_val - 70.0) / 55.0) * 0.25
        if bpm_val >= hr_alert:
            trigger_sources.append("heart_rate_spike")
        elif bpm_val >= hr_elevated:
            trigger_sources.append("elevated_heart_rate")

    # 2. GSR / electrodermal stress (up to 0.20)
    stress = compute_stress_score(left.get("gsr_raw"), left.get("stress_score"), settings)
    left["stress_score"] = stress
    if stress is not None:
        score += stress * 0.20
        if stress >= 0.55:
            trigger_sources.append("gsr_stress_spike")

    # 3. Offline audio distress detection (up to 0.35)
    audio = pendant.get("audio", {})
    keyword_hit = bool(audio.get("keyword_hit")) if audio.get("keyword_hit") is not None else False
    audio_conf = audio.get("confidence")
    if keyword_hit:
        conf_val = max(float(audio_conf or 0.0), 0.80)
        score += _clamp(conf_val) * 0.35
        trigger_sources.append("audio_keyword")
    elif audio_conf is not None:
        conf_val = float(audio_conf)
        score += _clamp(conf_val) * 0.35
        if conf_val >= audio_alert_conf:
            trigger_sources.append("distress_audio")

    # 4. Left & right IMU motion flags (up to 0.20)
    left_motion = (left.get("motion_flag") or "idle").lower()
    right_motion = (right.get("motion_flag") or "idle").lower()
    motion_score = max(
        MOTION_WEIGHTS.get(left_motion, 0.0),
        MOTION_WEIGHTS.get(right_motion, 0.0),
    )
    score += motion_score
    if left_motion in HIGH_MOTION_FLAGS or right_motion in HIGH_MOTION_FLAGS:
        trigger_sources.append("rapid_motion")

    final_score = round(_clamp(score), 2)
    if final_score >= alert_thresh:
        state = "alert"
    elif final_score >= elevated_thresh:
        state = "elevated"
    else:
        state = "normal"

    packet["fusion_score"] = final_score
    packet["system_state"] = state
    return packet, trigger_sources
