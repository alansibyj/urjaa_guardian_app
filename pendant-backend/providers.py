from __future__ import annotations

import copy
import random
import time
from datetime import datetime, timezone
from typing import Any, Literal

ScenarioType = Literal["normal", "elevated", "alert"]


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


class DemoProvider:
    """Generates smooth synthetic telemetry for testing, UI work, and stage demos."""

    def __init__(self) -> None:
        self.scenario: ScenarioType = "normal"

    def set_scenario(self, scenario: ScenarioType) -> None:
        self.scenario = scenario

    def sample(self) -> dict[str, Any]:
        # Placeholder coordinates — never put real home addresses in public repos.
        lat = round(12.3456 + random.uniform(-0.0002, 0.0002), 5)
        lng = round(78.9012 + random.uniform(-0.0002, 0.0002), 5)

        if self.scenario == "normal":
            bpm = random.randint(72, 82)
            spo2 = random.randint(97, 99)
            gsr_raw = random.randint(395, 430)
            stress = round(random.uniform(0.10, 0.20), 2)
            audio_hit = False
            audio_conf = round(random.uniform(0.03, 0.14), 2)
            left_motion = "idle"
            right_motion = "idle"
        elif self.scenario == "elevated":
            bpm = random.randint(102, 112)
            spo2 = random.randint(96, 98)
            gsr_raw = random.randint(590, 650)
            stress = round(random.uniform(0.54, 0.66), 2)
            audio_hit = False
            audio_conf = round(random.uniform(0.42, 0.56), 2)
            left_motion = "running"
            right_motion = "brisk"
        else:  # alert
            bpm = random.randint(128, 142)
            spo2 = random.randint(95, 98)
            gsr_raw = random.randint(760, 840)
            stress = round(random.uniform(0.84, 0.94), 2)
            audio_hit = True
            audio_conf = round(random.uniform(0.84, 0.95), 2)
            left_motion = "rapid_shake"
            right_motion = "defensive_swing"

        return {
            "schema_version": "1.0",
            "timestamp_iso": utc_now_iso(),
            "mode": "demo",
            "demo_mode": True,
            "data_health": "simulated",
            "system_state": "normal",
            "fusion_score": 0.0,
            "pendant": {
                "online": True,
                "battery_pct": 84,
                "lte_connected": True,
                "gps": {"fix": True, "lat": lat, "lng": lng},
                "audio": {
                    "detector": "onnx_keyword",
                    "keyword_hit": audio_hit,
                    "confidence": audio_conf,
                },
            },
            "left_watch": {
                "connected": True,
                "battery_pct": 78,
                "heart_rate_bpm": bpm,
                "spo2_pct": spo2,
                "gsr_raw": gsr_raw,
                "stress_score": stress,
                "motion_flag": left_motion,
            },
            "right_band": {
                "connected": True,
                "battery_pct": 81,
                "motion_flag": right_motion,
                # Keep hardware safety cutoff clearly visible as OFF during demo unless explicitly toggled.
                "cutoff_switch_on": False,
                "armed": False,
                "manual_trigger": False,
            },
        }


class LiveProvider:
    """Stores latest real readings from hardware drivers/ingest API; marks stale nodes offline."""

    def __init__(self, timeout_sec: float = 5.0) -> None:
        self.timeout_sec = timeout_sec
        self._last_seen: dict[str, float] = {
            "pendant": 0.0,
            "left_watch": 0.0,
            "right_band": 0.0,
        }
        self._pendant: dict[str, Any] = {
            "battery_pct": None,
            "lte_connected": False,
            "gps": {"fix": False, "lat": None, "lng": None},
            "audio": {"detector": "none", "keyword_hit": False, "confidence": None},
        }
        self._left_watch: dict[str, Any] = {
            "battery_pct": None,
            "heart_rate_bpm": None,
            "spo2_pct": None,
            "gsr_raw": None,
            "stress_score": None,
            "motion_flag": None,
        }
        self._right_band: dict[str, Any] = {
            "battery_pct": None,
            "motion_flag": None,
            "cutoff_switch_on": False,
            "armed": False,
            "manual_trigger": False,
        }

    def set_timeout(self, timeout_sec: float) -> None:
        self.timeout_sec = max(1.0, float(timeout_sec))

    def update_pendant(self, patch: dict[str, Any]) -> None:
        for key, value in patch.items():
            if key in {"gps", "audio"} and isinstance(value, dict):
                self._pendant[key].update(value)
            elif key in self._pendant:
                self._pendant[key] = value
        self._last_seen["pendant"] = time.monotonic()

    def update_left_watch(self, patch: dict[str, Any]) -> None:
        for key, value in patch.items():
            if key in self._left_watch:
                self._left_watch[key] = value
        self._last_seen["left_watch"] = time.monotonic()

    def update_right_band(self, patch: dict[str, Any]) -> None:
        for key, value in patch.items():
            if key in self._right_band:
                self._right_band[key] = value
        self._last_seen["right_band"] = time.monotonic()

    def _is_fresh(self, node: str, now: float) -> bool:
        ts = self._last_seen.get(node, 0.0)
        return ts > 0.0 and (now - ts) <= self.timeout_sec

    def sample(self) -> dict[str, Any]:
        now = time.monotonic()
        pendant_ok = self._is_fresh("pendant", now)
        watch_ok = self._is_fresh("left_watch", now)
        band_ok = self._is_fresh("right_band", now)

        connected_count = sum([pendant_ok, watch_ok, band_ok])
        if connected_count == 3:
            data_health = "live"
        elif connected_count > 0:
            data_health = "partial"
        else:
            data_health = "waiting_for_sensors"

        pendant_out = (
            {"online": True, **copy.deepcopy(self._pendant)}
            if pendant_ok
            else {
                "online": False,
                "battery_pct": None,
                "lte_connected": False,
                "gps": {"fix": False, "lat": None, "lng": None},
                "audio": {"detector": "none", "keyword_hit": False, "confidence": None},
            }
        )

        watch_out = (
            {"connected": True, **copy.deepcopy(self._left_watch)}
            if watch_ok
            else {
                "connected": False,
                "battery_pct": None,
                "heart_rate_bpm": None,
                "spo2_pct": None,
                "gsr_raw": None,
                "stress_score": None,
                "motion_flag": None,
            }
        )

        band_out = (
            {"connected": True, **copy.deepcopy(self._right_band)}
            if band_ok
            else {
                "connected": False,
                "battery_pct": None,
                "motion_flag": None,
                "cutoff_switch_on": False,
                "armed": False,
                "manual_trigger": False,
            }
        )

        return {
            "schema_version": "1.0",
            "timestamp_iso": utc_now_iso(),
            "mode": "live",
            "demo_mode": False,
            "data_health": data_health,
            "system_state": "normal",
            "fusion_score": 0.0,
            "pendant": pendant_out,
            "left_watch": watch_out,
            "right_band": band_out,
        }
