"""
FastAPI router for URJAA Safe Route.

Endpoints:
    GET  /api/safe-route/health
    GET  /api/safe-route/autocomplete?q=...&lat=...&lon=...
    GET  /api/safe-route/reverse?lat=...&lon=...
    POST /api/safe-route/routes
    GET  /api/safe-route/nearby-help?lat=...&lon=...&radius_m=1500
    GET  /api/safe-route/reports?lat=...&lon=...&radius_m=2000
    POST /api/safe-route/reports   (Bearer SAFE_ROUTE_WRITE_TOKEN required)
"""

from __future__ import annotations

import math
import os
from datetime import datetime, timezone
from typing import Any

import httpx
from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field

from db_common import CELL_DEG, get_db, verify_bearer_token
from scoring import haversine_m, load_config, score_route_coords

router = APIRouter(prefix="/api/safe-route", tags=["safe-route"])


def _geoapify_key() -> str:
    return os.getenv("GEOAPIFY_API_KEY", "").strip()


def _ors_key() -> str:
    return os.getenv("ORS_API_KEY", "").strip()


def _infer_maneuver(text: str) -> str:
    t = text.lower()
    if "u-turn" in t or "uturn" in t:
        return "uturn"
    if "sharp left" in t:
        return "sharp_left"
    if "slight left" in t or "keep left" in t:
        return "slight_left"
    if "left" in t:
        return "left"
    if "sharp right" in t:
        return "sharp_right"
    if "slight right" in t or "keep right" in t:
        return "slight_right"
    if "right" in t:
        return "right"
    if "roundabout" in t or "rotary" in t:
        return "roundabout"
    if "arrive" in t or "destination" in t:
        return "arrive"
    return "straight"


class RouteRequest(BaseModel):
    start_lat: float = Field(ge=-90, le=90)
    start_lon: float = Field(ge=-180, le=180)
    end_lat: float = Field(ge=-90, le=90)
    end_lon: float = Field(ge=-180, le=180)
    time_mode: str = Field(default="auto", pattern="^(auto|day|night)$")


class HazardReportIn(BaseModel):
    category: str = Field(min_length=2, max_length=40)
    severity: int = Field(ge=1, le=5)
    note: str = Field(default="", max_length=280)
    lat: float = Field(ge=-90, le=90)
    lon: float = Field(ge=-180, le=180)


@router.get("/health")
def safe_route_health() -> dict[str, Any]:
    with get_db() as conn:
        poi_cnt = conn.execute("SELECT COUNT(*) AS c FROM pois").fetchone()["c"]
        road_cnt = conn.execute("SELECT COUNT(*) AS c FROM road_points").fetchone()["c"]
        rep_cnt = conn.execute("SELECT COUNT(*) AS c FROM hazard_reports").fetchone()["c"]
        meta_rows = conn.execute("SELECT key, value FROM meta").fetchall()
    return {
        "status": "ok",
        "pois": poi_cnt,
        "road_points": road_cnt,
        "hazard_reports": rep_cnt,
        "geoapify_configured": bool(_geoapify_key()),
        "ors_configured": bool(_ors_key()),
        "meta": {r["key"]: r["value"] for r in meta_rows},
    }


@router.get("/autocomplete")
async def autocomplete(
    q: str = Query(min_length=2, max_length=160),
    lat: float | None = Query(default=None, ge=-90, le=90),
    lon: float | None = Query(default=None, ge=-180, le=180),
) -> dict[str, Any]:
    key = _geoapify_key()
    if not key:
        raise HTTPException(
            status_code=503,
            detail="GEOAPIFY_API_KEY is not configured on the backend.",
        )
    params: dict[str, str] = {
        "text": q.strip(),
        "limit": "6",
        "format": "json",
        "filter": "countrycode:in",
        "apiKey": key,
    }
    if lat is not None and lon is not None:
        # Geoapify autocomplete bias uses lon,lat order.
        params["bias"] = f"proximity:{lon},{lat}"

    async with httpx.AsyncClient(timeout=8.0) as client:
        resp = await client.get("https://api.geoapify.com/v1/geocode/autocomplete", params=params)
    if resp.status_code != 200:
        raise HTTPException(status_code=502, detail="Place search failed upstream.")
    data = resp.json()
    results = [
        {
            "label": str(item.get("formatted") or item.get("address_line1") or "Unknown place"),
            "lat": float(item["lat"]),
            "lon": float(item["lon"]),
        }
        for item in data.get("results", [])
        if "lat" in item and "lon" in item
    ]
    return {"results": results}


@router.get("/reverse")
async def reverse_geocode(
    lat: float = Query(ge=-90, le=90),
    lon: float = Query(ge=-180, le=180),
) -> dict[str, Any]:
    key = _geoapify_key()
    if not key:
        return {"label": f"{lat:.5f}, {lon:.5f}"}
    params = {"lat": str(lat), "lon": str(lon), "format": "json", "apiKey": key}
    async with httpx.AsyncClient(timeout=8.0) as client:
        resp = await client.get("https://api.geoapify.com/v1/geocode/reverse", params=params)
    if resp.status_code != 200:
        return {"label": f"{lat:.5f}, {lon:.5f}"}
    items = resp.json().get("results", [])
    label = items[0].get("formatted") if items else f"{lat:.5f}, {lon:.5f}"
    return {"label": str(label)}


async def _fetch_ors_candidates(req: RouteRequest) -> list[dict[str, Any]]:
    key = _ors_key()
    if not key:
        return []
    payload = {
        # OpenRouteService expects [lon, lat].
        "coordinates": [
            [req.start_lon, req.start_lat],
            [req.end_lon, req.end_lat],
        ],
        "alternative_routes": {
            "target_count": 3,
            "weight_factor": 1.6,
            "share_factor": 0.65,
        },
        "instructions": True,
    }
    async with httpx.AsyncClient(timeout=12.0) as client:
        resp = await client.post(
            "https://api.openrouteservice.org/v2/directions/foot-walking/geojson",
            headers={"Authorization": key, "Content-Type": "application/json"},
            json=payload,
        )
    if resp.status_code != 200:
        return []
    features = resp.json().get("features", [])
    candidates: list[dict[str, Any]] = []
    for idx, feat in enumerate(features):
        coords_lonlat = feat.get("geometry", {}).get("coordinates", [])
        coords_latlon = [(float(c[1]), float(c[0])) for c in coords_lonlat if len(c) >= 2]
        if len(coords_latlon) < 2:
            continue
        summary = feat.get("properties", {}).get("summary", {})
        steps_out: list[str] = []
        struct_steps: list[dict[str, Any]] = []
        for seg in feat.get("properties", {}).get("segments", []):
            for st in seg.get("steps", []):
                instr = str(st.get("instruction") or "").strip()
                dist = round(float(st.get("distance") or 0.0))
                dur = round(float(st.get("duration") or 0.0))
                wp = st.get("way_points") or []
                cidx = int(wp[0]) if isinstance(wp, list) and wp and isinstance(wp[0], int) else 0
                cidx = max(0, min(cidx, len(coords_latlon) - 1))
                pt = coords_latlon[cidx]
                if instr:
                    steps_out.append(f"{instr} ({dist} m)")
                    struct_steps.append(
                        {
                            "index": len(struct_steps),
                            "instruction": instr,
                            "street": str(st.get("name") or ""),
                            "distance_m": dist,
                            "duration_s": dur,
                            "maneuver": _infer_maneuver(instr),
                            "lat": pt[0],
                            "lon": pt[1],
                            "coord_index": cidx,
                        }
                    )
        candidates.append(
            {
                "id": f"ors-{idx}",
                "provider": "openrouteservice",
                "coords": coords_latlon,
                "distance_m": round(float(summary.get("distance", 0.0))),
                "duration_s": round(float(summary.get("duration", 0.0))),
                "instructions": steps_out,
                "steps": struct_steps,
            }
        )
    return candidates


async def _fetch_geoapify_candidate(req: RouteRequest) -> list[dict[str, Any]]:
    key = _geoapify_key()
    if not key:
        return []
    # Geoapify routing waypoints use lat,lon|lat,lon order.
    params = {
        "waypoints": f"{req.start_lat},{req.start_lon}|{req.end_lat},{req.end_lon}",
        "mode": "walk",
        "apiKey": key,
    }
    async with httpx.AsyncClient(timeout=12.0) as client:
        resp = await client.get("https://api.geoapify.com/v1/routing", params=params)
    if resp.status_code != 200:
        return []
    features = resp.json().get("features", [])
    if not features:
        return []
    feat = features[0]
    geom = feat.get("geometry", {})
    raw_lines = geom.get("coordinates", [])
    # Geoapify returns MultiLineString.
    coords_latlon: list[tuple[float, float]] = []
    leg_offsets: list[int] = []
    if geom.get("type") == "MultiLineString":
        for line in raw_lines:
            leg_offsets.append(len(coords_latlon))
            for c in line:
                if len(c) >= 2:
                    coords_latlon.append((float(c[1]), float(c[0])))
    elif geom.get("type") == "LineString":
        leg_offsets.append(0)
        coords_latlon = [(float(c[1]), float(c[0])) for c in raw_lines if len(c) >= 2]
    if len(coords_latlon) < 2:
        return []

    props = feat.get("properties", {})
    steps_out: list[str] = []
    struct_steps: list[dict[str, Any]] = []
    for leg_idx, leg in enumerate(props.get("legs", [])):
        base_off = leg_offsets[leg_idx] if leg_idx < len(leg_offsets) else 0
        for st in leg.get("steps", []):
            instr = str((st.get("instruction") or {}).get("text") or "").strip()
            dist = round(float(st.get("distance") or 0.0))
            dur = round(float(st.get("time") or 0.0))
            raw_from = st.get("from_index")
            cidx = base_off + int(raw_from) if isinstance(raw_from, int) else base_off
            cidx = max(0, min(cidx, len(coords_latlon) - 1))
            pt = coords_latlon[cidx]
            if instr:
                steps_out.append(f"{instr} ({dist} m)")
                struct_steps.append(
                    {
                        "index": len(struct_steps),
                        "instruction": instr,
                        "street": str(st.get("name") or ""),
                        "distance_m": dist,
                        "duration_s": dur,
                        "maneuver": _infer_maneuver(instr),
                        "lat": pt[0],
                        "lon": pt[1],
                        "coord_index": cidx,
                    }
                )
    return [
        {
            "id": "geoapify-0",
            "provider": "geoapify",
            "coords": coords_latlon,
            "distance_m": round(float(props.get("distance", 0.0))),
            "duration_s": round(float(props.get("time", 0.0))),
            "instructions": steps_out,
            "steps": struct_steps,
        }
    ]


@router.post("/routes")
async def get_safe_routes(req: RouteRequest) -> dict[str, Any]:
    candidates = await _fetch_ors_candidates(req)
    if not candidates:
        candidates = await _fetch_geoapify_candidate(req)
    if not candidates:
        raise HTTPException(
            status_code=503,
            detail="No routing provider available. Set ORS_API_KEY and/or GEOAPIFY_API_KEY.",
        )

    cfg = load_config()
    scored_routes: list[dict[str, Any]] = []
    with get_db() as conn:
        for cand in candidates:
            s = score_route_coords(conn, cand["coords"], time_mode=req.time_mode, cfg=cfg)
            scored_routes.append(
                {
                    "id": cand["id"],
                    "provider": cand["provider"],
                    "distance_m": cand["distance_m"],
                    "duration_s": cand["duration_s"],
                    "points": [[lat, lon] for lat, lon in cand["coords"]],
                    "instructions": cand["instructions"],
                    "steps": cand["steps"],
                    **s,
                }
            )

    # Label Safest, Fastest, Balanced cleanly without duplicates when only 1 route returns.
    safest = max(scored_routes, key=lambda r: r["safety_score"])
    fastest = min(scored_routes, key=lambda r: r["duration_s"])
    for r in scored_routes:
        if r["id"] == safest["id"]:
            r["label"] = "Safest"
        elif r["id"] == fastest["id"]:
            r["label"] = "Fastest"
        else:
            r["label"] = "Balanced"

    scored_routes.sort(key=lambda r: (-r["safety_score"], r["duration_s"]))
    return {
        "routes": scored_routes,
        "time_mode": scored_routes[0]["mode"],
        "helplines": cfg["emergency_helplines_in"],
    }


@router.get("/nearby-help")
def nearby_help(
    lat: float = Query(ge=-90, le=90),
    lon: float = Query(ge=-180, le=180),
    radius_m: int = Query(default=1500, ge=200, le=5000),
) -> dict[str, Any]:
    cfg = load_config()
    dlat = radius_m / 111_320.0
    dlon = radius_m / (111_320.0 * max(0.2, math.cos(math.radians(lat))))
    c1, c2 = int(math.floor((lat - dlat) / CELL_DEG)), int(math.floor((lat + dlat) / CELL_DEG))
    d1, d2 = int(math.floor((lon - dlon) / CELL_DEG)), int(math.floor((lon + dlon) / CELL_DEG))
    help_cats = ("police", "hospital", "pharmacy", "transit")

    with get_db() as conn:
        rows = conn.execute(
            "SELECT category, name, lat, lon, opening_hours, phone FROM pois "
            "WHERE cell_lat BETWEEN ? AND ? AND cell_lon BETWEEN ? AND ? "
            "AND category IN (?, ?, ?, ?)",
            (c1, c2, d1, d2, *help_cats),
        ).fetchall()

    items: list[dict[str, Any]] = []
    for r in rows:
        dist = haversine_m(lat, lon, float(r["lat"]), float(r["lon"]))
        if dist <= radius_m:
            items.append(
                {
                    "category": r["category"],
                    "name": r["name"],
                    "lat": float(r["lat"]),
                    "lon": float(r["lon"]),
                    "distance_m": round(dist),
                    "opening_hours": r["opening_hours"],
                    "phone": r["phone"],
                }
            )
    items.sort(key=lambda x: x["distance_m"])
    return {
        "places": items[:30],
        "helplines": cfg["emergency_helplines_in"],
    }


@router.get("/reports")
def list_reports(
    lat: float = Query(ge=-90, le=90),
    lon: float = Query(ge=-180, le=180),
    radius_m: int = Query(default=2500, ge=200, le=10000),
) -> dict[str, Any]:
    dlat = radius_m / 111_320.0
    dlon = radius_m / (111_320.0 * max(0.2, math.cos(math.radians(lat))))
    c1, c2 = int(math.floor((lat - dlat) / CELL_DEG)), int(math.floor((lat + dlat) / CELL_DEG))
    d1, d2 = int(math.floor((lon - dlon) / CELL_DEG)), int(math.floor((lon + dlon) / CELL_DEG))

    with get_db() as conn:
        rows = conn.execute(
            "SELECT id, category, severity, note, lat, lon, created_at FROM hazard_reports "
            "WHERE cell_lat BETWEEN ? AND ? AND cell_lon BETWEEN ? AND ? "
            "ORDER BY created_at DESC LIMIT 60",
            (c1, c2, d1, d2),
        ).fetchall()

    out = []
    for r in rows:
        dist = haversine_m(lat, lon, float(r["lat"]), float(r["lon"]))
        if dist <= radius_m:
            out.append(
                {
                    "id": int(r["id"]),
                    "category": r["category"],
                    "severity": int(r["severity"]),
                    "note": r["note"],
                    "lat": float(r["lat"]),
                    "lon": float(r["lon"]),
                    "distance_m": round(dist),
                    "created_at": r["created_at"],
                }
            )
    return {"reports": out}


@router.post("/reports")
def submit_report(
    body: HazardReportIn,
    _user: str = Depends(verify_bearer_token),
) -> dict[str, Any]:
    clat = int(math.floor(body.lat / CELL_DEG))
    clon = int(math.floor(body.lon / CELL_DEG))
    now_iso = datetime.now(timezone.utc).isoformat()
    with get_db() as conn:
        cur = conn.execute(
            "INSERT INTO hazard_reports (category, severity, note, lat, lon, cell_lat, cell_lon, created_at) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (body.category.strip(), body.severity, body.note.strip(), body.lat, body.lon, clat, clon, now_iso),
        )
        new_id = cur.lastrowid
    return {
        "id": int(new_id),
        "category": body.category.strip(),
        "severity": body.severity,
        "note": body.note.strip(),
        "lat": body.lat,
        "lon": body.lon,
        "created_at": now_iso,
    }
