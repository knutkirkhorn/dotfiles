#!/usr/bin/env bash
# Run in Bash even when bootstrap.sh is sourced from Zsh.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
preview=false
if [ "${1:-}" = "--dry-run" ]; then preview=true; fi
backup_dir=""

fail() {
	echo "Conflict: $*" >&2
	exit 1
}

prepare_backup() {
	if [ -z "$backup_dir" ]; then
		backup_dir="$(mktemp -d "$HOME/.dotfiles-backup.XXXXXXXX")"
		echo "Backups: $backup_dir"
	fi
}

backup() {
	local file="$1" target
	echo "Back up $file"
	if $preview; then return; fi
	prepare_backup
	target="$backup_dir/${file#"$HOME/"}"
	mkdir -p "$(dirname "$target")"
	if [ -L "$file" ]; then
		# Preserve even a broken link without touching its target.
		mv "$file" "$target"
	else
		cp -p "$file" "$target"
	fi
}

plist=com.knutkirkhorn.macos-storage-check.plist
links=(.aliases .functions .bash_profile .gitignore .config/ghostty/config .hushlogin "Library/LaunchAgents/$plist")
source_for() {
	case "$1" in
		.gitignore) echo "$repo/global.gitignore" ;;
		Library/*) echo "$repo/scripts/launchd/$plist" ;;
		*) echo "$repo/$1" ;;
	esac
}

for dir in .config .config/ghostty Library Library/LaunchAgents; do
	if [ -L "$HOME/$dir" ] || { [ -e "$HOME/$dir" ] && [ ! -d "$HOME/$dir" ]; }; then
		fail "expected a directory at $HOME/$dir"
	fi
done
for relative in "${links[@]}"; do
	dest="$HOME/$relative"
	[ -f "$(source_for "$relative")" ] || fail "missing source for $relative"
	if [ -e "$dest" ] && [ ! -L "$dest" ] && [ ! -f "$dest" ]; then
		fail "refusing to replace $dest"
	fi
done
for file in "$HOME/.zshrc" "$HOME/.extra"; do
	if [ -L "$file" ] || { [ -e "$file" ] && [ ! -f "$file" ]; }; then
		fail "expected a regular file at $file"
	fi
done

if [ -L "$HOME/.agents" ] && [ "$(readlink "$HOME/.agents")" != "$repo/.agents" ]; then
	fail "refusing to replace the .agents symlink"
fi
if [ -L "$HOME/.cursor" ] || [ -L "$HOME/.cursor/rules" ]; then
	fail "refusing to copy into a linked Cursor directory"
fi

for relative in "${links[@]}"; do
	dest="$HOME/$relative"
	src="$(source_for "$relative")"
	if [ -L "$dest" ] && [ "$dest" -ef "$src" ]; then continue; fi
	if [ -e "$dest" ] || [ -L "$dest" ]; then backup "$dest"; fi
	echo "Link $dest -> $src"
	if ! $preview; then
		mkdir -p "$(dirname "$dest")"
		ln -sfn "$src" "$dest"
	fi
done

zshrc="$HOME/.zshrc"
if ! grep -Eq '^[[:space:]]*source[[:space:]]+~/\.bash_profile([[:space:]]|$)' "$zshrc" 2>/dev/null; then
	if [ -f "$zshrc" ]; then backup "$zshrc"; fi
	echo "Add profile import to $zshrc"
	if ! $preview; then
		cat >>"$zshrc" <<'EOF'

# Include bash_profile
if [ -f ~/.bash_profile ]; then
    source ~/.bash_profile
fi
EOF
	fi
fi
if [ ! -e "$HOME/.extra" ]; then
	echo "Create $HOME/.extra"
	if ! $preview; then touch "$HOME/.extra"; fi
fi
if [ "$(git config --global --path core.excludesfile || true)" != "$HOME/.gitignore" ]; then
	echo "Set global core.excludesfile to $HOME/.gitignore"
	if ! $preview; then
		if previous="$(git config --global --get core.excludesfile)"; then
			prepare_backup
			printf '%s\n' "$previous" >"$backup_dir/core.excludesfile"
		fi
		git config --global core.excludesfile "$HOME/.gitignore"
	fi
fi
