#!/usr/bin/env python3
"""reconcile.py — the dumb mechanical differ.

Two jobs, picked by argv[1]:

  extract <raw_file>     Pull the {"findings":[...]} object out of a model's raw
                         output (which may be wrapped in prose or a code fence) and
                         print clean normalized JSON. Never invents or edits findings.

  reconcile --claude A.json --codex B.json --range R --ts T --ledger L
                         Bucket the two finding sets into AGREED / CLAUDE-ONLY /
                         CODEX-ONLY and print a markdown report. Append one tally row
                         to the ledger CSV (the honest "does a 2nd model catch more?"
                         measurement). The model never gets to collapse a disagreement
                         — matching is purely positional (file + nearby line).
"""
import sys, json, re, csv, os, argparse

LINE_SLOP = 3  # findings within this many lines on the same file count as "the same spot"


def extract(path):
    try:
        raw = open(path, encoding="utf-8").read()
    except FileNotFoundError:
        return {"findings": []}
    # Prefer a fenced ```json block; else the first {...} that parses.
    candidates = re.findall(r"```(?:json)?\s*(\{.*?\})\s*```", raw, re.S)
    candidates += re.findall(r"(\{.*\})", raw, re.S)
    for c in candidates:
        try:
            obj = json.loads(c)
        except json.JSONDecodeError:
            continue
        if isinstance(obj, dict) and "findings" in obj:
            return {"findings": [_norm(f) for f in obj["findings"] if isinstance(f, dict)]}
    return {"findings": []}


def _norm(f):
    try:
        line = int(f.get("line", 0) or 0)
    except (TypeError, ValueError):
        line = 0
    return {
        "file": str(f.get("file", "")).strip().lstrip("./"),
        "line": line,
        "severity": str(f.get("severity", "")).strip().lower(),
        "category": str(f.get("category", "")).strip().lower(),
        "claim": str(f.get("claim", "")).strip(),
        "fix": str(f.get("fix", "")).strip(),
    }


def _same_spot(a, b):
    # Same file + nearby line is necessary but NOT sufficient: two different bugs
    # often sit a line apart (calibration caught a TOCTOU and a double-stat at 47/48
    # being falsely merged). Require the category to agree too, when both supply one.
    if a["file"] != b["file"] or abs(a["line"] - b["line"]) > LINE_SLOP:
        return False
    if a["category"] and b["category"] and a["category"] != b["category"]:
        return False
    return True


def reconcile(args):
    claude = json.load(open(args.claude))["findings"]
    codex = json.load(open(args.codex))["findings"]

    agreed, codex_left = [], list(codex)
    claude_only = []
    for c in claude:
        hit = next((x for x in codex_left if _same_spot(c, x)), None)
        if hit:
            agreed.append((c, hit)); codex_left.remove(hit)
        else:
            claude_only.append(c)
    codex_only = codex_left

    def fmt(f, other=None):
        # AGREED pairs: fill a missing severity/category from the other model's view.
        sev = f["severity"] or (other or {}).get("severity", "")
        cat = f["category"] or (other or {}).get("category", "")
        return f"- `{f['file']}:{f['line']}` **[{sev or '?'}/{cat or '?'}]** {f['claim']}\n  - _fix:_ {f['fix']}"

    out = [f"# Dual-review — {args.range}", ""]
    out.append(f"Claude raised **{len(claude)}**, Codex raised **{len(codex)}**. "
               f"Agreed on **{len(agreed)}**; "
               f"**{len(claude_only)}** Claude-only, **{len(codex_only)}** Codex-only.")
    out.append("")
    out.append("> The ONLY buckets are the payload — issues one model would have shipped "
               "without the other. The AGREED bucket is what single-model review already covers.")
    out.append("")
    out.append(f"## CODEX-ONLY ({len(codex_only)}) — Claude missed these")
    out += [fmt(f) for f in codex_only] or ["- _(none)_"]
    out.append("")
    out.append(f"## CLAUDE-ONLY ({len(claude_only)}) — Codex missed these")
    out += [fmt(f) for f in claude_only] or ["- _(none)_"]
    out.append("")
    out.append(f"## AGREED ({len(agreed)})")
    out += [fmt(c, x) for c, x in agreed] or ["- _(none)_"]
    out.append("")

    # honest measurement: one row per run
    new = not os.path.exists(args.ledger)
    with open(args.ledger, "a", newline="") as fh:
        w = csv.writer(fh)
        if new:
            w.writerow(["ts", "range", "claude_n", "codex_n", "agreed", "claude_only", "codex_only"])
        w.writerow([args.ts, args.range, len(claude), len(codex),
                    len(agreed), len(claude_only), len(codex_only)])

    print("\n".join(out))


def main():
    if len(sys.argv) >= 3 and sys.argv[1] == "extract":
        print(json.dumps(extract(sys.argv[2]), ensure_ascii=False)); return
    p = argparse.ArgumentParser()
    p.add_argument("cmd", choices=["reconcile"])
    p.add_argument("--claude", required=True); p.add_argument("--codex", required=True)
    p.add_argument("--range", required=True); p.add_argument("--ts", required=True)
    p.add_argument("--ledger", required=True)
    reconcile(p.parse_args())


if __name__ == "__main__":
    main()
