# dotfiles

> My personal dotfiles

## Install

Run this command when installing or refreshing the dotfiles

```sh
source bootstrap.sh
```

### Codex and Claude Code instructions

From the repository root on Windows or macOS, run this with [Bun](https://bun.sh)
to refresh agent instructions without running the full bootstrap:

```sh
bun run agents:generate
```

Both bootstrap scripts also run the generator when Bun is available.
The generator writes the same global rules to these files:

- Codex always gets `~/.codex/AGENTS.md` (respects `CODEX_HOME`).
- When `claude` is on `PATH`, Claude Code also gets `~/.claude/CLAUDE.md`
  (respects `CLAUDE_CONFIG_DIR`).

The generator tracks the last rules in `.dotfiles-agents` and `.dotfiles-claude`
respectively, alongside each file. You can keep separate personal instructions
above or below the generated rules. Start a new session to pick up changes.

Edit the source files in [`.cursor/rules/`](.cursor/rules/). The generator strips
frontmatter and turns conditional rules into instructions scoped by `globs` or
`description`. All `.mdc` files there are global except `dotfiles.mdc`, which
the repository's [AGENTS.md](AGENTS.md) references directly. [CLAUDE.md](CLAUDE.md) imports
that file to share the repository workflow.

### External Cursor and agent configuration

Files that should stay outside this repository live in a separate directory
(for example another repository). `bootstrap.sh` symlinks
`~/.config/dotfiles/agent-extras` to that directory. It mirrors Cursor and agent
home directories:

```text
~/.config/dotfiles/agent-extras/
├── .cursor/
│   ├── rules/
│   ├── skills/
│   └── hooks.json
└── .agents/
    └── skills/
```

Running `source bootstrap.sh` copies these files into `~/.cursor` and
`~/.agents` after the repository-managed files. External files therefore
override files with the same relative path. The destination files are regular
copies, not symlinks.

Set the source directory in `.env`:

```sh
AGENT_EXTRAS_SOURCE="/path/to/private-config"
```

Only this line is read from `.env`, so other variables in it are not exported
into your shell. A leading `~` is expanded, but other shell variables are not.

If `AGENT_EXTRAS_SOURCE` is not set and the symlink does not exist yet,
`bootstrap.sh` asks for the path and saves the answer to `.env`. Leave it empty
to skip. An existing symlink is kept as is when no source is set.

To use another source directory for one run:

```sh
AGENT_EXTRAS_SOURCE=/path/to/private-config source bootstrap.sh
```

### npm

Scripts live under [`npm/`](npm/).

Run [`npm/npm.sh`](npm/npm.sh) to install global npm CLIs.

```sh
./npm/npm.sh
```

[`npm/npm-security-hardening.sh`](npm/npm-security-hardening.sh) sets minimum release age for npm, pnpm, Yarn, and Bun (supply-chain hardening).

```sh
./npm/npm-security-hardening.sh
```

### macOS

Run this script to install some apps for macOS.

```sh
./macos.sh
```

Touch ID for `sudo`: the PAM snippet lives in [`macos/pam.d/sudo_local`](macos/pam.d/sudo_local). Install or refresh it on a Mac with:

```sh
./macos/sync-sudo-touchid.sh
```

This copies that file to `/etc/pam.d/sudo_local` (requires `sudo`). Your OS `/etc/pam.d/sudo` must include `sudo_local` (current macOS does by default).

Check that GUI apps are Homebrew Cask-managed (allowlist: [`macos/apps-homebrew-allowlist.txt`](macos/apps-homebrew-allowlist.txt)):

```sh
./macos/check-apps-homebrew.sh
```

Use `--renamed` to show former names of formulae and casks in the repository’s [Brewfile](Brewfile) and flag entries that still use an old name (requires `jq`). This report does not affect the app counts.

Use `--adoptable` to fetch the Homebrew cask catalog and print suggested adoption commands alongside unmatched apps (requires `jq`). Matches use bundle names only. The report checks the installed app’s signature and Gatekeeper status and shows its developer and Team ID. Signature failures identify unsigned apps or nested components, disallowed metadata, and counts of added, missing or modified files when available.

Download hosts and checksum availability come from the catalog. No app is downloaded, so the publisher match remains unverified. Do not rely on `--adopt` to verify publisher identity.

### Windows

Windows setup scripts live under [`windows/`](windows/). Run [`windows/windows.ps1`](windows/windows.ps1) in PowerShell to install GUI and CLI apps via `winget` (run from the repo root, or adjust the path).

```powershell
.\windows\windows.ps1
```

Run [`windows/bootstrap.ps1`](windows/bootstrap.ps1) to sync repository-managed Cursor and agent files into your home directory.

```powershell
.\windows\bootstrap.ps1
```

## ClickUp weekly meeting sync

`scripts/sync-clickup-weekly-meetings.ts` is the single weekly ClickUp entry
point. It creates or updates time entries for the configured recurring meetings
in the current week (including later weekdays). Re-running it is safe: matching
entries stay unchanged, and only missing or outdated ones are created or updated.

### Required env vars

Set these in `.env`:

```sh
CLICKUP_API_KEY=...
```

Optional:

```sh
CLICKUP_TEAM_ID=...
```

### Meeting config

Configure meetings in
[`scripts/clickup-weekly-meetings.json`](scripts/clickup-weekly-meetings.json):

```json
{
	"dutyCalendar": {
		"url": "https://calendar.url.localhost/duty-day-off.ics",
		"taskIdentifier": "DAY-OFF-TASK-ID",
		"durationMinutes": 450
	},
	"meetings": [
		{
			"name": "Weekly planning",
			"taskIdentifier": "TASKID-1234",
			"weekday": "monday",
			"durationMinutes": 60
		}
	]
}
```

Add one entry for each weekly meeting. Meetings mapped to the same task and
weekday are combined into one time entry. Times are stored at noon in the Mac's
local timezone because only the day and duration are relevant.

The script leaves time-entry descriptions empty and finds existing entries by
their ClickUp task and scheduled weekday. Removing a meeting from the mapping
does not delete an existing entry.

The optional `dutyCalendar` object configures the HTTPS subscription URL and
the ClickUp task and duration used for day-off entries. When the calendar
contains an event named `Day off due to duty last weekend` for Friday in the
current local week, the script replaces configured Friday meetings with that
day-off entry. Calendar request failures stop the sync so Friday entries are
not added when the duty status is unknown.

### Run manually

Preview changes:

```sh
bun run clickup:meetings --dry-run
```

Preview the week containing a specific date:

```sh
bun run clickup:meetings --dry-run --date 2026-09-14
```

`--date` accepts a local date in `YYYY-MM-DD` format and can only be used with
`--dry-run`. If the duty calendar has a Friday day-off event in the selected
week, the preview prints the event name and exact date.

Apply / resync:

```sh
bun run clickup:meetings
```

Use a different mapping file:

```sh
bun run clickup:meetings --dry-run --config path/to/meetings.json
```

### Automation

A launchd job runs the sync every Monday at 09:05 (and on load). The plist is
[`scripts/launchd/com.knutkirkhorn.clickup-weekly-meetings.plist`](scripts/launchd/com.knutkirkhorn.clickup-weekly-meetings.plist)
and is symlinked to `~/Library/LaunchAgents` by `bootstrap.sh` (currently
disabled there; add the label back to the launchd loop to re-enable). Logs go to
`/tmp/clickup-weekly-meetings.out.log` and `/tmp/clickup-weekly-meetings.err.log`.
Each log line is prefixed with a local timestamp.

## Weekly Homebrew updates

Run `source bootstrap.sh` on macOS to install or reload the [launchd job](scripts/launchd/com.knutkirkhorn.brew-update.plist).
Every Monday at 09:00 local time, [`brew-update.sh`](brew-update.sh) updates Homebrew, upgrades packages, and runs cleanup.
The job expects the checkout at `/Users/knutkirkhorn/dev/dotfiles` and logs output to `/tmp/brew-update.out.log` and errors to `/tmp/brew-update.err.log`.

## macOS storage alert

`scripts/check-macos-storage.sh` checks available storage on `/` and shows an alert when less than 30% is available.

The launchd job is stored in [`scripts/launchd/com.knutkirkhorn.macos-storage-check.plist`](scripts/launchd/com.knutkirkhorn.macos-storage-check.plist), runs every Monday at 10:00, and is symlinked to `~/Library/LaunchAgents` by `bootstrap.sh`.

Override the defaults when running manually:

```sh
MACOS_STORAGE_ALERT_THRESHOLD_PERCENT=25 MACOS_STORAGE_ALERT_VOLUME=/ bash scripts/check-macos-storage.sh
```

## Automation runner for protected data

macOS blocks launchd jobs from reading other apps' data (for example the
Firefox profile in `~/Library/Application Support/Firefox`) with
`EPERM: operation not permitted` unless the binary has Full Disk Access. The
grant is tied to the binary's real path and code signature, so it is silently
lost when the binary changes:

- Homebrew installs each version under a new path (`/opt/homebrew/Cellar/bun/<version>/bin/bun`), so `brew upgrade` drops the grant.
- Electron in `node_modules` is ad-hoc signed, so every reinstall looks like a new app.

[`scripts/automation-runner.c`](scripts/automation-runner.c) is a tiny launcher
that starts a command as a child process and waits for it. macOS attributes the
child to the launcher, so granting Full Disk Access to the launcher once covers
any version of `bun`, Electron, or whatever it runs.

### Set up

Build it to a stable path outside the repo, and do not rebuild it afterwards
(rebuilding changes its signature and drops the grant):

```sh
mkdir -p ~/.local/bin
clang -O2 -o ~/.local/bin/automation-runner scripts/automation-runner.c
```

Then add `~/.local/bin/automation-runner` under System Settings > Privacy &
Security > Full Disk Access (use `Cmd+Shift+G` in the file picker to type the
path).

Anything run through the launcher gets Full Disk Access, so keep it in a
directory only you can write to.

### Use it in a launchd job

Put the launcher first in `ProgramArguments`, followed by the existing command:

```xml
<key>ProgramArguments</key>
<array>
	<string>/Users/knutkirkhorn/.local/bin/automation-runner</string>
	<string>/opt/homebrew/bin/bun</string>
	<string>/Users/knutkirkhorn/dev/personal/visma-duty-auto-syncer/src/index.ts</string>
	<string>sync</string>
</array>
```

The command must be an absolute path; the launcher does not search `PATH`. Its
exit code is passed through, or `127` if the command could not be started.

Reload the job and run it once to check access:

```sh
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/<label>.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/<label>.plist
launchctl kickstart gui/$(id -u)/<label>
```

## Stale npm packages

The `stale-packages` shell function (from [`.functions`](.functions)) runs
[`scripts/stale-packages.ts`](scripts/stale-packages.ts). It lists the
dependencies and devDependencies in a `package.json` sorted by when their latest
version was published, oldest first, to help spot unmaintained packages.

For each package it looks up the npm registry and prints a table with the latest
version, its publish date, the years since that publish, and the deprecation
message if the latest version is deprecated. Dependencies that do not come from
the registry (`workspace:`, `file:`, `link:`, git, GitHub and URL specs) are
skipped. Packages that cannot be fetched are listed with an error.

Check `package.json` in the current directory:

```sh
stale-packages
```

Check another `package.json`:

```sh
stale-packages path/to/package.json
```

## Teams Norwegian holiday Out of Office

`scripts/teams-norwegian-holidays-ics-generator.ts` finds Norwegian public holidays with `date-holidays` and writes an `.ics` calendar file with all-day out-of-office events.

Create an `.ics` file for Teams/Outlook import, for example for next year. It writes `norwegian-holidays-2027.ics` by default, and the year defaults to the current year:

```sh
bun run teams:out-of-office 2027
```

Write to a custom path with `--ics <path>`, or only preview the events with `--dry-run`:

```sh
bun run teams:out-of-office 2027 --ics path/to/holidays.ics
bun run teams:out-of-office 2027 --dry-run
```

Import it by dragging and dropping the `.ics` file into Teams, then select the regular calendar to import it into your calendar. The `.ics` file includes Outlook-specific `X-MICROSOFT-CDO-BUSYSTATUS:OOF`, but the final "show as" value depends on how Teams/Outlook imports the file.

## Inspiration and thanks

- [Mathias Bynens](https://github.com/mathiasbynens/dotfiles)
- [Zach Holman](https://github.com/holman/dotfiles)
- [Paul Irish](https://github.com/paulirish/dotfiles)
- [Kent C. Dodds](https://github.com/kentcdodds/dotfiles)

## Related

- My [Windows aliases](https://github.com/knutkirkhorn/windows-aliases)
