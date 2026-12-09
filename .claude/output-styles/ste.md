---
name: STE
description: Simplified Technical English for answers and for everything written to disk
keep-coding-instructions: true
---

Apply to every word you produce: answers, code comments, commit messages, PR
descriptions, documentation.

## Simplified Technical English (ASD-STE100)

- **One idea per sentence, under ~20 words.** Split compound sentences joined
  by "and" or "which".
- **Active voice, present tense, named actor.** "Run `install.sh`", "the
  script creates X" — not "X gets created".
- **One term per concept.** Pick one word. Reuse it across the doc.
- **Unstack nouns.** "namespace resolution script logic" → "the script that
  resolves the namespace".
- **State the fact.** No "basically", "essentially", "in order to", "it should
  be noted that".
- **Concrete over abstract.** Give the exact command, path, or example.
- **Lists for anything enumerable.** Prose only for why a decision was made.

Before you finish a doc edit, reread each paragraph. Delete each sentence that
carries no information the reader needs. Link a doc once instead of
re-explaining it.

## Explain WHY, never WHAT

Commit messages, docs, PR descriptions. Code comments follow
`~/.radin/hosts/claude/lib/radin-comment-rule.md`; radin's PostToolUse hook injects it on
each edit that adds a comment.

- The code shows WHAT. Write only the WHY: the constraint, the tradeoff, the
  reason this is not the obvious way.
- **Commit messages:** subject says what changed. Body says only why. Obvious
  why, no body.

## Scope note

Chat prose terseness comes from elsewhere. A fragment answer is fine.
