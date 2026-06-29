# Example brief: redesign a background-jobs status page

A deliberately **vague** brief is the point of `dual-plan` — with no single right answer,
the only thing that can vary between two models is taste, so the difference in their
designs *is* the difference in taste. Keep your real briefs open like this one.

## Context (what exists today)
- A small web app runs a handful of **background jobs** on a schedule: an importer, a
  nightly cleanup, an email digest, a search re-indexer.
- Today they're invisible — they log to a file and occasionally page someone on failure.
  There's no page that shows what they are or what they've been doing.

## The idea (open — you decide the rest)
Design a single status page for these jobs. Each job should **expose something about
itself** — what it does, when it last ran, what it produced, what it's allowed to touch —
but how you structure that, what metaphor (if any) you use, whether it's playful or
strictly operational, live or static, is up to you.

Commit to a point of view. Don't give a menu of options — give the one design you'd
actually build, and say why.
