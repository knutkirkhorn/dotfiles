---
name: fix-bugbot
description: Check a GitHub pull request's or GitLab merge request's Bugbot review comments, verify each finding, and fix the real ones. Use when the user says "fix bugbot", "check bugbot on PR 45", "check bugbot on MR 12", "look at the bugbot comment", or similar.
---

# Fix Bugbot

The user gives a PR/MR number or URL (e.g. "fix bugbot 45"). If none is given, use the PR/MR for the current branch.

## Detect the host

Check `git remote get-url origin` (or the URL the user gave):

- `github.com` (or a GitHub Enterprise host) → use `gh`.
- `gitlab.com` or a self-hosted GitLab → use `glab`.

Bugbot posts as `cursor[bot]` on GitHub. On GitLab, identify it by an author name or username containing "bugbot" or "cursor".

## Steps

1. Fetch the review comments and keep only Bugbot's. Skip findings that are already resolved or outdated.
   - GitHub: `gh pr view <n> --comments` and `gh api repos/{owner}/{repo}/pulls/<n>/comments`.
   - GitLab: `glab mr view <n> --unresolved` and `glab api projects/:fullpath/merge_requests/<n>/discussions --paginate` (each discussion has an `id` and its notes have `author`, `body`, `position`, and `resolved`).
2. Check out the branch if it isn't already checked out: `gh pr checkout <n>` or `glab mr checkout <n>`.
3. For each Bugbot finding:
   - Read the referenced code and decide whether the issue is real. Reproduce it or write a failing test if practical.
   - If real: make a minimal fix that matches the surrounding code.
   - If a false positive: note the concrete reason.
4. Run the relevant tests, lint, and type-check.
5. Commit fixes with conventional commits (e.g. `fix: handle null user in session lookup`) and push to the branch.
6. Reply on each Bugbot comment with "Fixed in <sha>" or the reason it's not an issue.
   - GitHub: `gh api repos/{owner}/{repo}/pulls/<n>/comments/<comment_id>/replies -f body='...'`.
   - GitLab: `glab api projects/:fullpath/merge_requests/<n>/discussions/<discussion_id>/notes -f body='...'`. For fixed findings, also resolve the thread: `glab api -X PUT projects/:fullpath/merge_requests/<n>/discussions/<discussion_id> -F resolved=true`.

## Output

A short table: each finding, verdict (real / false positive), and what was done.
