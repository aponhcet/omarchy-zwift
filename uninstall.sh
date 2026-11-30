#!/bin/bash

# Remove Zwift installed by install.sh.
# Wine, winetricks, and cabextract stay. Rides stay unless you say otherwise.
# This does not change which GPU Hyprland uses.

set -euo pipefail

repo="https://github.com/aponhcet/omarchy-zwift.git"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ ! -f ${root}/install.sh ]]; then
	dest="${XDG_CACHE_HOME:-$HOME/.cache}/omarchy-zwift/src"
	rm -rf "$dest"
	git clone --depth 1 "$repo" "$dest"
	exec "$dest/uninstall.sh" "$@"
fi

bin_dir="${HOME}/.local/bin"
data="${XDG_DATA_HOME:-${HOME}/.local/share}"
prefix="${data}/zwift-wine"
game="${data}/zwift"
cache="${XDG_CACHE_HOME:-${HOME}/.cache}/omarchy-zwift"
bootstrap_cache="${XDG_CACHE_HOME:-${HOME}/.cache}/zwift"
rides="${HOME}/Documents/Zwift"
hypr_config="${HOME}/.config/hypr/hyprland.lua"
rule="${HOME}/.config/hypr/apps/zwift.lua"
desktop="${data}/applications/zwift.desktop"
omarchy_link="/usr/share/omarchy/bin/omarchy-install-gaming-zwift"

log() {
	printf '%s\n' "$*"
}

die() {
	printf '%s\n' "$*" >&2
	exit 1
}

if [[ "$(id -u)" -eq 0 ]]; then
	die "Run this as your user. It asks for your password when a package needs root."
fi

if [[ ! -t 0 || ! -t 1 ]]; then
	die "Run this in a terminal so it can ask before deleting anything."
fi

confirm() {
	local prompt="$1"
	local default="${2:-true}"
	if command -v gum >/dev/null 2>&1; then
		gum confirm --default="$default" "$prompt"
		return
	fi
	local hint="[y/N]"
	[[ $default == true ]] && hint="[Y/n]"
	local answer
	printf '%s %s ' "$prompt" "$hint"
	read -r answer
	case "$answer" in
		y|Y|yes|YES) return 0 ;;
		n|N|no|NO) return 1 ;;
		"") [[ $default == true ]] ;;
		*) return 1 ;;
	esac
}

if pgrep -u "$(id -u)" -f 'ZwiftApp\.exe' >/dev/null 2>&1; then
	die "Quit Zwift first, then run the uninstall again."
fi

cat <<EOF
This removes the Zwift game files, its Wine prefix, the launchers, the menu
entry, and the Hyprland window rule. It removes zwift-bootstrap when that
package is installed.

Wine stays installed. Rides and settings in ${rides} are a separate question.

EOF

confirm "Remove Zwift from this machine?" true || {
	log "Uninstall cancelled."
	exit 0
}

remove_rides=0
if [[ -d $rides ]]; then
	if confirm "Also delete rides and settings in Documents/Zwift?" false; then
		remove_rides=1
	fi
fi

remove_path() {
	local path="$1"
	if [[ -e $path || -L $path ]]; then
		rm -rf "$path"
		log "Removed ${path}."
	fi
}

if [[ -d $prefix ]] && command -v wineserver >/dev/null 2>&1; then
	WINEPREFIX="$prefix" wineserver -k || true
fi

remove_path "$game"
remove_path "$prefix"
remove_path "$cache"
remove_path "$bootstrap_cache"
remove_path "${bin_dir}/zwift-start"
remove_path "${bin_dir}/zwift-show"
remove_path "${bin_dir}/zwift-bootstrap"
remove_path "${bin_dir}/zwift-bootstrap-ble"
remove_path "${bin_dir}/omarchy-install-gaming-zwift"
remove_path "$desktop"
remove_path "$rule"
rmdir "${HOME}/.config/hypr/apps" 2>/dev/null || true
update-desktop-database "${data}/applications" 2>/dev/null || true

if [[ -f $hypr_config ]]; then
	python3 - "$hypr_config" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
lines = path.read_text().splitlines(keepends=True)
out = []
i = 0
while i < len(lines):
    line = lines[i]
    if line.startswith("-- BEGIN omarchy-zwift"):
        while i < len(lines) and not lines[i].startswith("-- END omarchy-zwift"):
            i += 1
        i += 1
        continue
    if "o.window" in line and "zwiftapp" in line:
        while out and out[-1].strip() == "":
            out.pop()
        comments = []
        while out and out[-1].lstrip().startswith("--"):
            comments.append(out.pop())
        comments.reverse()
        if not any("Zwift" in item or "zwift" in item for item in comments):
            out.extend(comments)
        depth = 0
        started = False
        while i < len(lines):
            depth += lines[i].count("{") - lines[i].count("}")
            started = True
            i += 1
            if started and depth <= 0:
                break
        continue
    out.append(line)
    i += 1
text = "".join(out)
while "\n\n\n" in text:
    text = text.replace("\n\n\n", "\n\n")
if text and not text.endswith("\n"):
    text += "\n"
path.write_text(text)
PY
	if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && command -v hyprctl >/dev/null 2>&1; then
		hyprctl reload
		hyprctl configerrors
	fi
	log "Removed the Zwift window rule from Hyprland."
fi

if [[ -L $omarchy_link ]]; then
	log "Removing the local omarchy install command needs your password."
	sudo rm -f "$omarchy_link"
	log "Removed ${omarchy_link}."
fi

if command -v omarchy-pkg-drop >/dev/null 2>&1 && pacman -Qq zwift-bootstrap-bin >/dev/null 2>&1; then
	log "Removing zwift-bootstrap-bin."
	omarchy-pkg-drop zwift-bootstrap-bin
fi

if [[ $remove_rides -eq 1 ]]; then
	remove_path "$rides"
else
	log "Kept rides and settings in ${rides}."
fi

log "Zwift is uninstalled. Wine is still installed."
