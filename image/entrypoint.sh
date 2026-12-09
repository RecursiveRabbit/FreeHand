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
# A hook that exists and FAILS is a warning by default, and the server starts anyway. The reason is not
# kindness, it is repair: the resident's only route to fixing a broken hook is the pod itself, so a
# fatal default turns a misconfiguration into a lockout — a wall, not a refusal. `BOOT_STRICT=1` opts
# into the fatal behaviour for a resident whose hook really must succeed.
#
# The warning goes to stderr, which lands in the container log — and the resident is INSIDE the pod and
# does not read that log. So a failure also leaves $FREEHAND_HOME/boot.failed beside the hook, saying
# what failed and when, readable with `cat` from within the pod. The hook's own stderr is NOT captured:
# it streams to the container log live, which is where an operator watching a start will see it, and
# duplicating it into the note would mean buffering it and echoing it back. A run that succeeds deletes
# the note, so a stale one cannot sit there and lie.
if [ -x "$FREEHAND_HOME/boot.sh" ]; then
  echo "boot.sh: running $FREEHAND_HOME/boot.sh" >&2
  if "$FREEHAND_HOME/boot.sh"; then
    rm -f "$FREEHAND_HOME/boot.failed"
  else
    boot_rc=$?                                  # the hook's own status: this is why the else branch exists
    if [ "${BOOT_STRICT:-0}" = "1" ]; then
      echo "boot.sh: failed (exit $boot_rc) — BOOT_STRICT=1, so the web server is NOT started." >&2
      exit 1
    fi
    echo "boot.sh: failed (exit $boot_rc) — starting the web server anyway, with whatever the hook did" >&2
    echo "boot.sh: set BOOT_STRICT=1 to make a failed hook fatal. Details: $FREEHAND_HOME/boot.failed" >&2
    {
      echo "boot.sh failed with exit $boot_rc at $(date -Is 2>/dev/null || echo 'unknown time')"
      echo "hook: $FREEHAND_HOME/boot.sh"
      echo "the web server was started anyway; it was told nothing about this"
    } > "$FREEHAND_HOME/boot.failed" 2>/dev/null || true
  fi
fi

exec freehand web --no-open --port "$FREEHAND_WEB_PORT" --host "$FREEHAND_BIND"
