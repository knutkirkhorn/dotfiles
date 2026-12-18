#!/usr/bin/env bash

# List GUI apps not installed via Homebrew Cask
#
# Usage:
#   ./macos/check-apps-homebrew.sh
#   ./macos/check-apps-homebrew.sh --strict-mas
#   ./macos/check-apps-homebrew.sh --adoptable
#   ./macos/check-apps-homebrew.sh --renamed
#
# Environment:
#   APPS_HOMEBREW_ALLOWLIST  Override allowlist file path

set -euo pipefail

GREEN='' RED='' YELLOW='' CYAN='' BOLD='' NC=''
if [[ -t 1 && -z "${NO_COLOR:-}" && "${TERM:-}" != dumb ]]; then
	GREEN=$'\033[32m'
	RED=$'\033[31m'
	YELLOW=$'\033[33m'
	CYAN=$'\033[36m'
	BOLD=$'\033[1m'
	NC=$'\033[0m'
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ALLOWLIST_FILE="${APPS_HOMEBREW_ALLOWLIST:-$SCRIPT_DIR/apps-homebrew-allowlist.txt}"
STRICT_MAS=0
ADOPTABLE=0
RENAMED=0

usage() {
	cat <<'EOF'
Usage: check-apps-homebrew.sh [--strict-mas] [--adoptable] [--renamed] [-h|--help]

Compare .app bundles in /Applications and ~/Applications against apps
managed by installed Homebrew casks (via Caskroom).

By default, Mac App Store apps (receipt present) and Apple system apps
(com.apple.*) are treated as managed. Use --strict-mas to also fail on
App Store apps.

Use --adoptable to show possible adoption commands by app name (requires jq).
Check installed signatures and Gatekeeper status. No casks are downloaded or installed.

Use --renamed to show former names of Brewfile formulae and casks
and flag outdated entries (requires jq). Renames do not count as unmanaged apps.

Exit 1 when any unmanaged app remains after allowlisting.
EOF
}

while [[ $# -gt 0 ]]; do
	case "$1" in
	--renamed)
		RENAMED=1
		shift
		;;
	--adoptable)
		ADOPTABLE=1
		shift
		;;
	--strict-mas)
		STRICT_MAS=1
		shift
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		echo "Unknown option: $1" >&2
		usage >&2
		exit 2
		;;
	esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
	echo "This check only runs on macOS" >&2
	exit 1
fi

if ! command -v brew >/dev/null 2>&1; then
	echo "Homebrew (brew) is required" >&2
	exit 1
fi

CASKROOM="$(brew --prefix)/Caskroom"
if [[ ! -d "$CASKROOM" ]]; then
	echo "Homebrew Caskroom not found at $CASKROOM" >&2
	exit 1
fi

echo "${BOLD}Check: applications installed via Homebrew Cask${NC}"

# Collect .app basenames owned by installed casks
managed_file="$(mktemp)"
allowlist_file="$(mktemp)"
installed_file="$(mktemp)"
unmanaged_file="$(mktemp)"
mas_file="$(mktemp)"
apple_file="$(mktemp)"
trap 'rm -f "$managed_file" "$allowlist_file" "$installed_file" "$unmanaged_file" "$mas_file" "$apple_file"' EXIT

find "$CASKROOM" -maxdepth 4 -name "*.app" 2>/dev/null \
	| sed 's|.*/||' \
	| sort -u >"$managed_file"

# Allowlist (optional file)
if [[ -f "$ALLOWLIST_FILE" ]]; then
	grep -v '^[[:space:]]*#' "$ALLOWLIST_FILE" \
		| grep -v '^[[:space:]]*$' \
		| sed 's/[[:space:]]*$//' \
		| sort -u >"$allowlist_file"
else
	: >"$allowlist_file"
fi

# Installed apps (user + system Applications folders)
: >"$installed_file"
for apps_dir in /Applications "$HOME/Applications"; do
	if [[ -d "$apps_dir" ]]; then
		# shellcheck disable=SC2010
		ls "$apps_dir" | grep '\.app$' | sort -u >>"$installed_file" || true
	fi
done
sort -u -o "$installed_file" "$installed_file"

bundle_id_for_app() {
	local app_name="$1"
	local app_path=""
	local plist=""

	if [[ -d "/Applications/$app_name" ]]; then
		app_path="/Applications/$app_name"
	elif [[ -d "$HOME/Applications/$app_name" ]]; then
		app_path="$HOME/Applications/$app_name"
	else
		return 1
	fi

	plist="$app_path/Contents/Info.plist"
	if [[ ! -f "$plist" ]]; then
		return 1
	fi

	defaults read "$plist" CFBundleIdentifier 2>/dev/null || true
}

is_mas_app() {
	local app_name="$1"
	local app_path=""

	if [[ -d "/Applications/$app_name" ]]; then
		app_path="/Applications/$app_name"
	elif [[ -d "$HOME/Applications/$app_name" ]]; then
		app_path="$HOME/Applications/$app_name"
	else
		return 1
	fi

	[[ -f "$app_path/Contents/_MASReceipt/receipt" ]]
}

: >"$unmanaged_file"
: >"$mas_file"
: >"$apple_file"

while IFS= read -r app; do
	[[ -z "$app" ]] && continue

	if grep -Fxq "$app" "$managed_file"; then
		continue
	fi

	if grep -Fxq "$app" "$allowlist_file"; then
		continue
	fi

	bundle_id="$(bundle_id_for_app "$app" || true)"
	if [[ "$bundle_id" == com.apple.* ]]; then
		echo "$app" >>"$apple_file"
		continue
	fi

	if is_mas_app "$app"; then
		echo "$app" >>"$mas_file"
		if [[ "$STRICT_MAS" -eq 0 ]]; then
			continue
		fi
	fi

	echo "$app" >>"$unmanaged_file"
done <"$installed_file"

# Summarize verbose codesign output without buffering thousands of file paths
summarize_signature_failure() {
	awk '
		NR == 1 { reason = $0 }
		/^In subcomponent:/ { nested = 1 }
		/^file added:/ { added++ }
		/^file missing:/ { missing++ }
		/^file modified:/ { modified++ }
		/^file with invalid attached data: Disallowed xattr / { attribute = $8 }
		END {
			if (added || missing || modified) {
				printf "Signed resources differ (%d added, %d missing, %d modified)\n", added, missing, modified
			} else if (reason ~ /resource fork, Finder information, or similar detritus not allowed/) {
				print "Disallowed file metadata" (attribute ? " (" attribute ")" : "")
			} else if (reason ~ /code object is not signed at all/) {
				print (nested ? "Unsigned nested component" : "Unsigned app")
			} else if (reason ~ /a sealed resource is missing or invalid/) {
				print "Missing or invalid signed resource"
			} else {
				print (reason ? reason : "Signature verification failed without diagnostics")
			}
		}
	'
}

show_installed_app_checks() {
	local path="$1" details developer team reason
	details="$(codesign -dv --verbose=2 "$path" 2>&1 || true)"
	developer="$(sed -n 's/^Authority=//p' <<<"$details" | head -n 1)"
	team="$(sed -n 's/^TeamIdentifier=//p' <<<"$details")"

	echo "      Developer   ${developer:-Unknown}"
	echo "      Team ID     ${team:-Unknown}"
	# pipefail preserves the verification status after summarizing the diagnostics
	if reason="$(LC_ALL=C codesign --verify --deep --strict --verbose=1 "$path" 2>&1 | summarize_signature_failure)"; then
		echo "      Signature   ${GREEN}✓ Valid${NC}"
	else
		echo "      Signature   ${RED}✗ ${reason}${NC}"
	fi
	if [[ "$gatekeeper_status" != "assessments enabled" ]]; then
		echo "      Gatekeeper  ${YELLOW}⚠ Disabled or unavailable${NC}"
	elif reason="$(spctl --assess --verbose --type execute "$path" 2>&1)"; then
		echo "      Gatekeeper  ${GREEN}✓ Accepted${NC}"
	else
		echo "      Gatekeeper  ${RED}✗ Rejected or unavailable${NC}"
		echo "                  ${reason%%$'\n'*}"
	fi
}

show_adoption_report() {
	local catalog matched unmatched app path gatekeeper_status
	catalog="$(curl -fsSL https://formulae.brew.sh/api/cask.json | jq -ec --rawfile apps "$unmanaged_file" '
		($apps | split("\n") | map(select(length > 0))) as $names |
		reduce (.[] | select(.disabled != true and .tap == "homebrew/cask") |
			{token, homepage, url, sha256} as $cask |
			.artifacts[] | select(.app?) |
			((.app[1].target // .app[0]) | split("/") | last) as $name |
			select($names | index($name)) | {name: $name, cask: $cask}
		) as $entry ({}; .[$entry.name] += [$entry.cask]) |
		{matches: ., unmatched: ($names - keys)}
	')"

	matched="$(jq '.matches | length' <<<"$catalog")"
	unmatched="$(jq '.unmatched | length' <<<"$catalog")"
	if [[ "$matched" -gt 0 ]]; then
		gatekeeper_status="$(spctl --status 2>/dev/null || true)"
		echo
		echo "  ${BOLD}${GREEN}Possible matches ($matched)${NC}"
		echo "  Matched by filename only. Signature and Gatekeeper checks apply to installed apps."
		while IFS= read -r app; do
			path="/Applications/$app"
			[[ -d "$path" ]] || path="$HOME/Applications/$app"
			echo
			echo "    ${BOLD}$path${NC}"
			show_installed_app_checks "$path"
			jq -r --arg app "$app" --arg green "$GREEN" --arg yellow "$YELLOW" \
				--arg cyan "$CYAN" --arg reset "$NC" '
				def host: ((. // "") | split("/")[2] // "Unknown");
				.matches[$app][] |
				"",
				"      Official    \($green)✓ homebrew/cask/\(.token)\($reset)",
				"      Homepage    \(.homepage | host)",
				"      Download    \(.url | host)",
				"      SHA-256     " + (if (.sha256 // "" | test("^[0-9a-fA-F]{64}$"))
					then "\($green)✓ Listed in catalog\($reset)"
					else "\($yellow)⚠ No checksum listed\($reset)" end),
				"      Publisher   \($yellow)⚠ Match unverified\($reset)",
				"      \($cyan)brew install --cask --adopt \(("homebrew/cask/" + .token) | @sh)\($reset)"
			' <<<"$catalog"
		done < <(jq -r '.matches | keys[]' <<<"$catalog")
	fi
	if [[ "$unmatched" -gt 0 ]]; then
		echo
		echo "  ${BOLD}${YELLOW}No matching cask ($unmatched)${NC}"
		jq -r '.unmatched[] | "    \(.)"' <<<"$catalog"
	fi
}

show_renamed_packages() {
	local kind="$1" names name
	local -a packages=()
	names="$(brew bundle list "--$kind" --file="$SCRIPT_DIR/../Brewfile")"
	while IFS= read -r name; do
		[[ -n "$name" ]] && packages+=("$name")
	done <<<"$names"

	echo
	echo "  ${BOLD}Brewfile $kind names${NC}"
	if [[ ${#packages[@]} -eq 0 ]]; then
		echo "    No $kind entries in Brewfile"
		return
	fi

	brew info "--$kind" --json=v2 "${packages[@]}" | jq -r --arg names "$names" --arg kind "$kind" \
		--arg ok "${GREEN}✓${NC}" --arg warn "${YELLOW}⚠${NC}" '
		($names | split("\n") | map(split("/") | last)) as $listed |
		($listed | length) as $total |
		(if $kind == "formula" then [.formulae[] | {current: .name, former: .oldnames}]
		 else [.casks[] | {current: .token, former: .old_tokens}] end) as $packages |
		[$packages[] | .current as $current | .former[]? | {old: ., current: $current}] as $renames |
		([$renames[].old] - [$packages[].current]) as $former |
		[$listed[] as $name | select($former | index($name)) | $name] as $outdated |
		($outdated | length) as $count |
		"    \(if $count == 0 then $ok else $warn end) \($total - $count)/\($total) \($kind) names are current",
		($renames[] | .current as $current | .old as $old |
			if $outdated | index($old) then "    \($warn) \($old) → \($current) (update Brewfile)"
			elif $listed | index($current) then "    \($ok) \($old) → \($current)"
			else empty end),
		"    \($count) \(if $count == 1 then "rename" else "renames" end) required"
	'
}

managed_count="$(wc -l <"$managed_file" | tr -d ' ')"
installed_count="$(wc -l <"$installed_file" | tr -d ' ')"
unmanaged_count="$(wc -l <"$unmanaged_file" | tr -d ' ')"
mas_count="$(wc -l <"$mas_file" | tr -d ' ')"
apple_count="$(wc -l <"$apple_file" | tr -d ' ')"
allowlist_count="$(wc -l <"$allowlist_file" | tr -d ' ')"

echo "  Scanned $installed_count app(s) in /Applications and ~/Applications"
echo "  Homebrew Cask manages $managed_count app bundle(s)"
echo "  Allowlisted: $allowlist_count"

if [[ "$apple_count" -gt 0 ]]; then
	echo "  ${YELLOW}Skipped $apple_count Apple system app(s) (com.apple.*)${NC}"
fi

if [[ "$mas_count" -gt 0 ]]; then
	if [[ "$STRICT_MAS" -eq 0 ]]; then
		echo "  ${YELLOW}Accepted $mas_count Mac App Store app(s) (use --strict-mas to fail these)${NC}"
		if [[ "$ADOPTABLE" -eq 0 ]]; then
			while IFS= read -r app; do
				[[ -n "$app" ]] && echo "    - $app"
			done <"$mas_file"
		fi
	else
		echo "  ${YELLOW}Mac App Store app(s) counted as unmanaged (--strict-mas)${NC}"
	fi
fi

PASS=$((installed_count - unmanaged_count))
FAIL=$unmanaged_count

if [[ "$unmanaged_count" -eq 0 ]]; then
	echo "  ${GREEN}PASS${NC}: all non-allowlisted apps are Homebrew Cask or App Store managed"
elif [[ "$ADOPTABLE" -eq 1 ]]; then
	show_adoption_report
else
	echo "  ${RED}FAIL${NC}: $unmanaged_count app(s) installed outside Homebrew Cask:"
	while IFS= read -r app; do
		[[ -n "$app" ]] && echo "    - $app"
	done <"$unmanaged_file"
fi

if [[ "$RENAMED" -eq 1 ]]; then
	show_renamed_packages formula
	show_renamed_packages cask
fi

echo ""
echo "Results: ${GREEN}$PASS passed${NC}, ${RED}$FAIL failed${NC}"

if [[ "$FAIL" -gt 0 ]]; then
	exit 1
fi
