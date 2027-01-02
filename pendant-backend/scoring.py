"""Pure-Python route safety scorer using SQLite grid lookups + scoring_config.json."""

from __future__ import annotations

import json
import math
import sqlite3
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

from db_common import CELL_DEG

CONFIG_PATH = Path(__file__).parent / "scoring_config.json"
IST = timezone(timedelta(hours=5, minutes=30))


def load_config(path: Path = CONFIG_PATH) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as fh:
        return json.load(fh)


def haversine_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6_371_000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2.0) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2.0) ** 2
    return 2.0 * r * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))


def is_night_ist(time_mode: str, cfg: dict[str, Any], now_utc: datetime | None = None) -> bool:
    if time_mode == "night":
        return True
    if time_mode == "day":
        return False
    now_ist = (now_utc or datetime.now(timezone.utc)).astimezone(IST)
    start_h = int(cfg["night_hours_ist"]["start"])
    end_h = int(cfg["night_hours_ist"]["end"])
    h = now_ist.hour
    return h >= start_h or h < end_h if start_h > end_h else start_h <= h < end_h


def _cell_range(lat: float, lon: float, radius_m: float) -> tuple[int, int, int, int]:
    dlat = radius_m / 111_320.0
    cos_lat = max(0.2, math.cos(math.radians(lat)))
    dlon = radius_m / (111_320.0 * cos_lat)
    return (
        int(math.floor((lat - dlat) / CELL_DEG)),
        int(math.floor((lat + dlat) / CELL_DEG)),
        int(math.floor((lon - dlon) / CELL_DEG)),
        int(math.floor((lon + dlon) / CELL_DEG)),
    )


def sample_polyline(
    coords: list[tuple[float, float]], spacing_m: float, max_points: int
) -> list[tuple[float, float]]:
    if not coords:
        return []
    if len(coords) == 1:
        return coords[:]
    sampled = [coords[0]]
    acc = 0.0
    for i in range(1, len(coords)):
        seg = haversine_m(coords[i - 1][0], coords[i - 1][1], coords[i][0], coords[i][1])
        acc += seg
        if acc >= spacing_m:
            sampled.append(coords[i])
            acc = 0.0
    if sampled[-1] != coords[-1]:
        sampled.append(coords[-1])
    if len(sampled) > max_points:
        step = (len(sampled) - 1) / (max_points - 1)
        sampled = [sampled[round(i * step)] for i in range(max_points)]
    return sampled


def score_point(
    conn: sqlite3.Connection,
    lat: float,
    lon: float,
    cfg: dict[str, Any],
    night: bool,
    now_utc: datetime,
) -> dict[str, Any]:
    radii = cfg["radii_m"]
    r_road = float(radii["road_lighting"])
    r_poi = float(radii["safe_poi"])
    r_haz = float(radii["hazard"])

    # 1. Road class & lighting lookup
    c1, c2, d1, d2 = _cell_range(lat, lon, r_road)
    roads = conn.execute(
        "SELECT highway, lit, lat, lon FROM road_points "
        "WHERE cell_lat BETWEEN ? AND ? AND cell_lon BETWEEN ? AND ?",
        (c1, c2, d1, d2),
    ).fetchall()
    nearest_road = None
    nearest_d = float("inf")
    for row in roads:
        dist = haversine_m(lat, lon, row["lat"], row["lon"])
        if dist <= r_road and dist < nearest_d:
            nearest_d = dist
            nearest_road = row

    if nearest_road is not None:
        hw = str(nearest_road["highway"])
        lit = str(nearest_road["lit"]).lower()
        road_score = float(cfg["road_base_scores"].get(hw, 50))
        if lit in {"yes", "24/7", "automatic", "sunset-sunrise"}:
            light_score = 96.0
        elif lit == "limited":
            light_score = 55.0
        elif lit == "no":
            light_score = 16.0
        else:
            light_score = float(cfg["road_lighting_prior"].get(hw, 42))
    else:
        road_score = 48.0
        light_score = 40.0

    # 2. Safe POIs / activity score
    c1, c2, d1, d2 = _cell_range(lat, lon, r_poi)
    pois = conn.execute(
        "SELECT category, lat, lon FROM pois "
        "WHERE cell_lat BETWEEN ? AND ? AND cell_lon BETWEEN ? AND ?",
        (c1, c2, d1, d2),
    ).fetchall()
    poi_points = cfg["poi_points"]
    raw_activity = 0.0
    cat_hits: dict[str, int] = {}
    for row in pois:
        dist = haversine_m(lat, lon, row["lat"], row["lon"])
        if dist <= r_poi:
            cat = str(row["category"])
            pts = float(poi_points.get(cat, 5))
            # Closer POIs contribute more strongly.
            raw_activity += pts * max(0.35, 1.0 - (dist / (r_poi * 1.15)))
            cat_hits[cat] = cat_hits.get(cat, 0) + 1
    activity_score = min(100.0, 22.0 + raw_activity)

    # 3. Community hazard report penalty (exponential time decay)
    c1, c2, d1, d2 = _cell_range(lat, lon, r_haz)
    hazards = conn.execute(
        "SELECT category, severity, lat, lon, created_at FROM hazard_reports "
        "WHERE cell_lat BETWEEN ? AND ? AND cell_lon BETWEEN ? AND ?",
        (c1, c2, d1, d2),
    ).fetchall()
    half_life = max(1.0, float(cfg["hazard_half_life_days"]))
    penalty = 0.0
    haz_count = 0
    for row in hazards:
        dist = haversine_m(lat, lon, row["lat"], row["lon"])
        if dist > r_haz:
            continue
        try:
            ts = datetime.fromisoformat(str(row["created_at"]))
            if ts.tzinfo is None:
                ts = ts.replace(tzinfo=timezone.utc)
        except ValueError:
            ts = now_utc
        age_days = max(0.0, (now_utc - ts).total_seconds() / 86_400.0)
        decay = 0.5 ** (age_days / half_life)
        prox = max(0.3, 1.0 - dist / (r_haz * 1.1))
        base = float(cfg["hazard_severity_base"].get(str(row["severity"]), 12))
        penalty += base * decay * prox
        haz_count += 1
    penalty = min(45.0, penalty)

    w = cfg["weights"]["night" if night else "day"]
    composite = (
        w["lighting"] * light_score
        + w["activity_and_help"] * activity_score
        + w["road_quality"] * road_score
        - penalty
    )
    composite = max(0.0, min(100.0, composite))
    return {
        "score": round(composite, 1),
        "lighting": round(light_score, 1),
        "activity": round(activity_score, 1),
        "road": round(road_score, 1),
        "penalty": round(penalty, 1),
        "hazards": haz_count,
        "hits": cat_hits,
    }


def tier_for_score(score: float, cfg: dict[str, Any]) -> str:
    if score >= float(cfg["segment_thresholds"]["safe"]):
        return "safe"
    if score >= float(cfg["segment_thresholds"]["caution"]):
        return "caution"
    return "risk"


def score_route_coords(
    conn: sqlite3.Connection,
    coords: list[tuple[float, float]],
    time_mode: str = "auto",
    cfg: dict[str, Any] | None = None,
    now_utc: datetime | None = None,
) -> dict[str, Any]:
    cfg = cfg or load_config()
    now_utc = now_utc or datetime.now(timezone.utc)
    night = is_night_ist(time_mode, cfg, now_utc)
    samples = sample_polyline(
        coords,
        spacing_m=float(cfg["sample_spacing_m"]),
        max_points=int(cfg["max_sample_points"]),
    )
    if not samples:
        return {
            "safety_score": 50.0,
            "tier": "caution",
            "mode": "night" if night else "day",
            "breakdown": {"lighting": 50.0, "activity": 50.0, "road": 50.0, "hazard_penalty": 0.0},
            "warnings": ["Insufficient route geometry."],
            "segments": [],
            "safe_poi_counts": {},
        }

    point_results = [score_point(conn, lat, lon, cfg, night, now_utc) for lat, lon in samples]
    scores = [p["score"] for p in point_results]
    # Blend mean (70%) and 20th-percentile weak link (30%) so one dark alley pulls the score down.
    sorted_s = sorted(scores)
    p20_idx = max(0, int(0.2 * (len(sorted_s) - 1)))
    final_score = round(0.7 * (sum(scores) / len(scores)) + 0.3 * sorted_s[p20_idx], 1)

    avg_light = round(sum(p["lighting"] for p in point_results) / len(point_results), 1)
    avg_act = round(sum(p["activity"] for p in point_results) / len(point_results), 1)
    avg_road = round(sum(p["road"] for p in point_results) / len(point_results), 1)
    max_pen = round(max(p["penalty"] for p in point_results), 1)

    agg_hits: dict[str, int] = {}
    for p in point_results:
        for k, v in p["hits"].items():
            agg_hits[k] = agg_hits.get(k, 0) + v

    warnings: list[str] = []
    if max_pen >= 10:
        warnings.append("Recent hazard report(s) near this route.")
    if night and avg_light < 50:
        warnings.append("Limited street-lighting data along parts of this path.")
    if avg_act < 40:
        warnings.append("Fewer open shops, clinics, or police posts nearby.")

    # Build lightweight colored segments for flutter_map PolylineLayer.
    segments: list[dict[str, Any]] = []
    for i in range(len(samples) - 1):
        seg_score = round((point_results[i]["score"] + point_results[i + 1]["score"]) / 2.0, 1)
        seg_tier = tier_for_score(seg_score, cfg)
        p_a = [samples[i][0], samples[i][1]]
        p_b = [samples[i + 1][0], samples[i + 1][1]]
        if segments and segments[-1]["tier"] == seg_tier:
            segments[-1]["points"].append(p_b)
        else:
            segments.append({"tier": seg_tier, "points": [p_a, p_b]})

    return {
        "safety_score": final_score,
        "tier": tier_for_score(final_score, cfg),
        "mode": "night" if night else "day",
        "breakdown": {
            "lighting": avg_light,
            "activity": avg_act,
            "road": avg_road,
            "hazard_penalty": max_pen,
        },
        "warnings": warnings,
        "segments": segments,
        "safe_poi_counts": agg_hits,
    }
