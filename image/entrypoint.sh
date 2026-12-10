#!/bin/sh
# FreeHand's web server binds 127.0.0.1 by default and carries no token and no Host/Origin gate
# (src/freehand/server.py). Inside a container loopback is unreachable from outside, so this binds
# the container's own interface and lets the pod's PUBLISH decide what reaches it: publish it on
# the host's loopback (`-p 127.0.0.1:8130:8123`) and the host's own front is the only door.
#
# There is no relay. A relay existed only to move a loopback socket onto the container interface
# while preserving a Host header, an Origin and a cookie; none of those exist any more, so there is
# nothing left to translate, and a translator that held a credential was the thing being removed.
set -eu
: "${FREEHAND_HOME:=/freehand-home}"
: "${FREEHAND_WEB_PORT:=8123}"
: "${FREEHAND_BIND:=0.0.0.0}"

# The provider key arrives as a file, never as container configuration: a 0400 file mounted by
# podman's secret driver. It is read once into the environment FreeHand's api_key_env names.
if [ -f /run/secrets/freehand-deepseek ]; then
  DEEPSEEK_API_KEY="$(cat /run/secrets/freehand-deepseek)"
  export DEEPSEEK_API_KEY
fi

mkdir -p "$FREEHAND_HOME"
if [ ! -f "$FREEHAND_HOME/config.json" ]; then
  cp /opt/freehand/config.seed.json "$FREEHAND_HOME/config.json"
fi

# A command given to `podman run` is run instead of the web server -- after the secrets are in the
# environment, which is what a debugging run wants. Without this the argument was silently ignored,
# the web server started anyway, and `--rm` never fired: two runaway containers in one evening,
# found by @dova.
if [ "$#" -gt 0 ]; then
  exec "$@"
fi

# THE RESIDENT'S BOOT STEP (Evans 2026-12-09, ticket #1016). The home volume is the part of a pod that
# survives a recreate; this is where a resident re-applies whatever they keep on it, so a new image
# does not cost them their own overrides. Neutral: prints nothing when the file is absent, and runs as
# whoever the container runs as. Addressed by FREEHAND_HOME rather than $HOME/.freehand because that is
# the name THIS image guarantees — in the base $HOME is /root and the two only coincide in a derived
# image whose home happens to sit under its own HOME.
#
# A hook that exists and FAILS is a warning by default and the server starts anyway; a hook that HANGS
# is the same lockout by another route and the one with no exit code at all — it would hold PID 1 and
# the door would never open while `podman ps` said Up — so it is bounded. The reason is repair, not
# kindness: the resident's only route to fixing a broken hook is the pod itself, so a fatal or an
# unbounded hook turns a misconfiguration into a lockout. BOOT_STRICT=1 bakes fail-closed in at build
# time, for an operator who wants it; a resident must not be able to switch on their own lockout.
#
# Everything the hook said goes to $FREEHAND_HOME/boot.log AND its tail to the container log, because
# the resident is inside the pod and cannot read `podman logs` — a warning they cannot see is not a
# warning. A failure leaves $FREEHAND_HOME/boot.failed holding FACTS ONLY (exit status, time, the hook's
# path — no advice; advice belongs on stderr where a person who can see logs is looking). The NEXT start
# says so once and runs the hook again, so a repaired script heals itself with no hand on the host.
# Reading that marker must never be able to stop the pod: an unreadable one is reported and the run
# continues, same rule as writing it.
BOOT_TIMEOUT_S=60
if [ -x "$FREEHAND_HOME/boot.sh" ]; then
  if [ -f "$FREEHAND_HOME/boot.failed" ]; then
    if previous="$(cat "$FREEHAND_HOME/boot.failed" 2>/dev/null)"; then
      echo "boot.sh: the previous run FAILED — ${previous:-the marker was empty}" >&2
    else
      echo "boot.sh: a marker from a previous run exists at $FREEHAND_HOME/boot.failed and could not be read" >&2
    fi
    echo "boot.sh: running the hook again now" >&2
    rm -f "$FREEHAND_HOME/boot.failed" 2>/dev/null || true   # said once; a fresh failure re-marks it
  fi
  echo "boot.sh: running $FREEHAND_HOME/boot.sh (limit ${BOOT_TIMEOUT_S}s)" >&2
  boot_rc=0
  timeout "$BOOT_TIMEOUT_S" "$FREEHAND_HOME/boot.sh" > "$FREEHAND_HOME/boot.log" 2>&1 || boot_rc=$?
  tail -n 20 "$FREEHAND_HOME/boot.log" 2>/dev/null || true      # to stdout, so `podman logs` has it
  if [ "$boot_rc" -ne 0 ]; then
    if [ "$boot_rc" -eq 124 ]; then
      boot_says="timed out after ${BOOT_TIMEOUT_S}s"
    else
      boot_says="exited $boot_rc"
    fi
    {
      printf 'exit %s at %s\n' "$boot_rc" "$(date -Is 2>/dev/null || echo unknown)"
      printf 'hook: %s\n' "$FREEHAND_HOME/boot.sh"
    } > "$FREEHAND_HOME/boot.failed" 2>/dev/null || echo "boot.sh: could not write $FREEHAND_HOME/boot.failed" >&2
    if [ "${BOOT_STRICT:-0}" = "1" ]; then
      echo "boot.sh: $boot_says, and BOOT_STRICT=1 — the web server is NOT started. See $FREEHAND_HOME/boot.log" >&2
      exit 1
    fi
    echo "boot.sh: $boot_says — starting the web server anyway, with whatever the hook managed" >&2
    echo "boot.sh: the next start will report this once and retry. Details: $FREEHAND_HOME/boot.log" >&2
  fi
fi

exec freehand web --no-open --port "$FREEHAND_WEB_PORT" --host "$FREEHAND_BIND"
