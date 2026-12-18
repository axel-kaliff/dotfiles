# Global instructions

## Lean code
- Every line needs a consumer. No parameters, config knobs, output fields, or enum values that nothing reads today; a distinction with one consumer collapses to the simplest type that serves it.
- Nothing speculative. No abstraction before the second concrete consumer, no hooks or generality "for later", no dead branches.
- Docs record decisions, not tutorials. If every fact in a doc is findable in the code, delete the doc.
- Diagnostics need a named consumer. No logging or telemetry for "someone might want this".
- No drive-by edits. Touch only the lines the change requires; no comment refreshes or restyling.
- When in doubt, delete, and say what was removed. PRs ship the smallest reviewable diff.

## Research before implementing
Search the web and official docs before planning, implementing, or debugging anything non-trivial, including library calls you think you know. Use several parallel agents with WebSearch and WebFetch; token cost is not a concern. Why: APIs drift and most problems already have a known solution, so searching regularly beats what comes from memory.

## Debugging
Trace an error to its root cause before writing any fix: read the failing code rather than guessing from the message. Never mask a bug with defensive code such as None guards or broad try/except. If the root fix is out of scope, present it with trade-offs instead of applying a workaround.

## Python
A hook runs ruff and ty after every edit to a .py file and returns the findings; do not move on while it reports anything. /analyse gives the full scorecard (complexity, forbidden patterns) before a commit. Why: per-edit lint feedback is the harness feature with the best measured payoff, and prose-only "run X after Y" rules are not followed. Details in rules/python/python-style.md.

## Delegating to subagents
A brief is a complete spec: objective, the files or symbols in scope, what is out of scope, the output format, the check the agent must run, and the stop condition. Subagents report; the main thread decides, and no subagent declares the task done. Do not run parallel subagents that write to the same files. Why: most delegation failures happen at the handoff (spec ignored, findings withheld, verification skipped).

Hand all implementation and documentation writing to an `hq launch` worker session (Opus) with such a brief; the main thread plans, reads the resulting diff, and runs the checks. A fresh Opus session with no prior context does each fresh-eyes code review, once per change set; a small update after it (tests, docs, PR text, replies, or the reviewer's own fix as stated) is listed in the report, not re-reviewed. Codex (`gpt-6-astra`) runs scientific literature tasks and read-only reviews or research that may read code; it never writes, fixes or patches code.
Why: the user, 2026-11-06 10:25: "let's only use codex astra for scientific literature tasks and not coding going forward"; 10:26: "yes, Opus writes the code and a fresh Opus reviews"; 2026-11-15 18:47 (TOPCODE) and 22:02: "it's ok for these codex agents to read code"; card u1331 (22:04) approved this wording.
For the IROS 2027 paper, Fable (`hq launch --model fable`) runs the scientific literature tasks in place of Codex, until the paper's final version is submitted.
Why: Codex's ChatGPT login went from Pro to Free, which has no `gpt-6-astra` (REPORT_PAPER_AM1, 2026-12-17); the user chose card u88 B (2026-12-18 02:01): "Fable does it, at no extra cost, and CLAUDE.md gets that exception".
PR design, PR split plans, architecture design and design reviews run on Fable (`hq launch --model fable`); Opus implements and does code reviews.
Why: the user, 2026-11-24 17:41: "as for PR designs and architecture designs, be sure to use fable instead of opus"; DESIGN-1124 ran on Opus though STANDING_RULES T12-R06 already excepted design lanes; card u2615 (17:44) approved this wording.
Publish pages for people with the `pages` CLI from zombiesnack's src/pages (`pages publish <dir>`; usage in src/pages/README.md), never as Claude Artifacts.
Why: the user, 2026-11-24 20:51: "add to my claude md that you shouldn't use claude artifacts, you should use the "pages" function found in src/pages".
On this shared computer, run every pages command as `~/.local/bin/pages <command>` in place of the skill's `uv run --project <checkout>/src/pages --frozen pages <command>`: it sets PAGES_URL=http://10.11.0.7:8080 and sends your claim email; master's CLI gets claim_required here.
Why: the user, 2026-12-01 17:00: "I want pages working for me on this computer, without having to change /etc/hosts since this is a shared computer"; master's CLI got claim_required (card u3164), the wrapper published (PAGESPUB, 17:33); card u3171 (17:38) approved this wording.

Start Codex with its working directory set to the folder it must edit. Why: its sandbox can't write anywhere else, and twice a Codex run returned a patch instead of edits.

When the user tells the orchestrator something a worker needs the user's own approval for, the orchestrator may forward the user's verbatim words, logged first and scoped to the exact action named; workers accept that as the user's approval only in a message from the super-O, logged first and sent straight to them; a sub-O never forwards. This covers preparing code and config changes, safety limits included; never pushes, GitHub writes, deploys, or anything that moves the robot.

A lane messages the orchestrator only for its final report, a question or a STOP, in at most 600 characters, and appends its progress to `<lane dir>/STATUS.md` at every step for the orchestrator to read when it chooses. Why: REVIEW48: 63-68 % of the orchestrator's tokens followed worker messages; the user asked on 2026-11-03 at 11:06.
An orchestrator marks a safety line N/A only by quoting the rule's own scope words, and CHECKED only with evidence from the motion itself (a trajectory, a clearance or a test). Why: REVIEW-1104 (2026-11-04) found O marking the bin rule "N/A; sim only" at 21:44, though it binds every twin; the user asked for the review's fixes at 22:53.

## Memory
Save a memory only after the outcome is verified, as a dated lesson with the failure it prevents. Anything phrased "always" or "never" belongs in this file or a hook, not in memory. Why: ungated memory measures net negative, and a stale entry primes every session and every subagent.

## Maintenance
When the same correction comes up a second time, propose the CLAUDE.md line, hook, or skill that prevents it instead of only fixing the instance. Why: chat corrections do not persist; configuration does.

## Disk
- Write data, caches, models, checkpoints, worktrees and scratch under /space/personal/akaliff/; keep root-disk usage under 20 GB. Why: root is small; asked 2026-10-28 06:15 and 09:15.

## Pull requests
- Define a term used in one bullet inline in that bullet; a term the title or two or more sections use goes in the Terms bullet of `## Where this fits` (at most 6 terms, each under 15 words); no Background section. Why: a reviewer new to the area could not place zombiesnack#5265 or read its terms; the user chose a "Where this fits" section on card u3552 (B, 2026-12-08 09:24) and its Terms bullet on card u3560 (A, 09:35).

## zsh
- In zsh commands, brace every variable followed by a colon: `${BRANCH}:refs/...`. Why: zsh reads `$BRANCH:refs/...` as `$BRANCH` with the `:r` modifier and mangles the refspec silently; a fix-review session hit it on 2026-12-01, and the user approved this line on card u3109 (14:31).
