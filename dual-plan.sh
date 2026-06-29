#!/usr/bin/env bash
# dual-plan.sh — two different-lab models design the SAME open brief, then collide.
#
# Goal: prove the two models are DIFFERENT (different taste), not that a merge is
# "better". On a deliberately vague brief with no right answer, taste is the only
# free variable — so difference in the design IS difference in taste.
#
#   brief → Claude designs A ─┐  (independent, no peeking)
#           Codex  designs B ─┘
#                 ↓ swap
#           Claude sees B → A' (+ CONCEDED / HELD FIRM / NEW)
#           Codex  sees A → B' (+ CONCEDED / HELD FIRM / NEW)
#
# The exchange is a robustness test: do they hold their taste when shown a different
# one, or dissolve into agreement (cosmetic consensus)? HELD FIRM is the taste
# fingerprint. NO model judges "better" — you (the human) read and see the difference.
#
# CLI only, no API keys: claude -p (Claude Code) + codex exec (ChatGPT login).
# Cost per run: 2 Claude calls + 2 Codex calls.
#
# Usage:
#   dual-plan.sh ideas/hq-agents-space.md            full run (4 model calls)
#   dual-plan.sh ideas/hq-agents-space.md --dry-run  print the exact briefs, spend nothing
set -euo pipefail

DR_HOME="${DR_HOME:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
IDEA_FILE="${1:?usage: dual-plan.sh <idea-file> [--dry-run]}"
DRY=0; [ "${2:-}" = "--dry-run" ] && DRY=1
IDEA="$(cat "$IDEA_FILE")"

TS="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="$DR_HOME/runs/plan-$TS"; mkdir -p "$OUT"
echo "==== dual-plan $TS — $(basename "$IDEA_FILE") (dry_run=$DRY) ===="

# ── shared phase-1 brief (identical for both models) ───────────────────────────
read -r -d '' P1 <<EOF || true
You are one of two senior engineers, each INDEPENDENTLY designing a response to the
brief below. A different engineer — a different AI from a different lab — is designing
theirs in parallel; you will not see it. This brief is deliberately open: there is no
single right answer, so your TASTE is the whole point. Commit to a specific point of
view. Do NOT give a menu of options — give YOUR design, the one you'd actually build.

Structure loosely: a one-line vision; the design decisions you're making and WHY; what
each agent exposes and how; what you'd build first. Tight and opinionated, not an essay.

=== BRIEF ===
$IDEA
EOF

if [ "$DRY" = 1 ]; then
  printf '%s\n' "$P1" > "$OUT/phase1-brief.txt"
  echo "---- PHASE-1 BRIEF (sent identically to Claude and Codex) ----"
  cat "$OUT/phase1-brief.txt"
  echo
  echo "---- PHASE-2 will send each model: this brief + its own plan + the other's plan,"
  echo "     and ask for a revised design ending in CONCEDED / HELD FIRM / NEW. ----"
  echo "dry run: nothing spent. briefs in $OUT"
  exit 0
fi

# ── PHASE 1: independent designs (parallel) ────────────────────────────────────
claude_call() { claude -p "$1" --output-format json 2>"$2" \
  | python3 -c 'import sys,json; print(json.load(sys.stdin).get("result",""))'; }
codex_call() { codex exec --sandbox read-only --skip-git-repo-check \
  --output-last-message "$2" "$1" >"$3" 2>&1; }

echo "---- phase 1: independent designs ----"
claude_call "$P1" "$OUT/claudeA.err" > "$OUT/claudeA.md" &
codex_call  "$P1" "$OUT/codexB.md" "$OUT/codexB.log" &
wait
echo "  Claude plan A: $(wc -l < "$OUT/claudeA.md") lines | Codex plan B: $(wc -l < "$OUT/codexB.md") lines"

# ── PHASE 2: collide — each sees the other, revises, declares taste ─────────────
p2() {  # $1 = your-plan file, $2 = other-plan file
read -r -d '' X <<EOF || true
Here is the brief, YOUR original design, and the OTHER engineer's design. The goal is
NOT to merge into one agreed plan and NOT to decide who is better. Read theirs honestly,
then tell me where your taste genuinely MOVES and where it genuinely HOLDS. Do not be
agreeable for its own sake — if their take isn't to your taste, keep yours and say why.

First give your revised design (incorporate only what genuinely improves yours). Then end
with EXACTLY these three sections, 2-5 bullets each, with these exact headers:
## CONCEDED — where their design actually changed your mind, and why
## HELD FIRM — where you keep your own choice despite theirs, and why (this is your taste; holding is fine)
## NEW — any idea the collision sparked that neither design had

=== BRIEF ===
$IDEA

=== YOUR original design ===
$(cat "$1")

=== THE OTHER engineer's design ===
$(cat "$2")
EOF
printf '%s' "$X"; }

echo "---- phase 2: collision (parallel) ----"
claude_call "$(p2 "$OUT/claudeA.md" "$OUT/codexB.md")" "$OUT/claudeA2.err" > "$OUT/claudeA2.md" &
codex_call  "$(p2 "$OUT/codexB.md" "$OUT/claudeA.md")" "$OUT/codexB2.md" "$OUT/codexB2.log" &
wait
echo "  revised: Claude A' + Codex B'"

# ── assemble the difference-centric report (no quality verdict) ─────────────────
python3 - "$OUT" > "$OUT/report.md" <<'PY'
import sys, re, pathlib
out = pathlib.Path(sys.argv[1])
def read(n):
    p = out/n
    return p.read_text(encoding="utf-8").strip() if p.exists() else "_(missing)_"
def section(txt, header):
    m = re.search(rf"^##\s*{header}\b.*?$(.*?)(?=^##\s|\Z)", txt, re.S|re.M)
    return m.group(1).strip() if m else "_(none stated)_"
A, B = read("claudeA.md"), read("codexB.md")
A2, B2 = read("claudeA2.md"), read("codexB2.md")
r = ["# Dual-plan — difference report", "",
     "Two different-lab models, same vague brief. Read A vs B for the raw taste split;",
     "read HELD FIRM to see whose taste survived the collision (robust difference) vs",
     "CONCEDED (where it moved). No 'better' verdict — that call is yours.", "",
     "## The taste collision (after each saw the other)", ""]
for who, txt in (("CLAUDE", A2), ("CODEX", B2)):
    r += [f"### {who} — held firm", section(txt, "HELD FIRM"), "",
          f"### {who} — conceded", section(txt, "CONCEDED"), "",
          f"### {who} — new", section(txt, "NEW"), ""]
r += ["---", "## Plan A — Claude (original)", "", A, "",
      "## Plan B — Codex (original)", "", B, "",
      "## Plan A' — Claude (after seeing B)", "", A2, "",
      "## Plan B' — Codex (after seeing A)", "", B2]
print("\n".join(r))
PY

echo; echo "report: $OUT/report.md"