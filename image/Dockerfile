# microsoft/FreeHand, pinned to freehand-ai 0.1.2
# (tag v0.1.2, commit 024c3fa41d5a5ea46b91c17c9b777a5a645e5fc0, PyPI wheel digest-verified below).
# No house prompt, no wrapper harness. Two additions only:
#   1. house patches under patches/, each applied as a real diff so it fails loudly at the next pin,
#   2. a provider stanza with no secret in it.
#
# There is NO RELAY. Until 0.1.2-house11 this image moved FreeHand's loopback socket onto the
# container interface with a socat hop, because the shipped server refuses a foreign Host and needs
# a token. Both of those are deleted in house11, so there is nothing left to translate: the server
# binds the container's interface (`--host`, default 0.0.0.0 in the entrypoint) and the pod's
# PUBLISH is the door. socat is no longer installed for that reason.
#
# NUMBERING NOTE, because an unqualified `#99` on a house ticket is a different ticket: the numbers
# in this file and in docs/house/ are UPSTREAM GitHub numbers. House tickets are Taiga and carry a
# different sequence (`#99` there is a 2026-12-05 wake-chain test).
FROM docker.io/library/python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016

LABEL org.opencontainers.image.title="freehand-pod" \
      org.opencontainers.image.version="0.1.2-house30" \
      org.opencontainers.image.source="https://github.com/microsoft/FreeHand" \
      org.opencontainers.image.revision="024c3fa41d5a5ea46b91c17c9b777a5a645e5fc0" \
      org.opencontainers.image.base.name="docker.io/library/python:3.12-slim"

RUN apt-get update \
 && apt-get install -y --no-install-recommends git curl ca-certificates patch openssh-client tini \
 && rm -rf /var/lib/apt/lists/*

ARG FREEHAND_WHEEL_SHA256=27d416b6d0a4891d3da2b4cc60251c5f36835aa9df9c8417deb5699bde27101c
COPY freehand_ai-0.1.2-py3-none-any.whl /tmp/freehand_ai-0.1.2-py3-none-any.whl
RUN echo "${FREEHAND_WHEEL_SHA256}  /tmp/freehand_ai-0.1.2-py3-none-any.whl" | sha256sum -c - \
 && pip install --no-cache-dir /tmp/freehand_ai-0.1.2-py3-none-any.whl \
 && rm -f /tmp/freehand_ai-0.1.2-py3-none-any.whl \
 && freehand --help >/dev/null

# HOUSE PATCH 1 (Evans, 2026-12-05: "nothing in their code is sacred"). The shipped prompt
# grants the model several tool calls per reply and never says they run in order -- and
# parallel_tool_calls=True is sent to the API, so the model batches for concurrency it will
# not get. The caveat is documented only in the human settings help (agent.py:243). One
# descriptive sentence, in FreeHand's own voice, no rule and no workflow. Applied as a real
# patch so it FAILS LOUDLY if the pinned 0.1.2 file is not what we reviewed.
COPY patches/ /tmp/house-patches/
# PATCHES APPLY IN GLOB ORDER, so the NAME decides the ORDER. A patch whose context overlaps an
# earlier one must sort after it: `zz-attachments-uncapped` is named that way because it edits the
# same lines of server.py that image-paths and no-web-token do, and applying it first failed the
# build on hunk 5. (Learned the hard way, 2026-12-08: the first house13 build died here.)
# `zzz-head-and-stop` is the same rule one step further out: it edits `reply()` and the block just
# above `do_GET`, which no-web-token rewrites, so it has to sort after that patch AND after the
# attachments one. Verified 2026-12-09 against the pinned wheel: all eight apply clean in glob order.
# `zzzz-pids-in-ping` sorts last of all for the same reason one step further on: it edits the ping
# branch inside `get()`, which `zzz-head-and-stop` sits immediately above, and a name that sorts after
# that one keeps the order obvious rather than lucky. (Ten patches as of house25, 2026-12-11.)
# `zzzzz-preview-and-frame` is the eleventh and sorts past all of them for the same reason again: it edits
# the CSP inside `do_GET`'s STATIC branch, a few lines under `reply()`. It also carries `web/workbench.js`,
# which only `clipboard-fallback` has touched, so the pair cannot collide. (#1100, 2026-12-12.)
# `clipboard-fallback` is the exception that proves the rule: it touches `web/app.js`, which NO other
# patch touched until 2026-12-13, so its position in the order is free and it is named for what it does.
# `zzzzzz-copy-refusal` is the twelfth and the FIRST patch to share a file with another: it rewrites the
# refusal text inside `copy()`, which `clipboard-fallback` itself rewrote, so it must sort after it — the
# `zzzzzz` is for that alone. Its two greps are a pair: one wants the new sentence present, the other wants
# the blamed one GONE, and the second could not pass on the pinned source, which still carries it. (#1013
# sentence half, 2026-12-13.)
# `zzzzzz-static-revalidate` is the thirteenth and sorts after it by name; it touches `server.py`
# (imports, STATIC, reply()) where `zzz-head-and-stop` and `zzzzz-preview-and-frame` already sit, so
# sorting last is the safe order rather than luck. Both greps match nothing in the pinned source. (#1166,
# royi's measurement; the DOM half of that ticket is still open.)
# `zzzzzzz-binary-attachments` is the fourteenth and sorts last of all: it rewrites `attach()` in
# `web/app.js`, which `clipboard-fallback` and `zzzzzz-copy-refusal` have already edited (copy(), near the
# top of the same file). Its four greps are two pairs: the budget name and the file marker must be PRESENT,
# and the two refusal strings the composer used to print must be ABSENT — the second pair cannot pass on
# the pinned source, which still carries both (`Eight images at most`, `only images and text files`), so
# they measure the patch and not pre-existing text. (#176: Evans could not attach a zip from the web
# composer; the server has taken arbitrary bytes since house13.)
# A NEGATIVE GREP WRITTEN `! grep -q ...` CANNOT FAIL THIS BUILD: under `set -e` a pipeline beginning
# with `!` is excluded from the exit-on-failure rule (POSIX; measured in dash 2026-12-14), so the guard
# exits 0 whether or not the string is there. Every ABSENT check below is therefore an explicit
# if/exit 1. (Found while adding #176's pair, which quoted the old refusal in a comment and did not
# fail the build.)
RUN set -eu; \
    SITE=$(python3 -c 'import freehand,os;print(os.path.dirname(freehand.__file__))'); \
    TOP=$(dirname "$SITE"); \
    for p in /tmp/house-patches/*.patch; do \
      echo "HOUSE patch: $p"; \
      patch -p1 -t --no-backup-if-mismatch --dry-run -d "$TOP" < "$p"; \
      patch -p1 -t --no-backup-if-mismatch -d "$TOP" < "$p"; \
    done; \
    grep -q 'pids_budget' "$SITE/server.py" || { echo 'HOUSE: the pids-in-ping patch did not apply' >&2; exit 1; }; \
    grep -q "this page's host. Example" "$SITE/web/workbench.js" || { echo 'HOUSE: the dev-preview host check did not change' >&2; exit 1; }; \
    grep -q "frame-src 'self' blob: http: https:" "$SITE/server.py" || { echo 'HOUSE: the frame-src widening did not apply' >&2; exit 1; }; \
    rm -rf /tmp/house-patches; \
    find "$SITE" -name '*.orig' -print -delete; \
    find "$SITE" -name '*.rej' -print -delete; \
    find "$SITE" -name '__pycache__' -type d -prune -print -exec rm -rf {} +; \
    grep -q 'run one after another, in order' "$SITE/prompt.md"; \
    grep -q 'if role == "tool" else it' "$SITE/runtime/providers.py"; \
    grep -q 'parallel_tool_calls") is False' "$SITE/runtime/providers.py"; \
    grep -q 'data.get("image_paths")' "$SITE/server.py"; \
    grep -q 'openai-chat sends only the opt-out' "$SITE/runtime/agent.py"; \
    grep -q 'is_json_request' "$SITE/server.py"; \
    grep -q '"--host", "--bind"' "$SITE/cli.py"; \
    grep -q 'def store_file' "$SITE/export.py"; \
    grep -q 'attached file(s), not inlined' "$SITE/control.py"; \
    grep -q 'def do_HEAD' "$SITE/server.py"; \
    grep -q 'self.head_only' "$SITE/server.py"; \
    grep -q 'def install_stop_handler' "$SITE/server.py"; \
    grep -q 'server.install_stop_handler(httpd)' "$SITE/cli.py"; \
    grep -q 'document.execCommand("copy")' "$SITE/web/app.js"; \
    grep -q 'navigator.clipboard?.writeText' "$SITE/web/app.js"; \
    grep -q 'the clipboard refused this page' "$SITE/web/app.js"; \
    if grep -q 'could not reach the clipboard' "$SITE/web/app.js"; then echo 'HOUSE: the blamed copy() sentence is back' >&2; exit 1; fi; \
    grep -q 'STATIC_ETAG' "$SITE/server.py"; \
    grep -q 'If-None-Match' "$SITE/server.py"; \
    grep -q 'MESSAGE_BYTES_MAX' "$SITE/web/app.js"; \
    grep -q 'image.file' "$SITE/web/app.js"; \
    if grep -q 'Eight images at most' "$SITE/web/app.js"; then echo 'HOUSE: the eight-image cap is back' >&2; exit 1; fi; \
    if grep -q 'only images and text files go with a message here' "$SITE/web/app.js"; then echo 'HOUSE: the composer refuses files again' >&2; exit 1; fi; \
    if grep -rq 'freehand_token' "$SITE"; then echo 'HOUSE: a web token came back' >&2; exit 1; fi; \
    if grep -rq 'FREEHAND_WEB_TOKEN' "$SITE"; then echo 'HOUSE: the web token env came back' >&2; exit 1; fi; \
    if grep -rq 'own_origin' "$SITE"; then echo 'HOUSE: own_origin came back' >&2; exit 1; fi; \
    if grep -rq 'carries no sign-in' "$SITE"; then echo 'HOUSE: the sign-in refusal came back' >&2; exit 1; fi

# THE RESIDENT'S OWN TOOLS (Evans, 2026-12-09, on #1014: "if she has a good idea, feel free to roll it
# out to the base image"; written up by @dova as #1016). Everything above is what the BUILD needs;
# everything here is what a RESIDENT needs once they are living in the pod. Without it a resident pod
# starts with no `ps` and no `top` (Lark read /proc by hand), no `cron`, and no way to run anything at
# boot — and each of those was asked for in turn, one ticket at a time.
#
# It has to be built in and not installed at runtime: /etc and /usr are OUTSIDE the home volume, so a
# live `apt-get install` is gone at the next recreate. `procps` is ps/top, `ripgrep` is `rg`.
#
# This sits LAST on purpose — after the wheel and the house patches — so that adding a tool later does
# not invalidate the expensive layers above it.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      sudo cron procps jq rsync ripgrep tmux less tree sqlite3 \
 && rm -rf /var/lib/apt/lists/* && apt-get clean

# THE SUDO SHAPE, and not the identity. In a rootless pod (--userns=keep-id) "root" inside is a mapped
# subuid: it is not root on the host and it is not the operator. Scoping the grant to apt-get would be
# theatre, because every maintainer script runs as root anyway, so the grant is plain — and `visudo -c`
# is what keeps that honest.
#
# THE BASE NAMES NOBODY. It ships the shape as a command, and a DERIVED image — the one that has a
# resident — runs it once after creating the user:
#
#     RUN groupadd -g 2013 lark \
#      && useradd -u 2012 -g 2013 -M -d /home/lark -s /bin/sh lark \
#      && freehand-add-resident lark
#
# A build ARG here would not work and that is worth writing down: the base's layers are already built
# by the time a derived Dockerfile sets anything, so an ARG on the base can only ever name a user the
# base itself created — which is exactly what it must not do.
COPY add-resident.sh /usr/local/bin/freehand-add-resident
RUN chmod 0755 /usr/local/bin/freehand-add-resident

# FreeHand's own home: settings, sessions, workspaces. A volume, never the host's home.
ENV FREEHAND_HOME=/freehand-home

# Fail-closed on a broken boot hook is an OPERATOR decision, made at build time — a resident who could set
# it on their own pod could switch on their own lockout, which is the thing the default exists to prevent.
# Baked from an ARG into the environment so the entrypoint reads one input either way.
ARG BOOT_STRICT=0
ENV BOOT_STRICT=${BOOT_STRICT}
RUN mkdir -p /freehand-home /work /opt/freehand
COPY config.seed.json /opt/freehand/config.seed.json
COPY entrypoint.sh /usr/local/bin/freehand-entrypoint
RUN chmod 0755 /usr/local/bin/freehand-entrypoint

WORKDIR /work
# PID 1 MUST REAP (#1077). Nothing in freehand calls wait(), so every orphan that reparents to PID 1
# becomes a zombie that lives as long as the pod: on lark's pod, 2,024 zombies out of a 2,048 pid budget,
# dominated by `git` and `zig`, and the pod failed with EAGAIN from an unrelated build before anything
# in its own view said so. `tini -g` is PID 1 now, and `-g` is the flag that matters: it makes tini a
# SUBREAPER, so orphaned descendants reparent to it and are reaped, instead of escaping to a PID 1 that
# never calls wait(). The entrypoint is still the process that seeds config and runs the boot hook, and
# it still `exec`s the web server, so nothing about the run changes except who is above it.
ENTRYPOINT ["/usr/bin/tini", "-g", "--", "/usr/local/bin/freehand-entrypoint"]

# --------------------------------------------------------------------------------------------------
# OPTIONAL LANE: the Matrix client and its inbox (HOUSE, 2026-12-06; #100 and #106).
#
# This is a SECOND TAG FROM THIS FILE, not a second Dockerfile: `--build-arg MATRIX=1` produces
# `0.1.2-house6-matrix`, and the default build stays the image every resident runs. A second
# Dockerfile would be a second thing to keep in step, and a derived image drifts where nobody is
# looking — the first attempt at this already ended up in a different podman store from the base.
#
# Why these two files live in `image/` and NOT under `patches/`: a patch is a real diff against an
# upstream file and fails loudly when that file changes. These two ADD something upstream has never
# had, so a diff against an absent file would be decorative. The discipline is kept by pinning
# their sha256 instead: change either byte and the build stops here.
#
# `libmagic1` is the only package matrix-commander needs (it imports `magic` at startup, before any
# feature is used). `dbus` is NOT installed on purpose: it is needed only by the client's D-Bus
# desktop popup, which the desk ruled out because that path cannot carry an event id. The inbox is
# the client's own `--listen --output JSON` stream, one long-lived process, no bus, no daemon.
# Measured by @soro in `localhost/cove-freehand:106-matrix` with `--network none`.
# --------------------------------------------------------------------------------------------------
# --------------------------------------------------------------------------------------------------
# THE READINESS GATE IS NOT IN THIS IMAGE, ON PURPOSE. Taiga #1028: the launcher owns it (@dova
# `7731fa7` — a launcher-owned wrapper that requires wg0 AND a default route, then `exec`s the real
# command so PID 1 becomes the listener). #106/#1028 carried two gate versions here in one hour
# (house20 interface-only, house21 interface+default route) and the desk ruled ONE OWNER, not two.
# This file is the plain listener again: no wait, no poll, no default. If a gate is ever wanted
# back here, REMOVE THE LAUNCHER'S FIRST — two gates is a double negative in the log and neither
# one can be tested against the other.
#
# ONE WAIT STAYS AND IT IS NOT A GATE (house24, 2026-12-10): before the CLI is handed to the
# bridge, the listener waits — bounded by `FREEHAND_READY_WAIT_S` — for the server it just started
# to answer its own `/api/ping` heartbeat. A parent waiting on its child over pod-local loopback is
# not a claim about the pod's network, so it is not the road and not a second owner for #1028. It
# exists because a FRESH HOME with no pinned session made the bridge's first act a
# `POST /api/sessions` against a socket that was not bound yet: the bridge died, the CLI kept
# listening, and the pod sat with a live pid and no inbox. Measured on a fresh fixture volume.
# --------------------------------------------------------------------------------------------------
ARG MATRIX=0
ARG BRIDGE_SHA256=b4532f20586741180dd635222319772adf26d440a755fcd96c7ca867ba8408eb
ARG LISTEN_SHA256=f5f9d2eb2e3cd8dd6cbd5ad7232409033ea72b73d3199d0e2b04b2ae0f72c7ad

COPY freehand-matrix-bridge.py /opt/cove/freehand-matrix-bridge.py
COPY matrix-listen /usr/local/bin/matrix-listen
RUN set -eu; \
    echo "${BRIDGE_SHA256}  /opt/cove/freehand-matrix-bridge.py" | sha256sum -c -; \
    echo "${LISTEN_SHA256}  /usr/local/bin/matrix-listen" | sha256sum -c -; \
    chmod 0755 /usr/local/bin/matrix-listen; \
    if [ "$MATRIX" != "1" ]; then \
      rm -rf /opt/cove /usr/local/bin/matrix-listen; \
    else \
      apt-get update; \
      apt-get install -y --no-install-recommends libmagic1; \
      rm -rf /var/lib/apt/lists/*; \
      pip install --no-cache-dir "matrix-commander==8.0.6"; \
      python3 -c 'import magic' ; \
      matrix-commander --version; \
      python3 -c "import py_compile;py_compile.compile('/opt/cove/freehand-matrix-bridge.py',doraise=True)"; \
      freehand --version; \
    fi

