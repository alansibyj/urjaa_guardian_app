"""FastAPI router + offline SQLite reader for URJAA's 3 emergency mobile numbers."""

from __future__ import annotations

import re
import sqlite3
from datetime import datetime, timezone

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field, field_validator, model_validator

from db_common import get_db, verify_bearer_token

router = APIRouter(prefix="/api/settings", tags=["settings"])

_STRIP_RE = re.compile(r"[\s\-().]")
_IN_LOCAL_RE = re.compile(r"^[6-9]\d{9}$")
_IN_E164_RE = re.compile(r"^\+91[6-9]\d{9}$")
_E164_RE = re.compile(r"^\+[1-9]\d{6,14}$")


def normalize_e164(raw: str) -> str:
    cleaned = _STRIP_RE.sub("", raw.strip())
    if cleaned.startswith("00"):
        cleaned = "+" + cleaned[2:]
    if cleaned.startswith("+"):
        if cleaned.startswith("+91"):
            if not _IN_E164_RE.fullmatch(cleaned):
                raise ValueError("Indian mobile numbers must be +91 followed by 10 digits starting with 6-9.")
            return cleaned
        if not _E164_RE.fullmatch(cleaned):
            raise ValueError("Use E.164 format (+countrycode followed by 7-15 digits).")
        return cleaned
    if _IN_LOCAL_RE.fullmatch(cleaned):
        return "+91" + cleaned
    if len(cleaned) == 11 and cleaned.startswith("0") and _IN_LOCAL_RE.fullmatch(cleaned[1:]):
        return "+91" + cleaned[1:]
    if len(cleaned) == 12 and cleaned.startswith("91") and _IN_LOCAL_RE.fullmatch(cleaned[2:]):
        return "+" + cleaned
    raise ValueError("Enter a 10-digit Indian mobile number or an E.164 number like +919876543210.")


class ContactInput(BaseModel):
    slot: int = Field(ge=1, le=3)
    name: str = Field(min_length=1, max_length=60)
    phone: str = Field(min_length=7, max_length=24)
    relationship: str = Field(default="", max_length=40)
    send_sms: bool = True
    make_call: bool = True

    @field_validator("name", mode="after")
    @classmethod
    def clean_name(cls, v: str) -> str:
        s = v.strip()
        if not s:
            raise ValueError("Contact name cannot be blank.")
        return s

    @field_validator("relationship", mode="after")
    @classmethod
    def clean_relationship(cls, v: str) -> str:
        return v.strip()

    @field_validator("phone", mode="after")
    @classmethod
    def clean_phone(cls, v: str) -> str:
        return normalize_e164(v)


class ContactsUpdateRequest(BaseModel):
    contacts: list[ContactInput] = Field(min_length=1, max_length=3)

    @model_validator(mode="after")
    def ensure_unique_slots_and_phones(self) -> "ContactsUpdateRequest":
        slots = [c.slot for c in self.contacts]
        if len(slots) != len(set(slots)):
            raise ValueError("Each contact must use a unique slot (1, 2, or 3).")
        phones = [c.phone for c in self.contacts]
        if len(phones) != len(set(phones)):
            raise ValueError("Duplicate mobile numbers are not allowed.")
        return self


def _serialize_rows(rows: list[sqlite3.Row]) -> list[dict]:
    return [
        {
            "slot": int(r["slot"]),
            "name": r["name"],
            "phone": r["phone"],
            "relationship": r["relationship"],
            "send_sms": bool(r["send_sms"]),
            "make_call": bool(r["make_call"]),
            "updated_at": r["updated_at"],
        }
        for r in rows
    ]


@router.get("/emergency-contacts")
def get_emergency_contacts(_user: str = Depends(verify_bearer_token)):
    with get_db() as conn:
        rows = conn.execute(
            "SELECT slot, name, phone, relationship, send_sms, make_call, updated_at "
            "FROM emergency_contacts ORDER BY slot ASC"
        ).fetchall()
    return {"contacts": _serialize_rows(rows), "max_slots": 3}


@router.put("/emergency-contacts")
def update_emergency_contacts(
    body: ContactsUpdateRequest,
    _user: str = Depends(verify_bearer_token),
):
    now_iso = datetime.now(timezone.utc).isoformat()
    ordered = sorted(body.contacts, key=lambda c: c.slot)
    rows_to_insert = [
        (
            c.slot,
            c.name,
            c.phone,
            c.relationship,
            1 if c.send_sms else 0,
            1 if c.make_call else 0,
            now_iso,
        )
        for c in ordered
    ]

    with get_db() as conn:
        conn.execute("DELETE FROM emergency_contacts")
        conn.executemany(
            "INSERT INTO emergency_contacts "
            "(slot, name, phone, relationship, send_sms, make_call, updated_at) "
            "VALUES (?, ?, ?, ?, ?, ?, ?)",
            rows_to_insert,
        )
        rows = conn.execute(
            "SELECT slot, name, phone, relationship, send_sms, make_call, updated_at "
            "FROM emergency_contacts ORDER BY slot ASC"
        ).fetchall()

    return {"contacts": _serialize_rows(rows), "updated_at": now_iso}


def get_emergency_numbers(channel: str = "sms") -> list[str]:
    """Direct SQLite helper for the Pendant Hub's offline 4G LTE SOS script."""
    if channel not in {"sms", "call"}:
        raise ValueError("channel must be 'sms' or 'call'")
    col = "send_sms" if channel == "sms" else "make_call"
    with get_db() as conn:
        rows = conn.execute(
            f"SELECT phone FROM emergency_contacts WHERE {col} = 1 ORDER BY slot ASC"
        ).fetchall()
    return [str(r["phone"]) for r in rows]
