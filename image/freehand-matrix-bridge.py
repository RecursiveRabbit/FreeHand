#!/usr/bin/env python3
"""One Matrix message -> one FreeHand turn.

The input is matrix-commander's own receive stream:

    matrix-commander --listen FOREVER --output JSON ... | freehand-matrix-bridge

Each line of stdin is one JSON object as the CLI prints it for an arriving event
(`matrix_commander.print_output`, OUTPUT_JSON: `source`, `room`,
`room_display_name`, `sender_nick`, `event_datetime`). The bridge keeps the four
fields the ticket asks for -- event id, room, sender, body -- and makes FreeHand
run an ordinary turn in the twin's own session through FreeHand's existing
inbound path:

    POST http://127.0.0.1:<port>/api/sessions/<sid>/message
         {"text": "<provenance line>\\n<body>", "mode": "steer"}

FreeHand has no token and no Host/Origin gate, so the bridge sends no credential and
presents nothing: it calls the loopback socket and that is the whole of the authorisation.
The pod's publish is what decides who can reach that socket.

Dedupe is by Matrix event id against FreeHand's own journal
(<FREEHAND_HOME>/sessions/<sid>/log/journal.jsonl), which is where the injected
turn's text lands: read once at start, and every id injected this run is also
remembered. A sync replay -- the way this doubles a message -- is skipped, and
the skip is printed.

No poll, no queue, no store of its own, no fallback: if a turn cannot be injected
the error is printed and nothing else happens.
"""
from __future__ import annotations

import json
import os
import sys
import time
import urllib.error
import urllib.request

PORT = os.environ.get("FREEHAND_WEB_PORT", "8123")
HOME = os.environ.get("FREEHAND_HOME", "/freehand-home")
SESSION = os.environ.get("FREEHAND_SESSION_ID", "")
SESSION_FILE = os.path.join(HOME, "matrix-bridge-session")
CREDENTIALS = os.path.join(HOME, "matrix", "credentials.json")


def say(*parts):
    print("bridge:", *parts, file=sys.stderr, flush=True)


def api(path: str, payload: dict | None = None) -> dict:
    """One call into FreeHand's own server, on its loopback socket."""
    url = f"http://127.0.0.1:{PORT}{path}"
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(url, data=data, method="POST" if data else "GET")
    if data:
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode() or "{}")


def own_mxid() -> str:
    """This account's own id, from the credentials file the CLI already reads.

    Needed for one guard: with --listen-self the CLI also hands back the resident's OWN
    outgoing messages, and a resident that answers through this same account would then
    receive its own reply as an inbound turn. That is a loop, not a feature."""
    try:
        with open(CREDENTIALS, encoding="utf-8") as fh:
            return (json.load(fh).get("user_id") or "").strip()
    except (OSError, ValueError) as exc:
        print(f"bridge: cannot read {CREDENTIALS}: {exc}", file=sys.stderr, flush=True)
        return ""


def journal(sid: str) -> str:
    """The session's own journal, as one string. Empty if it has had no turn yet."""
    path = os.path.join(HOME, "sessions", sid, "log", "journal.jsonl")
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read()
    except FileNotFoundError:
        return ""
    except OSError as exc:
        # Cannot read is not "nothing there": refuse rather than dedupe against a guess.
        raise SystemExit(f"bridge: cannot read {path}: {exc}")


def message_of(obj: dict):
    """The four fields, or None if this line is not an arriving text message."""
    source = obj.get("source") or {}
    if source.get("type") != "m.room.message":
        return None
    content = source.get("content") or {}
    if content.get("msgtype") != "m.text":
        return None
    body, room = content.get("body"), (obj.get("room") or {}).get("room_id")
    if not isinstance(body, str):
        return None
    if not room:
        say("an arriving message with no room id in the CLI's own object; skipping it")
        return None
    return {
        "event_id": source.get("event_id") or "",
        "room": room,
        "sender": source.get("sender") or "",
        "body": body,
    }


def turn_text(m: dict) -> str:
    """Provenance first, in one line, then the message exactly as it was written."""
    return (
        f"[matrix] event={m['event_id']} room={m['room']} sender={m['sender']}\n"
        f"{m['body']}"
    )


def main() -> int:
    # The session must be the SAME one next time or the dedupe starts from nothing: the
    # journal it reads is that session's. So the id is pinned in the pod's own state, and a
    # session is opened only when there is no pinned one yet.
    sid = SESSION
    if not sid and os.path.exists(SESSION_FILE):
        with open(SESSION_FILE, encoding="utf-8") as fh:
            sid = fh.read().strip()
        if sid:
            say(f"pinned session {sid}")
    if not sid:
        # The listener no longer starts this before the server answers, so this loop should run once.
        # It exists because the race is millisecond-wide and losing it is not a dropped message: the
        # bridge dies, the CLI keeps listening, and the pod looks healthy with no inbox (measured
        # 2026-12-10 on a fresh home). Retry only the connection-level failures — an HTTP error or a
        # malformed answer will not improve with waiting, so those still fail at once.
        deadline = time.monotonic() + float(os.environ.get("FREEHAND_OPEN_WAIT_S", "30"))
        while True:
            try:
                sid = api("/api/sessions", {"no_project": True})["id"]
                break
            except urllib.error.HTTPError as exc:
                say(f"could not open a session: HTTP {exc.code} {exc.read()[:400]!r}")
                say("the bridge is exiting; the CLI keeps listening, so this pod now has no inbox")
                return 1
            except urllib.error.URLError as exc:
                if time.monotonic() >= deadline:
                    say(f"could not open a session: {exc}")
                    say("the bridge is exiting; the CLI keeps listening, so this pod now has no inbox")
                    return 1
                time.sleep(0.25)
            except (KeyError, ValueError) as exc:
                say(f"could not open a session: {exc}")
                say("the bridge is exiting; the CLI keeps listening, so this pod now has no inbox")
                return 1
        with open(SESSION_FILE, "w", encoding="utf-8") as fh:
            fh.write(sid + "\n")
        say(f"opened and pinned session {sid} in {SESSION_FILE}")

    own = own_mxid()
    if own:
        say(f"own account {own}; a message from this address is not an inbound turn")
    else:
        say("own account unknown — cannot tell my own messages from someone else's, so --listen-self must not be used")

    already = journal(sid)
    say(f"session {sid}: its journal is {len(already)} characters")
    injected: set[str] = set()

    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            say("a line on the stream was not JSON; skipped one line")
            continue
        m = message_of(obj)
        if m is None:
            continue                                  # not an arriving text message
        if not m["event_id"]:
            say("an arriving message with no event id; skipped rather than inject a turn nothing can dedupe")
            continue
        if own and m["sender"] == own:
            say(f"{m['event_id']} is from this account itself; not an inbound turn")
            continue
        if m["event_id"] in injected or m["event_id"] in already:
            say(f"{m['event_id']} already injected; skipped")
            continue
        try:
            api(f"/api/sessions/{sid}/message", {"text": turn_text(m), "mode": "steer"})
        except urllib.error.HTTPError as exc:
            say(f"{m['event_id']}: FreeHand refused the turn: HTTP {exc.code} {exc.read()[:400]!r}")
            continue
        except (urllib.error.URLError, OSError) as exc:
            say(f"{m['event_id']}: could not reach FreeHand: {exc}")
            continue
        injected.add(m["event_id"])
        say(f"{m['event_id']} from {m['sender']} in {m['room']}: turn opened")
    return 0


if __name__ == "__main__":
    sys.exit(main())
