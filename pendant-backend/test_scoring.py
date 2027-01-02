"""Quick smoke tests: run `python test_scoring.py`."""

import math
import sqlite3
from datetime import datetime, timezone

from db_common import CELL_DEG, init_schema
from emergency_contacts import normalize_e164
from scoring import load_config, score_route_coords


def _cell(lat: float, lon: float) -> tuple[int, int]:
    return int(math.floor(lat / CELL_DEG)), int(math.floor(lon / CELL_DEG))


def test_phone_normalization() -> None:
    assert normalize_e164("98765 43210") == "+919876543210"
    assert normalize_e164("09876543210") == "+919876543210"
    assert normalize_e164("+91-98765-43210") == "+919876543210"
    assert normalize_e164("+14155550199") == "+14155550199"


def test_lit_route_beats_unlit_hazard_route() -> None:
    conn = sqlite3.connect(":memory:")
    conn.row_factory = sqlite3.Row
    init_schema(conn)
    cfg = load_config()
    now = datetime.now(timezone.utc)

    # Safe corridor near (22.5700, 88.3600)
    cl, cn = _cell(22.5700, 88.3600)
    conn.execute(
        "INSERT INTO road_points (highway, lit, name, lat, lon, cell_lat, cell_lon) VALUES (?, ?, ?, ?, ?, ?, ?)",
        ("primary", "yes", "Main Rd", 22.5700, 88.3600, cl, cn),
    )
    conn.execute(
        "INSERT INTO pois (osm_id, category, name, lat, lon, cell_lat, cell_lon, opening_hours, phone) "
        "VALUES (?, ?, ?, ?, ?, ?, ?, '', '')",
        ("n1", "police", "Police Post", 22.5702, 88.3601, cl, cn),
    )

    # Risky corridor near (22.5900, 88.3900)
    cl2, cn2 = _cell(22.5900, 88.3900)
    conn.execute(
        "INSERT INTO road_points (highway, lit, name, lat, lon, cell_lat, cell_lon) VALUES (?, ?, ?, ?, ?, ?, ?)",
        ("track", "no", "Dark Lane", 22.5900, 88.3900, cl2, cn2),
    )
    conn.execute(
        "INSERT INTO hazard_reports (category, severity, note, lat, lon, cell_lat, cell_lon, created_at) "
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        ("No streetlights", 4, "Pitch dark", 22.5900, 88.3900, cl2, cn2, now.isoformat()),
    )

    safe_res = score_route_coords(conn, [(22.5700, 88.3600), (22.5705, 88.3605)], time_mode="night", cfg=cfg, now_utc=now)
    risk_res = score_route_coords(conn, [(22.5900, 88.3900), (22.5905, 88.3905)], time_mode="night", cfg=cfg, now_utc=now)
    assert safe_res["safety_score"] > risk_res["safety_score"], (safe_res, risk_res)
    print(f"OK: safe={safe_res['safety_score']} vs risky={risk_res['safety_score']}")


if __name__ == "__main__":
    test_phone_normalization()
    test_lit_route_beats_unlit_hazard_route()
    print("All smoke tests passed.")
