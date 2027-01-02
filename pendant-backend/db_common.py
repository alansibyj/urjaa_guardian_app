"""Shared SQLite connection, schema initialization, and fail-closed Bearer auth."""

from __future__ import annotations

import hmac
import os
import sqlite3
from contextlib import contextmanager
from pathlib import Path
from typing import Generator

from fastapi import Header, HTTPException

DB_PATH = Path(
    os.getenv("URJAA_DB_PATH") or os.getenv("SAFE_ROUTE_DB_PATH", "data/safe_route.db")
)
WRITE_TOKEN = os.getenv("SAFE_ROUTE_WRITE_TOKEN", "").strip()
CELL_DEG = 0.005  # ~550 m grid cell at mid-low latitudes


def init_schema(conn: sqlite3.Connection) -> None:
    conn.executescript(
        """
        CREATE TABLE IF NOT EXISTS meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS pois (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            osm_id TEXT,
            category TEXT NOT NULL,
            name TEXT NOT NULL,
            lat REAL NOT NULL,
            lon REAL NOT NULL,
            cell_lat INTEGER NOT NULL,
            cell_lon INTEGER NOT NULL,
            opening_hours TEXT NOT NULL DEFAULT '',
            phone TEXT NOT NULL DEFAULT ''
        );
        CREATE INDEX IF NOT EXISTS idx_pois_cell ON pois(cell_lat, cell_lon);
        CREATE INDEX IF NOT EXISTS idx_pois_cat ON pois(category);

        CREATE TABLE IF NOT EXISTS road_points (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            highway TEXT NOT NULL,
            lit TEXT NOT NULL DEFAULT 'unknown',
            name TEXT NOT NULL DEFAULT '',
            lat REAL NOT NULL,
            lon REAL NOT NULL,
            cell_lat INTEGER NOT NULL,
            cell_lon INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_roads_cell ON road_points(cell_lat, cell_lon);

        CREATE TABLE IF NOT EXISTS hazard_reports (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            category TEXT NOT NULL,
            severity INTEGER NOT NULL CHECK(severity BETWEEN 1 AND 5),
            note TEXT NOT NULL DEFAULT '',
            lat REAL NOT NULL,
            lon REAL NOT NULL,
            cell_lat INTEGER NOT NULL,
            cell_lon INTEGER NOT NULL,
            created_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_hazards_cell ON hazard_reports(cell_lat, cell_lon);

        CREATE TABLE IF NOT EXISTS emergency_contacts (
            slot INTEGER PRIMARY KEY CHECK(slot BETWEEN 1 AND 3),
            name TEXT NOT NULL,
            phone TEXT NOT NULL UNIQUE,
            relationship TEXT NOT NULL DEFAULT '',
            send_sms INTEGER NOT NULL DEFAULT 1,
            make_call INTEGER NOT NULL DEFAULT 1,
            updated_at TEXT NOT NULL
        );
        """
    )


@contextmanager
def get_db() -> Generator[sqlite3.Connection, None, None]:
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(DB_PATH), check_same_thread=False)
    conn.row_factory = sqlite3.Row
    try:
        with conn:
            init_schema(conn)
            yield conn
    finally:
        conn.close()


def verify_bearer_token(authorization: str | None = Header(default=None)) -> str:
    """
    Fail-closed Bearer guard for writing hazard reports and reading/updating PII contacts.
    Replace with `Depends(get_current_user)` once /auth/login issues per-user tokens.
    """
    if not WRITE_TOKEN:
        raise HTTPException(
            status_code=503,
            detail="Write/settings endpoints are locked until SAFE_ROUTE_WRITE_TOKEN is set.",
        )
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=401,
            detail="Authorization header with Bearer token is required.",
        )
    supplied = authorization.removeprefix("Bearer ").strip()
    if not hmac.compare_digest(supplied, WRITE_TOKEN):
        raise HTTPException(status_code=401, detail="Invalid auth token.")
    return "guardian-token"
