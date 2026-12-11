---
name: lean-review
description: Strips a branch or file to its minimum before a PR. Five report-only reviewers fan out (bugs, cuts, redesigns with a clean-slate rethink, session-narration prose, fit with the whole project); the orchestrator verifies every finding and applies only what the user approves. Use when a diff feels bigger than the change it makes, a design heavier than its problem, or after a long agent session. Do not use for a routine correctness review (/ai-dev:review or /code-review), for fixing PR comments (/sicsai:fix-review), or for design critique of code that is not a diff (/rethink).
argument-hint: "[file or directory path]"
user-invocable: true
---

# Lean Review

Five report-only reviewers propose; you verify; the user disposes. Nothing is cut or rebuilt until the user approves it.

The score is two numbers against the merge-base: lines added, to minimize, and lines removed, to maximize. Net delta and total churn are not the score. Swapping 40 added lines for 40 different ones scores zero; deleting 40 pre-existing lines the branch orphaned scores 40 removed. Count with `git diff --numstat <base>...HEAD | awk '{a+=$1; d+=$2} END {print a, d}'`.

Tests and their data hold at most 30 % of a branch's added lines, written line-efficiently: several checks per test, shared fixtures, helpers and parametrize, no trivial tests. Even over the cap, a test that is the only evidence for a safety claim the change records, or that a published review reply cites, stays.

Announce: "Summoning the veteran-unix, leanness, simplicity, agent-speak, and context reviewers..."

## Step 1: Target
`$ARGUMENTS` is a file or directory; otherwise the branch diff vs main/master (agents detect the merge-base).
On a branch target, run from the target worktree before Step 2, with <base> as in the score's count; it prints the share line:
```bash
awk -F'\t' 'FNR == NR { split($1, m, " "); size[$2] = m[4]; next } { t = $3 ~ /(^|\/)(tests|fixtures)\// || $3 ~ /(^|\/)(test_[^\/]*|[^\/]*_test|conftest)\.py$/; a[t] += $1 == "-" ? int((size[$3] + 79) / 80) : $1 } END { s = a[0] + a[1]; printf "tests+data %d of %d added lines: %d %%; at code %d the 30 %% cap allows %d\n", a[1], s, s ? int((100 * a[1] + s - 1) / s) : 0, a[0], int(30 * a[0] / 70) }' <(git ls-tree -r -l --full-tree HEAD) <(git diff --numstat --no-renames <base>...HEAD)
```

## Step 2: Fan out, five agents in one message
Each agent's own file carries its method and output format. The brief adds the target and the lane boundary. When an orchestrator's lane BRIEF governs the work, each brief also carries the `## Decided` sections of the base brief and every amendment in force, verbatim, as constraints, and nothing else of the lane's (no REPORT, STATUS, PR body or earlier verdicts), plus: "A finding that contests one of these goes in a separate 'Contests <id>' list with the defect it causes."
- `veteran-unix-reviewer`: bugs and load-bearing code. "Top 10 findings by severity, under 100 lines; also flag unearned abstraction."
- `leanness-reviewer`: what to delete. "Ranked cut list reaching 40 to 50% of added lines, cheapest first, a cost label on each; pre-existing code the branch orphaned counts as removed lines; leave whole-design restructures to the simplicity reviewer." Add the share line.
- `simplicity-reviewer`: what to rebuild simpler. "Halve the moving parts of the heaviest constructs; leave dead code to the leanness reviewer. Also give the from-scratch added-line count: sketch the leanest from-scratch design that delivers the same behaviours and consumers, with its added-line count vs the current diff's, or say the current design is already near-minimal." That sketch is the rethink below.
- `agent-speak-reviewer`: prose about the session rather than the code. "Strip test on every candidate; in design docs reframe, never delete."
- `context-reviewer`: the change against the whole project. "Leave line-level cuts and local redesigns to the leanness and simplicity reviewers."
- `import-boundary-reviewer`, only when the user asks for it: dependency direction. Its findings then go through the same verify, present and apply steps as the others', and a BRANCH-INTRODUCED violation it reports is still always fixed.

## Step 3: Verify every entry yourself
Do not trust an agent's evidence and do not drop entries silently.
- Cuts: grep the symbol name repo-wide, including dynamic references (config paths, string dispatch, entry points, doc links). A symbol's own tests are not consumers. A test cut needs the behaviour it pins to be tautological or pinned elsewhere, unless the reviewer counts it toward the 30 % cap (its entries up to #j): then it is CHEAP, its cost naming the check it drops; a test the cap's exception keeps is REJECTED. A merge or parametrize entry keeps every check of the tests it merges, or names the dropped one in its cost. Anything veteran-unix flagged is RISKY at best. Cuts stay inside the target or delete pre-existing code the target left without a consumer.
- Completeness: enumerate every function and class the diff adds and grep each for production callers; add a missed dead symbol as ORCHESTRATOR-ADDED, tests included.
- Redesigns and the rethink: re-derive that every caller and behaviour survives the sketch. Compare the rethink against the branch after SAFE and CHEAP cuts, not the raw diff; not fewer added lines means REJECTED; a sketch that rewrites pre-existing code counts what it adds back. Overlapping entries are alternatives; savings never double-count.
- Agent-speak: re-run the strip test; rationale a reader cannot re-derive from the code stays (REJECTED, or downgraded to REWRITE with the fact kept). Every REWRITE arrives as finished text. Label pre-existing prose so the user can decline the drive-by.
- Rulings: an entry of any reviewer that a `## Decided` line settles gets the verdict RULED <id>, kept visible like REJECTED; an entry in a Contests list is verified like any other.
- Context: re-read each finding's evidence lines and re-grep each existing mechanism and second consumer it names; one that is not code in master or an open PR, or a finding marked SPECULATIVE, makes the finding REJECTED. Verdicts are CONFIRMED; ELSEWHERE, a confirmed finding that changes another PR or a later brief, not this one (name what it changes); or REJECTED.

Verdicts for cuts, redesigns, and the rethink: SAFE; CHEAP (state the cost); RISKY (state what did not hold); BREAKS (state what); REJECTED (state why, and keep it visible so the overreach rate shows).

## Step 4: Present, then ask
Show the annotated cut list (rank, −added, +removed, running total, cost, verdict, rationale), the redesign list with sketches inline, the rethink sketch with its verified size comparison even when REJECTED, the CONFIRMED agent-speak table with replacement text inline, then veteran-unix's bugs as a fix-work table, then the context reviewer's Context and Considerations sections and its CONFIRMED findings. Ask via AskUserQuestion: one question for cuts and one for redesigns (all SAFE / SAFE and CHEAP / everything except BREAKS, RULED and REJECTED / nothing), one for agent-speak when non-empty (all CONFIRMED / branch-added only / rewrites only / nothing), one for context findings when non-empty (all CONFIRMED / nothing; Step 5 applies them with the redesigns), and one for the rethink only if it verified leaner. Custom subsets are fine. Apply nothing before the answers.

## Step 5: Apply and verify
Apply exactly the approved entries, in order: adopted rethink, redesigns, cuts whose code still exists, agent-speak edits; mark subsumed entries SUPERSEDED. Run the project's gates and the tests for touched files. A failing cut or redesign is restored and marked REJECTED (broke <gate>). Agent-speak edits must leave no changed line of code.
After the gates pass and the approved fixes are committed, run `/home/akaliff/dotfiles/claude/.claude/hooks/lean-review-gate.py --record` from the target worktree.

## Step 6: Report
Lines added and lines removed vs the merge-base, before and after; on a branch target, the share line before and again after Step 5's commit (it reads commits only), naming an after over 30 % as over the cap; the final state of every list, each row naming its reviewer in full (`leanness-reviewer`, never an initial), including what was not applied and why; agent-speak deleted, rewritten, and kept; veteran-unix findings left open. Nothing committed or pushed.
End the report with one line, exactly `## <name> <patch-id>`, for each reviewer that ran: `veteran-unix-reviewer`, `leanness-reviewer`, `simplicity-reviewer`, `agent-speak-reviewer`, `context-reviewer`. The patch-id is the one `--record` wrote, read from the target worktree: `cat "$(git rev-parse --path-format=absolute --git-common-dir)/lean-review/$(git symbolic-ref --short HEAD)"`. `lean-review-gate.py --check --repo <worktree> --branch <branch> --aidev <file>` needs these lines in <file> plus `## ai-dev:review <patch-id>`, which the caller adds only after it ran ai-dev:review at that patch-id.

## Gotchas
- The reviewers are calibrated to overreach. Every entry needs your verdict; REJECTED entries stay visible.
- A symbol whose only references are its definition and its own tests is dead, tests included. The agents' lists bound what they found, not what exists.
- The rethink competes with the trimmed branch, not the raw diff; most rethinks lose that comparison.
- Deleting prose loses knowledge silently. When in doubt, REWRITE with the fact kept rather than DELETE.
