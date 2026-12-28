from __future__ import annotations

import json
import sqlite3
from contextlib import closing
from pathlib import Path
from typing import Any, Optional

DB_PATH = Path(__file__).resolve().parent / "urjaa.db"

DEFAULT_SETTINGS: dict[str, Any] = {
    "mode": "demo",
    "hr_elevated_bpm": 100,
    "hr_alert_bpm": 120,
    "elevated_threshold": 0.38,
    "alert_threshold": 0.70,
    "gsr_baseline": 410,
    "gsr_alert_delta": 350,
    # Check dry vs. damp finger readings once wired and flip if raw ADC drops with sweat.
    "gsr_increases_with_stress": True,
    "audio_alert_conf": 0.70,
    "node_timeout_sec": 5.0,
    "emergency_contacts": [],
}


def _connect() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH, timeout=10)
    conn.row_factory = sqlite3.Row
    return conn


def init_db() -> None:
    with closing(_connect()) as conn:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS alert_events (
                event_id TEXT PRIMARY KEY,
                timestamp_iso TEXT NOT NULL,
                demo_mode INTEGER NOT NULL,
                severity TEXT NOT NULL,
                fusion_score REAL NOT NULL,
                trigger_sources_json TEXT NOT NULL,
                location_json TEXT NOT NULL,
                snapshot_json TEXT NOT NULL,
                actions_taken_json TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS settings (
                key TEXT PRIMARY KEY,
                value_json TEXT NOT NULL
            )
            """
        )
        for key, value in DEFAULT_SETTINGS.items():
            conn.execute(
                "INSERT OR IGNORE INTO settings (key, value_json) VALUES (?, ?)",
                (key, json.dumps(value)),
            )
        conn.commit()


def get_settings() -> dict[str, Any]:
    settings = dict(DEFAULT_SETTINGS)
    with closing(_connect()) as conn:
        rows = conn.execute("SELECT key, value_json FROM settings").fetchall()
    for row in rows:
        settings[row["key"]] = json.loads(row["value_json"])
    return settings


def update_settings(patch: dict[str, Any]) -> dict[str, Any]:
    with closing(_connect()) as conn:
        for key, value in patch.items():
            if key not in DEFAULT_SETTINGS:
                continue
            conn.execute(
                """
                INSERT INTO settings (key, value_json)
                VALUES (?, ?)
                ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json
                """,
                (key, json.dumps(value)),
            )
        conn.commit()
    return get_settings()


def save_alert_event(event: dict[str, Any]) -> None:
    with closing(_connect()) as conn:
        conn.execute(
            """
            INSERT OR REPLACE INTO alert_events (
                event_id,
                timestamp_iso,
                demo_mode,
                severity,
                fusion_score,
                trigger_sources_json,
                location_json,
                snapshot_json,
                actions_taken_json
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                event["event_id"],
                event["timestamp_iso"],
                1 if event["demo_mode"] else 0,
                event["severity"],
                float(event["fusion_score"]),
                json.dumps(event["trigger_sources"]),
                json.dumps(event["location"]),
                json.dumps(event["snapshot"]),
                json.dumps(event["actions_taken"]),
            ),
        )
        conn.commit()


def list_alert_events(
    limit: int = 50,
    demo_mode: Optional[bool] = None,
) -> list[dict[str, Any]]:
    query = "SELECT * FROM alert_events"
    params: list[Any] = []
    if demo_mode is not None:
        query += " WHERE demo_mode = ?"
        params.append(1 if demo_mode else 0)
    query += " ORDER BY timestamp_iso DESC LIMIT ?"
    params.append(limit)

    with closing(_connect()) as conn:
        rows = conn.execute(query, params).fetchall()

    return [
        {
            "event_id": row["event_id"],
            "timestamp_iso": row["timestamp_iso"],
            "demo_mode": bool(row["demo_mode"]),
            "severity": row["severity"],
            "fusion_score": row["fusion_score"],
            "trigger_sources": json.loads(row["trigger_sources_json"]),
            "location": json.loads(row["location_json"]),
            "snapshot": json.loads(row["snapshot_json"]),
            "actions_taken": json.loads(row["actions_taken_json"]),
        }
        for row in rows
    ]


def clear_alert_events(demo_only: bool = True) -> int:
    with closing(_connect()) as conn:
        if demo_only:
            cur = conn.execute("DELETE FROM alert_events WHERE demo_mode = 1")
        else:
            cur = conn.execute("DELETE FROM alert_events")
        conn.commit()
        return cur.rowcount
