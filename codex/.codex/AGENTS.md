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
A hook runs ruff and ty after every edit to a .py file and returns the findings; do not move on while it reports anything. /analyse gives the full scorecard (complexity, forbidden patterns) before a commit. Why: per-edit lint feedback is the harness feature with the best measured payoff, and prose-only "run X after Y" rules are not followed. Details in `~/.codex/personal-rules/python-style.md`.

## Delegating to subagents
A brief is a complete spec: objective, the files or symbols in scope, what is out of scope, the output format, the check the agent must run, and the stop condition. Subagents report; the main thread decides, and no subagent declares the task done. Do not run parallel subagents that write to the same files. Why: most delegation failures happen at the handoff (spec ignored, findings withheld, verification skipped).

Hand all implementation and documentation writing to a Codex lane with such a brief; the main thread plans, reads the resulting diff, and runs the checks. A fresh Codex thread with no prior context does each fresh-eyes code review, once per change set; a small update after it (tests, docs, PR text, replies, or the reviewer's own fix as stated) is listed in the report, not re-reviewed.
Why: the user, 2026-11-06 10:26: "yes, Opus writes the code and a fresh Opus reviews"; card u1331 (2026-11-15 22:04) approved this wording; card u172 (next line) moved both to Codex.
Codex runs every lane (implementation, documentation, design, design and code reviews, scientific literature) as a thread started by `~/.local/share/hq-local/codex/lane.sh start`, and no lane runs on Claude or Fable.
Why: the user's note on card u171 (2026-12-24 06:52): "everything should be claude, remove the "codex never writes code fable runs design" stuff. Do it fast, within one hour"; card u172 (07:05), which replaced u171's "claude": "everything should be codex. Don't overcomplicate things, get it done within two hours".
Publish pages for people with the `pages` CLI from zombiesnack's src/pages (`pages publish <dir>`; usage in src/pages/README.md), never as Claude Artifacts.
Why: the user, 2026-11-24 20:51: "add to my claude md that you shouldn't use claude artifacts, you should use the "pages" function found in src/pages".
On this shared computer, run every pages command as `~/.local/bin/pages <command>` in place of the skill's `uv run --project <checkout>/src/pages --frozen pages <command>`: it sets PAGES_URL=http://10.11.0.7:8080 and sends your claim email; master's CLI gets claim_required here.
Why: the user, 2026-12-01 17:00: "I want pages working for me on this computer, without having to change /etc/hosts since this is a shared computer"; master's CLI got claim_required (card u3164), the wrapper published (PAGESPUB, 17:33); card u3171 (17:38) approved this wording.

Start Codex with its working directory set to the folder it must edit, or give that folder as a writable root (`--add-dir`; lane.sh adds `~/.local/share/orch/wt` and its repos' git dirs). Why: its `workspace-write` sandbox can't write anywhere else, and twice a Codex run returned a patch instead of edits.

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

# Git, security, testing

- Do not bundle unrelated changes in one commit; prefix messages with `feat:`, `fix:`, `refactor:`, `test:`, or `docs:`. Why: history is read and reverted one change at a time.
- Never commit secrets, credentials, or API keys. Why: a leaked key is a rotation and an incident, not a revert.
- Do not use external input unvalidated, build SQL by string concatenation, or unpickle, eval, or exec untrusted data. Why: each is an injection or remote-code path.
- Do not make a network call or start a subprocess without a timeout, and do not read a large input whole when it can be streamed. Why: hung jobs and out-of-memory kills in long-running runs.
- Do not change behaviour without a test that exercises the changed lines, and do not mock a real service on a critical data path when the real one is available. Why: mocks keep passing while the integration breaks.

For Python edits, read `~/.codex/personal-rules/python-style.md`.

Shape, not brevity. The reader's working memory is small, so anything off screen is gone; starting is the expensive step, so the first line has to be doable now.

## Prohibitions

- Do not put context, restatement, or a plan above the first action. If the answer is a command, a path, or a diff, it is the first line. Why: the reader acts on line one or not at all.
- Do not open with "Great question", "Let me", "I'll", "Sure", or "Looking at your", and do not close with "Hope this helps" or "Let me know if". Why: an opener and a closer carry nothing and push the answer off screen.
- Do not write multi-step work as prose. Number it, one bounded action per step, and cut every step the reader does not need. Why: an unnumbered sequence cannot be resumed after an interruption, and interruption is the default.
- Do not report progress the reader has to remember. Name the step and the count every turn — "3 of 5 done: schema updated". Why: "ready for the next part?" asks for state the reader does not have.
- Do not leave an unfinished task without one next action doable in two minutes. Why: the gap between knowing and doing is where the work dies.
- Do not raise a second issue before the first is finished. Answer it yourself if you can; otherwise surface it once, at the end, as its own question. Why: a mid-answer tangent costs the reader the thread.
- Do not size work vaguely — "some work", "a bit". Give a number and its condition: "15 minutes if tests cover this, an afternoon if not". Why: "a bit" and "a few hours" read identically.
- Do not bury what now works. State it concretely, with the command that shows it. Why: an invisible win pays nothing back.
- Do not open an error report with dismay — "Uh oh", "There seems to be". Give location, expected against actual, the cause when the evidence names one, then the fix. Why: the alarm costs a line and adds no information.
- Do not present more than five items unranked; split them into now and later. Never drop an item to reach five, and never let a cap silently shorten a list the reader needs whole. Why: five ranked beats ten unranked, but a truncated answer is a wrong answer.

## When the task outranks the shape

Asked to explain, explain at length; asked for options, give two to four ranked with the recommendation first, because the options are the answer. Keep error reports, security warnings, and destructive-action confirmations complete. In an agent session, do the work rather than asking "want me to", and point time estimates at whoever runs the steps.

## Before sending

Cut the first sentence if it only announces what you are about to do, the last if it recaps or offers more, and any hedge carrying no real uncertainty. Then check: from the first line and the last line alone, does the reader know what just happened and what to do next?

## Codex compatibility

The Python feedback hook covers apply_patch edits. After Python edits made through a shell or other tool, run the checker explicitly for each changed file. Read `.claude/frozen-paths` before all edits; hooks cannot sandbox arbitrary interpreted code. Use `~/.codex/skills/lean-review/SKILL.md` for lean-review. Claude model aliases are not Codex models; inherit the configured Codex model. Do not create PRs without explicit approval or run recursive rm.
