"""
Builds/refreshes `pois` and `road_points` from a Geofabrik .osm.pbf extract.
Existing `emergency_contacts` and `hazard_reports` tables are preserved.

Usage:
    python build_safety_db.py --pbf data/eastern-zone-latest.osm.pbf \
        --bbox 22.35,88.15,22.78,88.55
"""

from __future__ import annotations

import argparse
import math
import sqlite3
from datetime import datetime, timezone
from pathlib import Path

import osmium

from db_common import CELL_DEG, DB_PATH, init_schema

DEFAULT_BBOX = (22.35, 88.15, 22.78, 88.55)  # min_lat, min_lon, max_lat, max_lon (Kolkata metro)

KEEP_HIGHWAYS = {
    "primary",
    "primary_link",
    "secondary",
    "secondary_link",
    "tertiary",
    "tertiary_link",
    "residential",
    "living_street",
    "pedestrian",
    "footway",
    "cycleway",
    "unclassified",
    "service",
    "track",
    "path",
    "steps",
}


def cell_of(lat: float, lon: float) -> tuple[int, int]:
    return int(math.floor(lat / CELL_DEG)), int(math.floor(lon / CELL_DEG))


def classify_poi(tags: osmium.osm.TagList) -> str | None:
    amenity = tags.get("amenity", "")
    shop = tags.get("shop", "")
    railway = tags.get("railway", "")
    public_transport = tags.get("public_transport", "")
    highway = tags.get("highway", "")

    if amenity == "police":
        return "police"
    if amenity == "hospital":
        return "hospital"
    if amenity in {"clinic", "doctors"}:
        return "clinic"
    if amenity == "pharmacy":
        return "pharmacy"
    if amenity == "fuel":
        return "fuel"
    if amenity in {"atm", "bank"}:
        return "atm_bank"
    if amenity in {"cafe", "restaurant", "fast_food"}:
        return "cafe_food"
    if shop in {"convenience", "supermarket", "chemist", "department_store"}:
        return "convenience"
    if railway in {"station", "subway_entrance", "tram_stop"} or public_transport == "station" or highway == "bus_stop":
        return "transit"
    return None


class SafetyExtractor(osmium.SimpleHandler):
    def __init__(self, bbox: tuple[float, float, float, float], batch_conn: sqlite3.Connection) -> None:
        super().__init__()
        self.min_lat, self.min_lon, self.max_lat, self.max_lon = bbox
        self.conn = batch_conn
        self.pois_buf: list[tuple] = []
        self.roads_buf: list[tuple] = []
        self.poi_count = 0
        self.road_count = 0

    def _in_bbox(self, lat: float, lon: float) -> bool:
        return self.min_lat <= lat <= self.max_lat and self.min_lon <= lon <= self.max_lon

    def _flush_pois(self) -> None:
        if not self.pois_buf:
            return
        self.conn.executemany(
            "INSERT INTO pois (osm_id, category, name, lat, lon, cell_lat, cell_lon, opening_hours, phone) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
            self.pois_buf,
        )
        self.poi_count += len(self.pois_buf)
        self.pois_buf.clear()

    def _flush_roads(self) -> None:
        if not self.roads_buf:
            return
        self.conn.executemany(
            "INSERT INTO road_points (highway, lit, name, lat, lon, cell_lat, cell_lon) "
            "VALUES (?, ?, ?, ?, ?, ?, ?)",
            self.roads_buf,
        )
        self.road_count += len(self.roads_buf)
        self.roads_buf.clear()

    def node(self, n: osmium.osm.Node) -> None:
        if not n.location.valid():
            return
        lat, lon = n.location.lat, n.location.lon
        if not self._in_bbox(lat, lon):
            return
        cat = classify_poi(n.tags)
        if not cat:
            return
        name = n.tags.get("name") or n.tags.get("brand") or cat.replace("_", " ").title()
        phone = n.tags.get("phone") or n.tags.get("contact:phone") or ""
        opening = n.tags.get("opening_hours", "")
        clat, clon = cell_of(lat, lon)
        self.pois_buf.append((f"n{n.id}", cat, name, lat, lon, clat, clon, opening, phone))
        if len(self.pois_buf) >= 2000:
            self._flush_pois()

    def way(self, w: osmium.osm.Way) -> None:
        hw = w.tags.get("highway", "")
        cat = classify_poi(w.tags)

        # Sample road points (~every 2nd-3rd node) for fast lighting/road lookup.
        if hw in KEEP_HIGHWAYS:
            lit = (w.tags.get("lit") or "unknown").lower()
            name = w.tags.get("name", "")
            last_lat = last_lon = None
            for node_ref in w.nodes:
                try:
                    if not node_ref.location.valid():
                        continue
                    lat, lon = node_ref.location.lat, node_ref.location.lon
                except osmium.InvalidLocationError:
                    continue
                if not self._in_bbox(lat, lon):
                    continue
                if last_lat is not None and abs(lat - last_lat) < 0.00045 and abs(lon - last_lon) < 0.00045:
                    continue
                last_lat, last_lon = lat, lon
                clat, clon = cell_of(lat, lon)
                self.roads_buf.append((hw, lit, name, lat, lon, clat, clon))
                if len(self.roads_buf) >= 4000:
                    self._flush_roads()

        # Also capture building/polygon POIs (hospitals, police stations, malls) using centroid.
        if cat:
            lats, lons = [], []
            for node_ref in w.nodes:
                try:
                    if node_ref.location.valid():
                        lats.append(node_ref.location.lat)
                        lons.append(node_ref.location.lon)
                except osmium.InvalidLocationError:
                    continue
            if lats:
                lat = sum(lats) / len(lats)
                lon = sum(lons) / len(lons)
                if self._in_bbox(lat, lon):
                    name = w.tags.get("name") or w.tags.get("brand") or cat.replace("_", " ").title()
                    phone = w.tags.get("phone") or w.tags.get("contact:phone") or ""
                    opening = w.tags.get("opening_hours", "")
                    clat, clon = cell_of(lat, lon)
                    self.pois_buf.append((f"w{w.id}", cat, name, lat, lon, clat, clon, opening, phone))
                    if len(self.pois_buf) >= 2000:
                        self._flush_pois()

    def finish(self) -> None:
        self._flush_pois()
        self._flush_roads()


def parse_bbox(text: str) -> tuple[float, float, float, float]:
    parts = [float(p.strip()) for p in text.split(",")]
    if len(parts) != 4:
        raise argparse.ArgumentTypeError("bbox must be min_lat,min_lon,max_lat,max_lon")
    return parts[0], parts[1], parts[2], parts[3]


def main() -> None:
    parser = argparse.ArgumentParser(description="Build URJAA Safe Route SQLite DB from .osm.pbf")
    parser.add_argument("--pbf", required=True, help="Path to Geofabrik .osm.pbf file")
    parser.add_argument("--db", default=str(DB_PATH), help="Output SQLite DB path")
    parser.add_argument(
        "--bbox",
        type=parse_bbox,
        default=DEFAULT_BBOX,
        help="min_lat,min_lon,max_lat,max_lon (defaults to Kolkata metro area)",
    )
    args = parser.parse_args()

    pbf_path = Path(args.pbf)
    if not pbf_path.exists():
        raise FileNotFoundError(f"PBF file not found: {pbf_path}")

    db_path = Path(args.db)
    db_path.parent.mkdir(parents=True, exist_ok=True)

    conn = sqlite3.connect(str(db_path))
    try:
        init_schema(conn)
        conn.execute("PRAGMA journal_mode=WAL;")
        conn.execute("PRAGMA synchronous=OFF;")
        with conn:
            conn.execute("DELETE FROM pois")
            conn.execute("DELETE FROM road_points")
            handler = SafetyExtractor(args.bbox, conn)
            print(f"Scanning {pbf_path.name} with bbox={args.bbox} ...")
            handler.apply_file(str(pbf_path), locations=True)
            handler.finish()
            now_iso = datetime.now(timezone.utc).isoformat()
            conn.executemany(
                "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)",
                [
                    ("last_osm_build", now_iso),
                    ("source_pbf", pbf_path.name),
                    ("bbox", ",".join(str(x) for x in args.bbox)),
                    ("poi_count", str(handler.poi_count)),
                    ("road_point_count", str(handler.road_count)),
                ],
            )
        print(f"Done: {handler.poi_count} POIs, {handler.road_count} road points → {db_path}")
    finally:
        conn.close()


if __name__ == "__main__":
    main()
