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

exec freehand web --no-open --port "$FREEHAND_WEB_PORT" --host "$FREEHAND_BIND"
