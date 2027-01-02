from __future__ import annotations

import asyncio
import time
import uuid
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Literal, Optional

from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Query, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

# Load .env before local imports so URJAA_DB_PATH, tokens, and API keys are ready.
load_dotenv(Path(__file__).resolve().parent / ".env")
load_dotenv()

import database
from db_common import get_db, init_schema
from emergency_contacts import router as emergency_contacts_router
from fusion import evaluate_fusion
from providers import DemoProvider, LiveProvider, ScenarioType
from safe_route import router as safe_route_router

ModeType = Literal["demo", "live"]
ALERT_COOLDOWN_SEC = 15.0


class ModeRequest(BaseModel):
    mode: ModeType


class ScenarioRequest(BaseModel):
    scenario: ScenarioType


class GpsPayload(BaseModel):
    fix: Optional[bool] = None
    lat: Optional[float] = None
    lng: Optional[float] = None


class AudioPayload(BaseModel):
    detector: Optional[str] = None
    keyword_hit: Optional[bool] = None
    confidence: Optional[float] = Field(default=None, ge=0.0, le=1.0)


class PendantIngest(BaseModel):
    battery_pct: Optional[int] = Field(default=None, ge=0, le=100)
    lte_connected: Optional[bool] = None
    gps: Optional[GpsPayload] = None
    audio: Optional[AudioPayload] = None


class LeftWatchIngest(BaseModel):
    battery_pct: Optional[int] = Field(default=None, ge=0, le=100)
    heart_rate_bpm: Optional[float] = Field(default=None, ge=20, le=260)
    spo2_pct: Optional[float] = Field(default=None, ge=50, le=100)
    gsr_raw: Optional[int] = Field(default=None, ge=0, le=4095)
    stress_score: Optional[float] = Field(default=None, ge=0.0, le=1.0)
    motion_flag: Optional[str] = None


class RightBandIngest(BaseModel):
    battery_pct: Optional[int] = Field(default=None, ge=0, le=100)
    motion_flag: Optional[str] = None
    cutoff_switch_on: Optional[bool] = None
    armed: Optional[bool] = None
    manual_trigger: Optional[bool] = None


class SettingsPatch(BaseModel):
    hr_elevated_bpm: Optional[float] = Field(default=None, ge=60, le=200)
    hr_alert_bpm: Optional[float] = Field(default=None, ge=80, le=240)
    elevated_threshold: Optional[float] = Field(default=None, ge=0.1, le=0.95)
    alert_threshold: Optional[float] = Field(default=None, ge=0.2, le=1.0)
    gsr_baseline: Optional[int] = Field(default=None, ge=0, le=4095)
    gsr_alert_delta: Optional[int] = Field(default=None, ge=10, le=4095)
    gsr_increases_with_stress: Optional[bool] = None
    audio_alert_conf: Optional[float] = Field(default=None, ge=0.1, le=1.0)
    node_timeout_sec: Optional[float] = Field(default=None, ge=1.0, le=60.0)
    emergency_contacts: Optional[list[dict[str, str]]] = None


class ConnectionManager:
    def __init__(self) -> None:
        self.active: list[WebSocket] = []

    async def connect(self, ws: WebSocket) -> None:
        await ws.accept()
        self.active.append(ws)

    def disconnect(self, ws: WebSocket) -> None:
        if ws in self.active:
            self.active.remove(ws)

    async def broadcast(self, payload: dict[str, Any]) -> None:
        for ws in list(self.active):
            try:
                await ws.send_json(payload)
            except Exception:
                self.disconnect(ws)


class AppState:
    def __init__(self) -> None:
        self.mode: ModeType = "demo"
        self.demo = DemoProvider()
        self.live = LiveProvider()
        self.ws = ConnectionManager()
        self.latest_packet: dict[str, Any] = {}
        self.last_alert_ts: float = 0.0
        self.settings: dict[str, Any] = {}


state = AppState()


def _build_event(packet: dict[str, Any], trigger_sources: list[str]) -> dict[str, Any]:
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d_%H%M%S")
    gps = packet["pendant"]["gps"]
    left = packet["left_watch"]
    audio = packet["pendant"]["audio"]
    return {
        "event_id": f"evt_{stamp}_{uuid.uuid4().hex[:6]}",
        "timestamp_iso": packet["timestamp_iso"],
        "demo_mode": bool(packet["demo_mode"]),
        "severity": packet["system_state"],
        "fusion_score": packet["fusion_score"],
        "trigger_sources": trigger_sources,
        "location": {"lat": gps.get("lat"), "lng": gps.get("lng")},
        "snapshot": {
            "heart_rate_bpm": left.get("heart_rate_bpm"),
            "gsr_raw": left.get("gsr_raw"),
            "audio_confidence": audio.get("confidence"),
        },
        # Driver stubs stay False until real SIMCom A7670C / cloud / BLE actions execute.
        "actions_taken": {
            "sms_sent": False,
            "cloud_uploaded": False,
            "watch_haptic": False,
        },
    }


async def _tick_once() -> dict[str, Any]:
    raw = state.demo.sample() if state.mode == "demo" else state.live.sample()
    packet, trigger_sources = evaluate_fusion(raw, state.settings)
    state.latest_packet = packet

    now = time.monotonic()
    if packet["system_state"] == "alert":
        if (now - state.last_alert_ts) >= ALERT_COOLDOWN_SEC:
            event = _build_event(packet, trigger_sources)
            database.save_alert_event(event)
            state.last_alert_ts = now
    else:
        state.last_alert_ts = 0.0

    await state.ws.broadcast(packet)
    return packet


async def _stream_loop() -> None:
    while True:
        await _tick_once()
        await asyncio.sleep(1.0)


@asynccontextmanager
async def lifespan(_: FastAPI):
    database.init_db()
    with get_db() as conn:
        init_schema(conn)

    state.settings = database.get_settings()
    stored_mode = state.settings.get("mode", "demo")
    state.mode = stored_mode if stored_mode in ("demo", "live") else "demo"
    state.live.set_timeout(float(state.settings.get("node_timeout_sec", 5.0)))

    await _tick_once()
    task = asyncio.create_task(_stream_loop())
    try:
        yield
    finally:
        task.cancel()
        try:
            await task
        except asyncio.CancelledError:
            pass


app = FastAPI(title="URJAA Pendant Hub API", version="0.1.0", lifespan=lifespan)

# Open CORS for local LAN testing; tighten origins before any public cloud deployment.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["GET", "POST", "PUT", "DELETE", "PATCH", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "Accept", "Origin", "X-Requested-With"],
)

# Routers already carry their own prefixes (/api/safe-route and /api/settings).
app.include_router(safe_route_router)
app.include_router(emergency_contacts_router)


@app.get("/api/v1/health")
async def health() -> dict[str, Any]:
    return {
        "status": "ok",
        "mode": state.mode,
        "demo_scenario": state.demo.scenario if state.mode == "demo" else None,
        "data_health": state.latest_packet.get("data_health"),
        "ws_clients": len(state.ws.active),
    }


@app.get("/api/v1/telemetry/latest")
async def latest_telemetry() -> dict[str, Any]:
    return state.latest_packet


@app.get("/api/v1/mode")
async def get_mode() -> dict[str, Any]:
    return {
        "mode": state.mode,
        "demo_mode": state.mode == "demo",
        "demo_scenario": state.demo.scenario,
    }


@app.post("/api/v1/mode")
async def set_mode(req: ModeRequest) -> dict[str, Any]:
    state.mode = req.mode
    state.last_alert_ts = 0.0
    state.settings = database.update_settings({"mode": req.mode})
    packet = await _tick_once()
    return {"mode": state.mode, "demo_mode": state.mode == "demo", "latest": packet}


@app.post("/api/v1/demo/scenario")
async def set_demo_scenario(req: ScenarioRequest) -> dict[str, Any]:
    if state.mode != "demo":
        raise HTTPException(
            status_code=409,
            detail="Cannot trigger simulated scenarios while in live mode. Switch to demo mode first.",
        )
    state.demo.set_scenario(req.scenario)
    state.last_alert_ts = 0.0
    packet = await _tick_once()
    return {"scenario": req.scenario, "latest": packet}


@app.post("/api/v1/ingest/pendant")
async def ingest_pendant(payload: PendantIngest) -> dict[str, Any]:
    state.live.update_pendant(payload.model_dump(exclude_unset=True))
    packet = await _tick_once() if state.mode == "live" else state.latest_packet
    return {"accepted": True, "mode": state.mode, "latest": packet}


@app.post("/api/v1/ingest/left_watch")
async def ingest_left_watch(payload: LeftWatchIngest) -> dict[str, Any]:
    state.live.update_left_watch(payload.model_dump(exclude_unset=True))
    packet = await _tick_once() if state.mode == "live" else state.latest_packet
    return {"accepted": True, "mode": state.mode, "latest": packet}


@app.post("/api/v1/ingest/right_band")
async def ingest_right_band(payload: RightBandIngest) -> dict[str, Any]:
    state.live.update_right_band(payload.model_dump(exclude_unset=True))
    packet = await _tick_once() if state.mode == "live" else state.latest_packet
    return {"accepted": True, "mode": state.mode, "latest": packet}


@app.get("/api/v1/events")
async def get_events(
    limit: int = Query(default=50, ge=1, le=500),
    demo_mode: Optional[bool] = Query(default=None),
) -> list[dict[str, Any]]:
    return database.list_alert_events(limit=limit, demo_mode=demo_mode)


@app.delete("/api/v1/events")
async def delete_events(demo_only: bool = Query(default=True)) -> dict[str, Any]:
    deleted = database.clear_alert_events(demo_only=demo_only)
    return {"deleted": deleted, "demo_only": demo_only}


@app.get("/api/v1/settings")
async def read_settings() -> dict[str, Any]:
    return {k: v for k, v in state.settings.items() if k != "mode"}


@app.put("/api/v1/settings")
async def write_settings(patch: SettingsPatch) -> dict[str, Any]:
    updates = patch.model_dump(exclude_unset=True)
    state.settings = database.update_settings(updates)
    if "node_timeout_sec" in updates and updates["node_timeout_sec"] is not None:
        state.live.set_timeout(float(updates["node_timeout_sec"]))
    return {k: v for k, v in state.settings.items() if k != "mode"}


@app.websocket("/ws/telemetry")
async def ws_telemetry(ws: WebSocket) -> None:
    await state.ws.connect(ws)
    try:
        if state.latest_packet:
            await ws.send_json(state.latest_packet)
        while True:
            await ws.receive_text()
    except WebSocketDisconnect:
        state.ws.disconnect(ws)
    except Exception:
        state.ws.disconnect(ws)
