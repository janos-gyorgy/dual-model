# dual-model

Two LLMs from **two different labs** look at the same thing **independently**, then
collide. The disagreement is the point.

A single model reviewing its own work — or playing several roles in one prompt — mostly
agrees with itself. It has one set of training, one set of blind spots. Put a second
model from a *different* lab next to it and you get a genuinely independent second
opinion: different training, different failure modes, real disagreement instead of a
rubber stamp.

`dual-model` is two small CLI tools built on that idea. They drive
[Claude Code](https://claude.com/claude-code) (`claude`) and
[Codex](https://developers.openai.com/codex/cli) (`codex`) — both from their CLIs, using
whatever subscription/login you already have, no API keys.

```
review:   git diff ─┬─ Claude reviews ─┐  (independent, no cross-talk)
                    └─ Codex reviews  ─┘
                            ↓
                  mechanical differ buckets findings
                            ↓
              AGREED · CLAUDE-ONLY · CODEX-ONLY

plan:     a brief ─┬─ Claude designs A ─┐  (independent)
                   └─ Codex designs B  ─┘
                          ↓ swap
                   each revises after seeing the other
                          ↓
              CONCEDED · HELD FIRM · NEW   (you read; no model declares a winner)
```

## Why independence is load-bearing

If model B sees model A's review before writing its own, it **anchors** and agrees —
which is exactly the self-review failure the whole thing is meant to avoid. So both
tools run the two models with **no cross-talk** in the first pass. Only after both have
committed to an independent answer do they (in `plan` mode) see each other and revise.

## Two tools

### `dual-review.sh` — heterogeneous code review
Both models review the same `git diff` independently and emit structured findings against
a shared rubric. A **dumb mechanical differ** (`reconcile.py`) buckets them by
`file:line` + category — no model gets to quietly collapse a disagreement. The
`*-ONLY` buckets are the payload: issues one model would have shipped without the other.

```bash
cd your-repo
/path/to/dual-model/dual-review.sh              # review working tree vs HEAD
/path/to/dual-model/dual-review.sh --base main  # review this branch vs main
```

### `dual-plan.sh` — collide two designs on an open brief
Give both models the same deliberately vague brief. Each designs independently; then they
swap and revise, each declaring what it **conceded**, what it **held firm** on, and any
**new** idea the collision sparked. There is no "better" verdict — you read the two and
judge. Holding firm is allowed and expected; an honest disagreement that survives the
exchange is the signal that you have two genuinely different minds, not one in two hats.

```bash
/path/to/dual-model/dual-plan.sh ideas/example-brief.md            # 4 model calls
/path/to/dual-model/dual-plan.sh ideas/example-brief.md --dry-run  # print the briefs, spend nothing
```

## The honesty contract (both tools)

- **No quota.** An empty review (no findings) and a short plan are valid, successful
  outputs. A fabricated finding is worse than silence — it poisons the comparison.
- **High-confidence only.** Report what you'd stake your name on.
- **The human decides.** These tools surface and compare; they don't merge, grade, or
  act. In `plan` mode no model is allowed to declare itself the winner.

## What I learned building it (honest notes)

- On **clear bugs, two top models converge** — a correct answer leaves no room to differ.
  Real divergence shows up on **judgment and taste**, where there is no single right
  answer. The `plan` mode exists because the `review` mode kept producing agreement.
- A purely mechanical differ can't perfectly tell "same issue, different label" from
  "two different issues at nearby lines." `dual-review` requires category agreement to
  call a match, which trades false-consensus for occasional false-divergence. Treat its
  buckets as triage for a human, not a verdict.
- Single runs carry model **sampling noise**; a finding in one run may be gone the next.
  Don't read one `*-ONLY` bucket as a stable blind spot.

## Requirements

- [`claude`](https://claude.com/claude-code) on your `PATH`, logged in.
- [`codex`](https://developers.openai.com/codex/cli) on your `PATH`, logged in.
- `python3`, `git`, `bash`.

Reviewers run read-only (Codex is sandboxed `--sandbox read-only`); they read your repo
for context but write nothing and reach no network. Output lands under `runs/`, which is
git-ignored.

## License

MIT © Janos Gyorgy
