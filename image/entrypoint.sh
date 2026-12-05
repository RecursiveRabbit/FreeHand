#!/bin/sh
# FreeHand's own web server binds 127.0.0.1 and requires the Host header to be its own
# (src/freehand/server.py: make_server + Handler.allowed). Both are kept exactly as shipped.
# The relay only moves that loopback socket onto the container's interface, so the host can
# publish it on the host's OWN loopback. It rewrites nothing: Host, Origin, cookie and token
# arrive unchanged, so FreeHand's three checks still decide who gets in.
set -eu
: "${FREEHAND_HOME:=/freehand-home}"
: "${FREEHAND_WEB_PORT:=8123}"
: "${FREEHAND_RELAY_PORT:=8124}"

# The provider key arrives as a file, never as container configuration: a 0400 file mounted by
# podman's secret driver. It is read once into the environment FreeHand's api_key_env names.
# A pinned sign-in token, so a restart does not invalidate every browser cookie. Absent, the
# shipped behaviour stands: FreeHand mints a fresh one per start.
if [ -f /run/secrets/freehand-web-token ]; then
  FREEHAND_WEB_TOKEN="$(cat /run/secrets/freehand-web-token)"
  export FREEHAND_WEB_TOKEN
fi

if [ -f /run/secrets/freehand-deepseek ]; then
  DEEPSEEK_API_KEY="$(cat /run/secrets/freehand-deepseek)"
  export DEEPSEEK_API_KEY
fi

mkdir -p "$FREEHAND_HOME"
if [ ! -f "$FREEHAND_HOME/config.json" ]; then
  cp /opt/freehand/config.seed.json "$FREEHAND_HOME/config.json"
fi

# A command given to `podman run` is run instead of the web server -- after the secrets and the
# pinned token are in the environment, which is what a debugging run wants. Without this the
# argument was silently ignored, the web server started anyway, and `--rm` never fired: two
# runaway containers in one evening, found by @dova.
if [ "$#" -gt 0 ]; then
  exec "$@"
fi

socat "TCP-LISTEN:${FREEHAND_RELAY_PORT},fork,reuseaddr,bind=0.0.0.0" "TCP:127.0.0.1:${FREEHAND_WEB_PORT}" &
exec freehand web --no-open --port "$FREEHAND_WEB_PORT"
