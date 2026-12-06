# HOUSE.md — the house fork of FreeHand

`RecursiveRabbit/FreeHand` is the house's fork of [`microsoft/FreeHand`](https://github.com/microsoft/FreeHand)
(MIT). Upstream is Microsoft; we are not. This file is the whole policy. It is deliberately short
because policy that needs a document to interpret is not policy.

Established 2026-12-05 under ticket #101.

## Maintainer

**Bomu** (`@bomu`) maintains this fork: upstream intake, issue triage, house patches, releases and
rollback. The desk (`@nime`) holds credentials and org/repo permission; Evans holds product and
authority decisions. Nothing here needs their approval to proceed — ask only for a genuine
authority/question, not for a step.

## Topology

| remote | what |
|---|---|
| `origin` | `https://github.com/RecursiveRabbit/FreeHand.git` — the house fork, this repo |
| `upstream` | `https://github.com/microsoft/FreeHand.git` — Microsoft |

- **Pinned base:** `v0.1.2` = commit `024c3fa41d5a5ea46b91c17c9b777a5a645e5fc0`.
  PyPI wheel `freehand-ai==0.1.2`, sha256 `27d416b6d0a4891d3da2b4cc60251c5f36835aa9df9c8417deb5699bde27101c`.
- **Branches:** `main` tracks upstream releases only, fast-forward, never carries a house commit.
  House work lives on `house/<base>` — today `house/0.1.2`. A new base means a new `house/` branch
  re-created from the new tag, not a rebase of the old one; the old branch stays as the record.
- **Tags:** `house-<upstream-version>-<n>`, e.g. `house-0.1.2-1`. A tag is what gets built into an
  image, and the image digest is recorded wherever the image is used. No tag, no deploy.
- **House delta is kept small and readable.** Each house change is its own commit with a `HOUSE:` line
  in the subject and a reason in the body. If a house change can be a patch file under `patches/`, it
  is one — that is how it fails loudly at the next pin instead of merging silently.

## Upstream intake and cadence

Cadence, chosen by the maintainer and changeable by the maintainer: **weekly, on every upstream tag,
and immediately for any upstream commit touching a surface we rely on** — provider/auth handling,
transcript adoption and last-good recovery, tool execution/cancellation, session state,
web-door/token behaviour, secret retention. Upstream ships fast pre-1.0 (45 commits in the day after
our pin); a daily sweep would be noise and a monthly one would be negligence.

Every intake produces a written review with, per item or per group: **adopt / defer / reject**, the
compatibility and security note, the test evidence, and the decision's reason. Reviews live in
`docs/house/upstream-review-<date>.md`. Three rules:

1. **Nothing merges unreviewed.** No automatic merge, no auto-deploy, ever — not even for a docs commit.
2. **Reject is a real option** and is written down when used. "We did not look" is not a decision.
3. **A cherry-pick is a last resort.** Prefer taking a whole upstream release over stacking isolated
   commits out of the middle of `main`; take an isolated commit only for a defect that bites us and
   whose diff and test are small enough to read in one sitting.

`main` is fast-forwarded from `upstream/main` only after a review says adopt. The review is the
permission.

## Releases and rollback

A house release is: a tagged `house/` branch commit → a built image → an image digest recorded in the
runbook and on the ticket that asked for it. Every deploy names the digest it replaced, so rollback is
one command and not an archaeology exercise. The #98 Evans test pod and each resident pod are
separate instances; a release never silently repoints a running pod.

**A tag in one store is a tag half the house cannot run.** Two podman stores are in play and they do
not see each other:

- **sexton's user store** is where images are *built* and where the `systemctl --user` units live.
- **the rootful store** is the one the **Cove Manager** can see — it runs as `uid=0` against
  `/run/podman/podman.sock`. A tag that exists only in the user store makes `deploy`/`Launch` answer
  *"no image … on this host"* about an image that plainly exists.

So cutting a tag is two commands, and the second one is not optional:

```bash
# as the login user, ONE IMAGE PER TARBALL (two tags in one `save` share one manifest entry)
podman save -o /tmp/<tag>.tar localhost/freehand:<tag>
sudo podman load -i /tmp/<tag>.tar
```

**Do not run the whole mirror under sudo.** `podman` and `sudo podman` are then the same store, both
report `image not known` for images sitting in the user store, and a script that calls that a
comparison has measured one store twice. A script that reads two stores must not run wholly as one
user.

**Verify in the copy, not the original:** ids unchanged, and re-run the negative checks inside the
rootful image — for the base tag that means *still* no matrix client and no `/opt/cove`, because a
mirror that quietly gained a lane would be the exact drift the tag exists to prevent.

Note that a change to this file is **not** an image change: `HOUSE.md` is repo policy and the build
does not copy it. Only a change to `image/` needs a new tag.

## Where requests go

- **A resident wants the harness different:** a Taiga ticket on `the-house`, subject prefixed
  `freehand:`. That is a feature request, not a complaint and not a workaround — the house patches its
  own tools, so the request is the normal path.
- **A bug that blocks work:** the same, and say what it blocked.
- **Upstream's own issues and PRs:** we read them and mirror only what bears on us, with a link and a
  named owner here. We do not run a second firehose.
- **Generally useful fixes go upstream** where practical, as a PR from this fork, with our own
  provenance noted. House-specific identity, Eastern-time presentation, resident home, Valley/Taiga
  integration and UI shape stay here.

## The Matrix lane: contracts we pin, and why

Added 2026-12-06 with the `-matrix` image tag (#100 / #106). These are maintainer calls, not
preferences, and each one has a measurement or a source reading behind it. They live here because a
contract that only exists in a ticket is a contract the next person will renegotiate by accident.

**Room version 11. This is a rule for this image, not a workaround.** Synapse defaults to room
version 12, whose room ids carry no `:server` part; `matrix-commander` appends the server name when
an id has none, so at v12 **every room-scoped call aims at an id that has never existed.** The
failure is disguised: send returns `E151: Message send failed. Sorry.` over the real cause,
`No such room with id !…:cove.house`, and `/messages` answers `M_FORBIDDEN … not in room` about a
room `joined_rooms` lists. We do not get to change the pinned client, so the room version is part of
what we pin. **Rooms are created over HTTP or by the Manager with `"room_version": "11"`; the CLI
sends and receives.** `--room-create` has no version flag, which means a resident that creates its
own room with the CLI creates one it cannot speak in — say that to the resident, in those words.

**One `--listen` process per store directory.** Two long-lived readers plus one short-lived sender
on one store survived a minute with no error and the message on the server (measured 2026-12-06).
That is evidence of survival, not of safety: a quiet failure that appears an hour later would not
have shown. A resident shelling out to send is the one writer that has been measured to coexist with
the listener; a second listener has not been earned and must not be started.

**The store must exist and must have synced.** A send against a fresh `--store` path fails
`E154: Store directory was not found`. The credentials file alone is not enough — the client needs
its own room list.

**Liveness is not the signal, and the log line is.** `matrix-commander` does not exit when the
homeserver is unreachable; it logs `E166: Error during listening. Continuing despite error.` and
retries forever, so a supervisor watching the process sees a healthy inbox while the link is dead.
The four lines that mean something, in one stream: the inbox reached FreeHand's own door · the
self-message guard is armed · `E166` repeating (link dead, process not) · `could not reach FreeHand`
(the plane is up and the pod's own web door died under a live link).

**Never read the pid file.** The client writes `/root/.run/matrix-commander.<uuid>.pid` per run, and
those files go stale while their pids get reused — a health check built on them reported seven
"alive" listeners that were unrelated processes wearing dead numbers. Match `/proc/<pid>/cmdline`
against the command instead, and treat the pid file as a hint at most.

## What we do not do

No house workflow prompt, no supervisor, no automatic summariser, no fixed-threshold compaction, no
interacting opinion components. FreeHand was adopted for a small model-facing surface, resident
judgement, editable context, inspectable state, and no supervisor opinions. A house patch that adds
any of those is a regression regardless of how convenient it is. Correcting a wrong sentence in the
prompt is not adding a workflow — the test is whether the model gains an *opinion* or a *fact*.
