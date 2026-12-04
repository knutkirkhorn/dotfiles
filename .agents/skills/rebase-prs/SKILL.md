---
name: rebase-prs
description: Rebase open GitHub pull requests or GitLab merge requests in the current repository onto their target branch, resolve merge conflicts, and force-push. Use when the user says "rebase my PRs", "rebase open MRs", "fix merge conflicts in open PRs", "rebase PR 45", or similar.
---

# Rebase PRs

The user may give PR/MR numbers or URLs (e.g. "rebase PR 45 and 46"). If none are given, use all open PRs/MRs in the repository authored by the current user. Ask before touching PRs/MRs authored by others.

## Detect the host

Check `git remote get-url origin` (or the URL the user gave):

- `github.com` (or a GitHub Enterprise host) → use `gh`.
- `gitlab.com` or a self-hosted GitLab → use `glab`.

## Steps

1. Make sure the working tree is clean (`git status --porcelain`). If not, stop and ask; never stash or discard the user's changes without asking.
2. Remember the current branch so you can return to it at the end, then `git fetch origin --prune`.
3. List the open PRs/MRs with their source branch, target branch, draft state, and whether they have conflicts:
   - GitHub: `gh pr list --author @me --state open --json number,title,headRefName,baseRefName,isDraft,mergeable,isCrossRepository`.
   - GitLab: `glab mr list --author=@me` and `glab api "projects/:fullpath/merge_requests?state=opened&author_username=<username>" --paginate` (fields `iid`, `source_branch`, `target_branch`, `draft`, `has_conflicts`, `detailed_merge_status`). Get the username with `glab api user`.
4. Skip PRs/MRs from forks (GitHub `isCrossRepository`, GitLab `source_project_id` differs from `target_project_id`) unless the user asks, and say they were skipped.
5. For each PR/MR, oldest first so stacked branches are rebased bottom-up:
   1. Check out the branch: `gh pr checkout <n>` or `glab mr checkout <n>`, then `git pull --ff-only`. If the local branch has unpushed commits (`git log origin/<source_branch>..HEAD`), ask before continuing.
   2. Skip it if it is already up to date: `git merge-base --is-ancestor origin/<target_branch> HEAD`.
   3. Rebase: `git rebase origin/<target_branch>`. If the target is another open PR/MR branch, rebase onto that branch after it was updated.
   4. Resolve each conflict:
      - Read both sides and the commits that introduced them (`git log -p origin/<target_branch> -- <file>`) to understand the intent of each change.
      - Keep both intents when possible; prefer the target branch for code that was moved or refactored there and reapply the PR's change on top.
      - For lockfiles (`package-lock.json`, `bun.lock`, `pnpm-lock.yaml`, `yarn.lock`), take the target version and regenerate it with the project's package manager.
      - `git add` the resolved files and `git rebase --continue`.
      - If a conflict is ambiguous or the intent is unclear, `git rebase --abort`, skip the PR/MR, and report why.
   5. Run the relevant tests, lint, and type-check. Fix failures caused by the rebase; if a fix is more than a small adjustment, abort with `git reset --hard origin/<source_branch>` and report it instead.
   6. Push with `git push --force-with-lease origin HEAD:<source_branch>`. Never use plain `--force`.
6. Return to the original branch.

## Output

A short table: each PR/MR, status (rebased / already up to date / skipped / failed), conflicts resolved and how, and checks run.
