---
name: fix-bugbot
description: Check a pull request's Bugbot review comments, verify each finding, and fix the real ones. Use when the user says "fix bugbot", "check bugbot on PR 45", "look at the bugbot comment", or similar.
---

# Fix Bugbot

The user gives a PR number or URL (e.g. "fix bugbot 45"). If none is given, use the PR for the current branch.

## Steps

1. Fetch the PR and its review comments (`gh pr view <n> --comments`, `gh api repos/{owner}/{repo}/pulls/<n>/comments`). Keep only comments from Bugbot (`cursor[bot]`). Skip findings that are already resolved or outdated.
2. Check out the PR branch if it isn't already checked out.
3. For each Bugbot finding:
   - Read the referenced code and decide whether the issue is real. Reproduce it or write a failing test if practical.
   - If real: make a minimal fix that matches the surrounding code.
   - If a false positive: note the concrete reason.
4. Run the relevant tests, lint, and type-check.
5. Commit fixes with conventional commits (e.g. `fix: handle null user in session lookup`) and push to the PR branch.
6. Reply on each Bugbot comment with "Fixed in <sha>" or the reason it's not an issue.

## Output

A short table: each finding, verdict (real / false positive), and what was done.
