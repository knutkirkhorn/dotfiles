#!/usr/bin/env bash
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
unset GIT_CONFIG_GLOBAL
export HOME="$tmp/home" PATH="$tmp/bin:$PATH"
mkdir -p "$tmp/bin" "$tmp/repo" "$HOME/.config/ghostty" "$HOME/.cursor/rules" "$HOME/Library/LaunchAgents"
cd "$tmp/repo"
cp "$repo/doctor" .
printf 'brew "tap/tools/one"\ncask "two"\nmas "App Name", id: 123\n' >Brewfile
# shellcheck disable=SC2016
printf '#!/bin/sh\ncase "$2" in --formula) echo one;; --cask) echo two;; esac\n' >"$tmp/bin/brew"
printf '#!/bin/sh\necho "123 App Name"\n' >"$tmp/bin/mas"
for tool in fnm zsh bun jq launchctl; do
	ln -s /bin/true "$tmp/bin/$tool"
done
chmod +x "$tmp/bin/brew" "$tmp/bin/mas"
mkdir -p .config/ghostty scripts/launchd .agents .cursor/rules
for file in .aliases .functions .bash_profile .hushlogin .config/ghostty/config; do
	touch "$file"
	ln -s "$PWD/$file" "$HOME/$file"
done
touch global.gitignore "$HOME/.extra" scripts/launchd/com.knutkirkhorn.macos-storage-check.plist
ln -s "$PWD/global.gitignore" "$HOME/.gitignore"
ln -s "$PWD"/scripts/launchd/*.plist "$HOME/Library/LaunchAgents/"
echo 'source ~/.bash_profile' >"$HOME/.zshrc"
git config --global core.excludesfile "$HOME/.gitignore"
cp "$repo"/.cursor/rules/*.mdc .cursor/rules/
cp .cursor/rules/*.mdc "$HOME/.cursor/rules/"
bash doctor

rm .aliases
echo changed >"$HOME/.cursor/rules/docker-compose.mdc"
echo 'cask "missing"' >>Brewfile
if bash doctor >"$tmp/report"; then exit 1; fi
grep -F 'Broken symlink: ~/.aliases' "$tmp/report"
grep -F 'Changed ~/.cursor/rules/docker-compose.mdc' "$tmp/report"
grep -F 'Missing cask: missing' "$tmp/report"
[ -L "$HOME/.aliases" ] && grep -qx changed "$HOME/.cursor/rules/docker-compose.mdc"
