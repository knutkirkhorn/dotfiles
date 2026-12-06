---
name: sync-with-next-template
description: Sync a Next.js repository's tech stack, tooling, and config with the user's next-template (github.com/knutkirkhorn/next-template), then open a pull request. Use when the user says "sync with next-template", "match my next-template style", "update the tech stack like next-template", "apply the recent next-template changes", or similar.
---

# Sync with next-template

Bring the current repository (the target) in line with [next-template](https://github.com/knutkirkhorn/next-template) without losing what makes the target its own app.

## Locate the template

Use a local clone next to the target (`../next-template`). If it is missing, clone `https://github.com/knutkirkhorn/next-template` to a temporary directory. Run `git pull --ff-only` in it first so you compare against the latest `main`.

## Decide the scope

- If the user names dates or commits (e.g. "recent updates 5.12.2026 & 6.12.2026"), read exactly those: `git log --since=<date> --until=<date+1> --stat --format="=== %h %ad %s" --date=iso`. Dates like `5.12.2026` are day.month.year.
- Otherwise sync to the template's current state: compare every shared file below, and use `git log` in the template to understand why each difference exists.
- Read the full diffs (`git show <sha>`) of the relevant template commits, not just the stats. Commit bodies often explain the intent (e.g. why a package was dropped).

## Steps

1. Make sure the target's working tree is clean. If not, stop and ask. Create a branch from the up-to-date default branch, e.g. `chore/sync-next-template-stack`.
2. Compare the target against the template for these files and port the differences:
   - `package.json`: `packageManager`, `scripts`, and versions of every dependency both repos share. Add or remove tooling packages the template added or removed (e.g. formatter or Tailwind plugins). Keep the target's own dependencies (e.g. `@vercel/analytics`) and `name`. Do not add template UI packages (dropdown menu, tooltip, sonner, ...) the target does not use. Drop `overrides` or other workarounds the template dropped.
   - Lockfile and package manager: if the template switched package manager, delete the old lockfile and generate the new one by installing. Never hand-edit lockfiles.
   - `next.config.ts`, `tsconfig.json`, `eslint.config.mjs`, formatter config (e.g. `prettier.config.ts`), `.gitignore`, `.editorconfig`, `components.json`, `.github/workflows/*.yml`.
   - Config files the template deleted (e.g. `postcss.config.mjs`) or renamed: use `git rm` and `git mv` so history follows.
   - Code patterns the template adopted in shared files, e.g. typing `app/layout.tsx` with `LayoutProps<'/'>`. Change only the signature or pattern, not the target's markup or content.
   - Commands in `README.md` (e.g. `npm run dev` to `bun run dev`). Keep the target's own description and features list.
3. If a shared config file has no target-specific changes, copying the template's file verbatim is fine. Otherwise merge by hand and keep the target's additions.
4. Install dependencies with the template's package manager.
5. Run the same checks as the template's CI workflow, in the same order (e.g. `bun run lint`, `bunx next typegen`, `bun check`, `bun fmt --check`), then `bun run build`.
6. Fix failures caused by the upgrade in the target's own code. Known cases:
   - `lucide-react` 1.x removed brand icons (`Github`, `Linkedin`, `Twitter`, ...). Add the SVG to the target's `components/icons.tsx` (or similar) and use that instead.
   - Renamed ESLint rules, e.g. `unicorn/prevent-abbreviations` became `unicorn/name-replacements`.
   - Formatter differences: run the formatter (e.g. `bun fmt`) to apply its output instead of fixing files by hand, and check that the diff is formatting only.
   - Do not silence new lint rules or type errors with disables unless the template does the same.
7. Rerun all checks until they pass.
8. Commit with a Conventional Commits message, push, and open a PR against the default branch. Use the same specific summary for the commit subject and the PR title (see below).

## PR title

Name the main changes the PR actually makes, not that it syncs with the template. Generic titles like `chore: sync tech stack with next-template` or `chore: update tech stack` are not allowed. Keep it to roughly 72 characters and lead with the most significant changes, e.g.:

- `chore: migrate to Bun, upgrade Next.js 16.4 and ESLint 10, use bun fmt`
- `chore: switch Tailwind to @tailwindcss/turbopack and enable Cache Components`

## PR description

Link the template and list the changes grouped by area. Example:

```markdown
Brings the repo in line with [next-template](https://github.com/knutkirkhorn/next-template) (changes from <dates or "current main">).

## Changes

- **Package manager:** ...
- **Dependencies:** ...
- **Tailwind / Next.js / TS / ESLint / Formatting / CI:** ...

## Repo-specific fixes

- ...

## Verification

`<checks run>` all pass locally.
```

## Output

Report the PR link, a short summary of what was synced, any repo-specific fixes, and anything deliberately not synced (and why), so the user can review those choices.
