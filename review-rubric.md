# Dual-review rubric — the shared standard (BOTH models read this verbatim)

You are reviewing a git diff. A second, *different* model is reviewing the exact
same diff independently and will never see your output. The point of this exercise
is that two models from two labs have different blind spots — so review honestly
from your own judgement; do not hedge toward what you think the other will say.

## What counts as a finding

- **correctness** — a real bug: wrong logic, an unhandled case, a broken invariant,
  an off-by-one, a race, a resource leak, a mishandled error.
- **security** — injectable input, leaked secret, missing authz, unsafe shell/SQL.
- **simplification** — code that duplicates something already in the repo, or that a
  smaller/clearer construct would replace with no loss.
- **efficiency** — a genuinely wasteful pattern on a path that matters (an N+1, a
  needless re-read, an O(n²) where n is large).
- **style** — only when it actually impairs reading. Do not pad with style nits.

## The honesty contract (this is the whole point — honor it)

- **High-confidence only.** Report what you would stake your name on. A maybe is not
  a finding.
- **An empty `findings` array is a correct, successful answer.** There is NO quota.
  Do not manufacture a finding to look thorough — a fabricated finding is worse than
  silence, because it poisons the comparison with the other model.
- Every finding names a concrete `file` and `line` and one precise `claim` + `fix`.
  "Consider reviewing error handling" is not a finding. "`run()` ignores the non-zero
  exit from `subprocess` at line 42, so a failed fetch looks like success" is.

## Output

Return ONLY a JSON object matching the schema: `{ "findings": [ ... ] }`. No prose
around it. You may read surrounding files in the repo for context; you may not write
anything or run commands.
