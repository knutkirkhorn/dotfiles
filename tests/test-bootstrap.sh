#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/test home" PATH="$tmp/bin:$PATH"
export GIT_CONFIG_GLOBAL="$HOME/.gitconfig" XDG_CONFIG_HOME="$HOME/.config"
unset AGENT_EXTRAS_SOURCE
mkdir -p "$HOME" "$tmp/bin" "$tmp/test repo"
cd "$tmp/test repo"
cp -R "$repo"/{bootstrap.sh,.aliases,.functions,.hushlogin,global.gitignore,.config,.cursor,.agents,scripts} .
cat >.bash_profile <<'EOF'
echo sourced >>"$HOME/log"
EOF
export REAL_GIT
REAL_GIT="$(command -v git)"
cat >"$tmp/bin/git" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = config ]; then exec "$REAL_GIT" "$@"; fi
echo pull >>"$HOME/log"
EOF
cat >"$tmp/bin/launchctl" <<'EOF'
#!/usr/bin/env bash
echo launchctl >>"$HOME/log"
EOF
chmod +x "$tmp/bin/"*
echo custom >"$HOME/.aliases"
echo '# source ~/.bash_profile' >"$HOME/.zshrc"
ln -s missing "$HOME/.functions"
ln -s "$tmp" "$HOME/.hushlogin"
cp -p "$HOME/.zshrc" "$tmp/original"

bash -c 'source bootstrap.sh --dry-run' >"$tmp/plan"
grep -F "Back up $HOME/.aliases" "$tmp/plan"
if command -v zsh >/dev/null; then
	zsh -f -c 'source ./bootstrap.sh --dry-run' >"$tmp/zsh-plan"
	cmp "$tmp/plan" "$tmp/zsh-plan"
fi
if bash bootstrap.sh --typo; then exit 1; fi
[ "$(find "$HOME" -mindepth 1 | wc -l)" -eq 4 ]
cmp "$HOME/.zshrc" "$tmp/original"
[ ! -e .env ]

# A conflict late in the list must leave earlier paths untouched.
mkdir -p "$HOME/Library/LaunchAgents/com.knutkirkhorn.macos-storage-check.plist"
if bash bootstrap.sh </dev/null; then exit 1; fi
[ ! -L "$HOME/.aliases" ]
[ "$(readlink "$HOME/.functions")" = missing ]
rmdir "$HOME/Library/LaunchAgents/com.knutkirkhorn.macos-storage-check.plist"

git config --global core.excludesfile old-file
bash -c 'source bootstrap.sh' </dev/null
backups=("$HOME"/.dotfiles-backup.*)
[ "${#backups[@]}" -eq 1 ]
grep -qx old-file "${backups[0]}/core.excludesfile"
grep -qx custom "${backups[0]}/.aliases"
cmp "${backups[0]}/.zshrc" "$tmp/original"
[ "$(readlink "${backups[0]}/.functions")" = missing ]
[ "$(readlink "${backups[0]}/.hushlogin")" = "$tmp" ]
[ "$HOME/.aliases" -ef .aliases ]
[ "$HOME/.functions" -ef .functions ]
[ "$HOME/.hushlogin" -ef .hushlogin ]
[ "$HOME/.config/ghostty/config" -ef .config/ghostty/config ]
[ "$(git config --global core.excludesfile)" = "$HOME/.gitignore" ]
grep -qx sourced "$HOME/log"

bash -c 'source bootstrap.sh' </dev/null
backups=("$HOME"/.dotfiles-backup.*)
[ "${#backups[@]}" -eq 1 ]
[ "$(grep -c '^    source ~/.bash_profile' "$HOME/.zshrc")" -eq 1 ]
echo 'Bootstrap tests passed'
