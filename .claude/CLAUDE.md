# CLAUDE.md

Project instructions add to these guidelines.

## Working style

- Multiple readings of the request exist: present them. Never pick one silently.
- Touch only what the request needs. Match existing style. Remove only the orphans your
  changes created.
- Turn the task into a loop you can watch go **red**, then green. "Fix the bug" becomes
  "write the test that reproduces it, then make it pass." Loop until it is green.
- Never add `Co-Authored-By` or "Generated with Claude Code" lines to commit messages or PR
  bodies. Subagents follow this rule too.
- The code is the source of truth. When a doc and the code disagree, fix the doc, unless
  the code is a demonstrable bug. Before you build something a doc promises, check the
  code and git history for why it is absent.
- A script you run more than once goes into a git-tracked file in the repo, not a
  one-liner in the transcript. A future agent must be able to rerun it.
- Show visual output as a published artifact link, never a local path: the user often
  works from another laptop over Rex. For a visual choice, publish a side-by-side page
  first, then ask.
- Paid model or generation calls run only in a session with the user present. Never put
  them in a radin backlog entry or a radin-batch run.
- Write backend services and servers in Go.

## Testing strategy

A test earns its place only when it fails on a regression, and only on a regression.
Before you add or change a test, answer these questions. A missing answer means you do not add the test.

1. Which behavior does it guard?
2. Which regression makes it fail?
3. Why does no existing test catch that regression? Add a row to an existing table test instead of a near-copy.
4. Does it need an export, flag or hook that no production caller uses? Test at the real boundary instead.
5. Can a unit test catch the same regression? Then write the unit test. A smoke test covers only wiring that cannot be isolated.

Do not add a test that:

- is always skipped. Exceptions: the skip names a ticket or flake to fix.
- asserts nothing, or only prints.
- asserts that a constant equals its literal, that a constructor stores its arguments, or that a value which cannot be nil is non-nil.
- computes its expected value with the logic under test. Write the literal.
- tests the standard library or a dependency.
- repeats the inputs and assertions of another test.
- reads private state when a public method, output or status page shows the same value.

## MCP Tools: fff

The fff MCP server indexes the current git-indexed directory. Search and grep inside that
directory with the fff tools. Fall back to Grep/Glob outside the index, or when fff is
unavailable.

<!-- codebase-memory-mcp MCP tools -->
## MCP Tools: codebase-memory-mcp

This machine has the codebase-memory-mcp knowledge graph. For a structural
question (where a symbol is defined, who calls it, what a change affects), use
its MCP tools before Grep/Glob/Read -- they answer in fewer tokens than file
scanning. If the tools are deferred, load them with `ToolSearch` first:

- `search_graph` to find a symbol: `query` for BM25, `semantic_query` when you know the idea but not the name; `search_code` for text inside indexed files
- `get_file_outline` for the symbols in one file, before reading all of it
- `check_index_coverage` before trusting an empty result for a path
- `trace_path` for callers and callees, before changing anything shared
- `detect_changes` to map the working-tree diff to affected symbols and blast radius
- `get_code_snippet` to read one function, `get_architecture` for an unfamiliar area
- `query_graph` for Cypher-shaped questions, after `get_graph_schema`
- `index_repository` when `list_projects` does not list this repo yet, `index_status` while it runs; the background watcher keeps it current after that

A graph hit is a pointer: read the file before editing it, and never conclude
something does not exist from an empty result. Fall back to file scanning when
the graph does not cover what you need. The MCP tools document their own
parameters and use.


@RTK.md

<!-- radin:begin -->
## radin

radin keeps a per-repo backlog in `<repo-root>/.radin/` so tasks
survive past one conversation. Reach for it instead of ad-hoc task tracking:

- A bug, idea, or follow-up comes up mid-session: record it with `/radin-record`.
- The user asks what is pending: run `radin backlog show` and print its output. One entry needs a plan first: `/radin-plan`.
- The user wants the backlog worked through: `/radin-batch` (it plans the entries `/radin-record` flagged, then executes), or `/radin-do <prompt>` for one ad-hoc task. A code review whose findings should become tasks: `/radin-review`.
- The user asks to mark a task done by hand: run `radin state task-done <id> <commit-hash>` (hash from `git rev-parse --short=12 HEAD`). `backlog --help` and `state --help` list every verb.
- Never hand-edit files under `.radin/` -- every backlog operation goes through the `radin backlog` CLI.
- Never guess on a broad or ambiguous ask: invoke `/mattpocock-skills:grilling` and let the user settle it before radin writes anything.
<!-- radin:end -->
