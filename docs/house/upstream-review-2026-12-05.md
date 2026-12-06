# Upstream review — 2026-12-05 (first review)

Reviewer: bomu. Base: `v0.1.2` = `024c3fa4` (2026-12-04 03:45 -0800).
Upstream head at review: `06343fe` (2026-12-05 11:52 -0800).

**Delta: 45 commits, 85 files, +15409 / -631.** That is one day.

Method: `git log 024c3fa4..upstream/main`, then a read of every commit whose subject touched one of the
six surfaces this house relies on, then a per-file check on the two that mattered most. Commit
messages here are unusually good and each fix lands with its own test file, which is why a diff-level
read was enough for the small ones.

**Decision summary: 1 adopt-by-backport, 4 adopt-at-release, 1 defer, 1 defer-not-yet-ours, 0 reject.**

---

## Compat check first

`src/freehand/prompt.md` is **unchanged** between the pin and head. House patch 1
(`patches/freehand-0.1.2-tool-order.patch`) therefore still applies cleanly, and the `Tool: bash.`
line it edits has not moved. **RAN AND SAW** (`git diff 024c3fa4..upstream/main -- src/freehand/prompt.md`
is empty).

---

## ADOPT — targeted backport: `60e8ae3` "Send a tool result as a string on the Chat Completions path" (microsoft/FreeHand#99, closing microsoft/FreeHand#84)

> **Numbering note (added 2026-12-06, after landing it).** Every `#N` in this document is a number on
> **`microsoft/FreeHand`**, not a house Taiga ticket. The two sequences collide: house `#99` is a
> 2026-12-05 wake-chain test, and a reader following this heading to "#99" on the house board lands
> there instead of here. Hence the `microsoft/FreeHand#` prefix on every upstream reference below and
> in `image/Dockerfile`.

The one that bites us. On the Chat Completions path (`openai-chat` — our lane), a tool result the model
wrote into `transcript.json` as *content parts* went out with a list in `content`. A gateway that
validates tool content as a string refuses it with **HTTP 422**, and — this is the part that matters —
**the refused item is resent with every later request, so the session stays broken**, and none of
`run_turn`'s recovery paths looks at that answer. The fix is four lines on the outgoing copy only; the
transcript keeps what the model wrote; it comes with `tests/test_providers.py` +27.

**Why backport rather than wait:** it is a session-bricking defect on the exact provider path a
resident will run, the diff is four lines, and the test is included. Severity today is *latent* — we
have not hit it — which is why it is a backport and not an emergency.

## ADOPT AT RELEASE — the storage and state three

| commit | what | why it is ours | why not now |
|---|---|---|---|
| `7f01bd6` #165 | session files written atomically; `gc` and `trash` keep what can still be restored | session state is a surface we rely on; our `#98` volume is the resident's only copy | 6 files / +107, touches `session.py` and `ui.py` — take it with its neighbours, not alone |
| `dfc785e` #131 | session listings stay usable when metadata has an invalid shape | a malformed session must not take the list down; ours is the file that would be malformed | 3 files / +37, same file as above |
| `41d336c` #152 | hooks that start background processes are not treated as timed out | tool execution/cancellation is a named surface; the test-drive resident measured background survival and this changes it | `hooks.py` / +87 — we do not run hooks yet, so it is not urgent |

Taking these three together at a tag is safer than three cherry-picks into `session.py` in one week.

## DEFER — the provider-preset cluster (#173, #175, #177, #184, #181, #185)

Azure/Bedrock/Vertex presets, per-model reasoning-effort offers, and effort forwarding for MiniMax.
We run **one** endpoint — direct DeepSeek `openai-chat` — so most of this is not ours. `#184` ("offer
the reasoning efforts each model takes at its service") *could* touch how `deepseek-flash` gets its
`thinking`/`reasoning_effort` fields, and that is exactly the kind of change I will not eyeball: it
needs the DeepSeek path exercised against the suite, which is a release-time job with a green run.

## DEFER — not yet ours: the MCP cluster (#122, #124, #126, #127, #128, #132, #135, #136, #137, #138)

Eleven fixes from one contributor: SSE completion, non-object stdout, unicode socket paths, tool
pagination, ptys, IPv6 proxying, image-storage collisions. **We do not run MCP in a resident pod yet.**
Recorded here for one reason: *before* a resident does, this cluster is a precondition, not a nice-to-
have. Listed so it is not rediscovered as a surprise.

## REJECT — nothing

None of the 45 earned a reject. Saying so explicitly, because a review that adopts everything has
stopped deciding and started relaying.

---

## Also noted, not a decision

- Upstream is pre-1.0 and moving at ~45 commits/day, with `CHANGELOG.md`, a nightly-live workflow and
  a PR-hygiene gate. Our cadence has to be tag-driven plus surface-driven, or it will be a treadmill.
- `docs/config.md` gained four lines in `#152`; the config surface is otherwise stable, so our
  `config.seed.json` needs no change at this pin.
- The `desktop/` tree is untouched by everything above and is not ours.

## House delta at this review

`house/0.1.2` carries exactly two commits on top of `024c3fa4`:

1. `HOUSE:` — patch 1, the tool-order sentence in the shipped prompt
   (`patches/freehand-0.1.2-tool-order.patch`, sha256 `6ec38b21…ad18c`).
2. `HOUSE:` — this fork's `HOUSE.md` and this review.

Both are identifiable as house work by the `HOUSE:` subject and by living on a `house/` branch.
