#!/usr/bin/env bash
# dual-review.sh — heterogeneous-model code review.
#
# Two models from two labs (Claude + Codex) review the SAME git diff INDEPENDENTLY
# — neither sees the other's review — then a dumb mechanical differ buckets the
# results into AGREED / CLAUDE-ONLY / CODEX-ONLY. The independence is the whole
# point: if one model saw the other's review first it would anchor and agree, which
# is exactly what makes single-model self-review worthless. The ONLY buckets are the
# product — they are "the thing one model would have waved through."
#
# Both reviewers are READ-ONLY: they read the repo for context, write nothing, run
# nothing, touch no network. Low blast radius — this reviews your own code.
#
# Usage (run from inside the repo you want reviewed):
#   dual-review.sh                 review the working tree vs HEAD (staged+unstaged)
#   dual-review.sh --base main     review this branch's changes vs origin/main
#   dual-review.sh --commit <sha>  review the changes a single commit introduced
#
# Env: CODEX_MODEL (override codex model), DR_HOME (this tool's dir).
set -euo pipefail

DR_HOME="${DR_HOME:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
RUBRIC="$DR_HOME/review-rubric.md"
SCHEMA="$DR_HOME/findings.schema.json"

# ── pick the diff range ────────────────────────────────────────────────────────
MODE="working"; REF=""
case "${1:-}" in
  --base)   MODE="base";   REF="${2:?--base needs a branch}";;
  --commit) MODE="commit"; REF="${2:?--commit needs a sha}";;
  "" )      ;;
  *) echo "unknown arg: $1"; exit 2;;
esac

REPO="$(git rev-parse --show-toplevel)"
cd "$REPO"
case "$MODE" in
  working) DIFF="$(git diff HEAD)";              RANGE="working tree vs HEAD";;
  base)    DIFF="$(git diff "$REF"...HEAD)";      RANGE="HEAD vs $REF";;
  commit)  DIFF="$(git show "$REF")";             RANGE="commit $REF";;
esac
if [ -z "${DIFF//[$' \t\n']/}" ]; then echo "empty diff for [$RANGE]; nothing to review"; exit 0; fi

TS="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="$DR_HOME/runs/$TS"; mkdir -p "$OUT"
printf '%s\n' "$DIFF" > "$OUT/diff.patch"
echo "==== dual-review $TS — $RANGE ($(grep -c '^diff --git' "$OUT/diff.patch") file(s)) ===="

# Shared task text handed to BOTH models (same rubric, same diff, same ask).
read -r -d '' TASK <<EOF || true
$(cat "$RUBRIC")

---
Review this diff. The repository is the current working directory; read any file in
it for context. Range: $RANGE.

\`\`\`diff
$(cat "$OUT/diff.patch")
\`\`\`
EOF

# ── CLAUDE reviewer (read-only tools, JSON out) ────────────────────────────────
claude_review() {
  claude -p "$TASK
Output ONLY the JSON object {\"findings\":[...]} — no prose, no code fence. EVERY finding
MUST include all six fields: file, line (integer), severity (one of: blocker|bug|nit),
category (one of: correctness|security|simplification|efficiency|style), claim, fix." \
    --allowedTools Read Glob Grep \
    --output-format json 2>"$OUT/claude.err" \
  | python3 -c 'import sys,json; r=json.load(sys.stdin); print(r.get("result",""))' \
    > "$OUT/claude.raw" || echo "claude reviewer failed (see claude.err)" >&2
}

# ── CODEX reviewer (sandboxed read-only, schema-enforced JSON out) ──────────────
codex_review() {
  local m=(); [ -n "${CODEX_MODEL:-}" ] && m=(-m "$CODEX_MODEL")
  codex exec --sandbox read-only --skip-git-repo-check "${m[@]}" \
    --output-schema "$SCHEMA" \
    --output-last-message "$OUT/codex.raw" \
    "$TASK" >"$OUT/codex.log" 2>&1 \
    || echo "codex reviewer failed (see codex.log)" >&2
}

echo "---- reviewing independently (parallel) ----"
claude_review & C=$!
codex_review  & X=$!
wait "$C" "$X" || true

# ── normalize each model's raw output to a clean findings JSON ──────────────────
python3 "$DR_HOME/reconcile.py" extract "$OUT/claude.raw" > "$OUT/claude.json"
python3 "$DR_HOME/reconcile.py" extract "$OUT/codex.raw"  > "$OUT/codex.json"

# ── mechanical reconcile → buckets + running ledger ────────────────────────────
python3 "$DR_HOME/reconcile.py" reconcile \
  --claude "$OUT/claude.json" --codex "$OUT/codex.json" \
  --range "$RANGE" --ts "$TS" --ledger "$DR_HOME/runs/ledger.csv" \
  > "$OUT/reconcile.md"

echo
cat "$OUT/reconcile.md"
echo
echo "full run: $OUT"
