# microsoft/FreeHand, pinned to freehand-ai 0.1.2
# (tag v0.1.2, commit 024c3fa41d5a5ea46b91c17c9b777a5a645e5fc0, PyPI wheel digest-verified below).
# No source patch, no house prompt, no wrapper harness. Two additions only:
#   1. the relay that moves FreeHand's own loopback socket onto the container interface, and
#   2. a provider stanza with no secret in it.
FROM docker.io/library/python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016

LABEL org.opencontainers.image.title="freehand-pod" \
      org.opencontainers.image.version="0.1.2-house4" \
      org.opencontainers.image.source="https://github.com/microsoft/FreeHand" \
      org.opencontainers.image.revision="024c3fa41d5a5ea46b91c17c9b777a5a645e5fc0" \
      org.opencontainers.image.base.name="docker.io/library/python:3.12-slim"

RUN apt-get update \
 && apt-get install -y --no-install-recommends git curl ca-certificates socat patch openssh-client \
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
RUN set -eu; \
    SITE=$(python3 -c 'import freehand,os;print(os.path.dirname(freehand.__file__))'); \
    TOP=$(dirname "$SITE"); \
    for p in /tmp/house-patches/*.patch; do \
      echo "HOUSE patch: $p"; \
      patch -p1 -t --dry-run -d "$TOP" < "$p"; \
      patch -p1 -t -d "$TOP" < "$p"; \
    done; \
    rm -rf /tmp/house-patches; \
    grep -q 'run one after another, in order' "$SITE/prompt.md"; \
    grep -q 'FREEHAND_WEB_TOKEN' "$SITE/server.py"; \
    grep -q 'Max-Age=2592000' "$SITE/server.py"

# FreeHand's own home: settings, sessions, workspaces. A volume, never the host's home.
ENV FREEHAND_HOME=/freehand-home
RUN mkdir -p /freehand-home /work /opt/freehand
COPY config.seed.json /opt/freehand/config.seed.json
COPY entrypoint.sh /usr/local/bin/freehand-entrypoint
RUN chmod 0755 /usr/local/bin/freehand-entrypoint

WORKDIR /work
ENTRYPOINT ["/usr/local/bin/freehand-entrypoint"]
