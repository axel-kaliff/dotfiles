---
name: context-review
description: Checks a change against the whole project it lands in. One report-only reviewer on Fable builds the project's context (purpose, existing mechanisms, in-flight work, the user's goals) and flags re-built mechanisms, special cases beside a general form, fights with the architecture, changes that make the next one touch many files, and code placed at a path narrower or wider than what it serves; you verify every finding. Use on a PR number, a branch or a path when a change may solve its immediate problem without the bigger picture. Do not use to strip a diff (/lean-review, which runs this reviewer among its seven) or for a correctness review (/code-review).
argument-hint: "[PR number, branch, or path]"
user-invocable: true
---

# Context Review

One report-only reviewer proposes; you verify; the user disposes. This skill changes no file; it adds only Step 1's worktree.

## Step 1: Target
`$ARGUMENTS` is a PR number, a branch, or a file or directory path; otherwise the current branch's diff against main or master.
For a PR, fetch its head (`timeout 120 git fetch origin pull/<n>/head:pr-<n>`) and add a worktree at it (`git worktree add /space/personal/akaliff/wt/<repo>-pr<n> pr-<n>`); give the agent that path to read and grep, so its evidence refs resolve at the head.

## Step 2: Run the reviewer
Launch `context-reviewer` with the target and any goals doc the session knows of. Its own file carries its method and output format.

## Step 3: Verify every finding yourself
Do not trust the agent's evidence and do not drop findings silently.
- Re-grep each existing mechanism and second consumer a finding names, at the path or PR it gives; one that is not code in master or an open PR, or a finding marked SPECULATIVE, makes the finding REJECTED.
- Re-read the evidence lines: the change does what the finding says, and the smallest change still serves every caller of the code it touches.

Verdicts: CONFIRMED; ELSEWHERE, a confirmed finding that changes another PR or a later brief, not this one (name what it changes); or REJECTED (state why, and keep it visible so the overreach rate shows).

## Step 4: Present
Show the agent's Context section, its Considerations, then the findings table with your verdict on each, and its verdict on the change. Apply nothing.
