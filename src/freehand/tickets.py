"""Ticket origin registry: which FreeHand session filed a Taiga ticket.

Used by the web message endpoint to route a ticket wake (a `ticket #<ref> ...` message the-house delivers)
to the session that filed it, and to bind a new session when a ticket has no origin.
"""
from __future__ import annotations

import json
import os
import re
import time
from pathlib import Path

from freehand.runtime import auth

TICKET = re.compile(r"^\s*ticket #(\d+)\s+\(issue,\s*project\s+\d+\s*/\s*the-house\)", re.I)
SUBJECT = re.compile(r"^\s*ticket #\d+\s+\([^)]*\)\s*(.*?)(?:\s+—\s+@\S+\s+replied|$)", re.S)


def path() -> Path:
    return auth.home() / "ticket-origins.json"


def load() -> dict:
    try:
        d = json.loads(path().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        d = {}
    if not isinstance(d, dict):
        d = {}
    d.setdefault("by_ref", {})
    d.setdefault("by_id", {})
    return d


def save(d: dict) -> None:
    p = path()
    p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_suffix(".tmp")
    tmp.write_text(json.dumps(d, indent=1) + "\n", encoding="utf-8")
    os.replace(tmp, p)


def record(*, issue=None, ref=None, session=None, title=None, subject=None, source="tool") -> dict | None:
    if not ref and not issue:
        return None
    d = load()
    key = str(ref) if ref else None
    old = d["by_ref"].get(key, {}) if key else {}
    rec = {
        "issue": issue if issue is not None else old.get("issue"),
        "ref": int(ref) if ref is not None else old.get("ref"),
        "session": session or old.get("session"),
        "title": title or old.get("title"),
        "subject": subject or old.get("subject"),
        "source": source,
        "recorded": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
    }
    if key:
        d["by_ref"][key] = rec
    if rec.get("issue") is not None:
        d["by_id"][str(rec["issue"])] = rec
    save(d)
    return rec


def lookup(ref) -> dict | None:
    d = load()
    return d["by_ref"].get(str(ref)) or d["by_id"].get(str(ref))


def ref_of(text: str) -> int | None:
    m = TICKET.match(text or "")
    return int(m.group(1)) if m else None


def subject_of(text: str) -> str:
    m = SUBJECT.match(text or "")
    return ((m.group(1) or "").strip() if m else "")[:240]
