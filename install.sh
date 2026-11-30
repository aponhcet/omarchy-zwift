#!/bin/bash

# Install Zwift on Omarchy.
# Unofficial. Zwift publishes no Linux build. This installs the Windows
# client from Zwift's CDN with zwift-bootstrap, then runs it under Wine.
# It does not change which GPU Hyprland uses.

set -euo pipefail

repo="https://github.com/aponhcet/omarchy-zwift.git"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ ! -f ${root}/share/zwift-start ]]; then
	dest="${XDG_CACHE_HOME:-$HOME/.cache}/omarchy-zwift/src"
	rm -rf "$dest"
	git clone --depth 1 "$repo" "$dest"
	exec "$dest/install.sh" "$@"
fi

if [[ ${1:-} == --uninstall ]]; then
	exec "${root}/uninstall.sh"
fi

bin_dir="${HOME}/.local/bin"
data="${XDG_DATA_HOME:-${HOME}/.local/share}"
prefix="${data}/zwift-wine"
game="${data}/zwift"
cache="${XDG_CACHE_HOME:-${HOME}/.cache}/omarchy-zwift"
hypr_config="${HOME}/.config/hypr/hyprland.lua"
rule="${HOME}/.config/hypr/apps/zwift.lua"

dxvk_version=3.1.1
dxvk_url="https://github.com/doitsujin/dxvk/releases/download/v${dxvk_version}/dxvk-${dxvk_version}.tar.gz"
dxvk_sha=40565b4a724aadc4433fa4e010b4b23916d9b1f1baeee64e17186db94f54e608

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

command -v omarchy-pkg-add >/dev/null 2>&1 || die "This installer is for Omarchy."
command -v omarchy-pkg-aur-add >/dev/null 2>&1 || die "omarchy-pkg-aur-add is missing."

zwift_running() {
	pgrep -u "$(id -u)" -f 'ZwiftApp\.exe' >/dev/null 2>&1
}

fetch() {
	local url="$1" dest="$2" sha="$3"
	mkdir -p "$(dirname "$dest")"
	if [[ -f $dest ]] && printf '%s  %s\n' "$sha" "$dest" | sha256sum -c - >/dev/null 2>&1; then
		return 0
	fi
	curl -fL --retry 3 -o "${dest}.partial" "$url"
	printf '%s  %s\n' "$sha" "${dest}.partial" | sha256sum -c -
	mv "${dest}.partial" "$dest"
}

install_packages() {
	log "Installing wine-staging, winetricks, and cabextract if they are missing."
	omarchy-pkg-add wine-staging winetricks cabextract
	log "Installing zwift-bootstrap from the AUR if it is missing."
	omarchy-pkg-aur-add zwift-bootstrap-bin
	command -v zwift-bootstrap >/dev/null 2>&1 || die "zwift-bootstrap is not on PATH after install."
}

install_launcher() {
	mkdir -p "$bin_dir" "${data}/applications"
	install -m 755 "${root}/share/zwift-start" "${bin_dir}/zwift-start"
	install -m 755 "${root}/share/zwift-show" "${bin_dir}/zwift-show"
	sed "s|@BIN@|${bin_dir}/zwift-start|" "${root}/share/zwift.desktop" \
		>"${data}/applications/zwift.desktop"
	update-desktop-database "${data}/applications" 2>/dev/null || true
	log "Launcher and desktop entry are installed."
}

install_window_rule() {
	[[ -f $hypr_config ]] || {
		log "No Hyprland config at ${hypr_config}. Skipping the window rule."
		return 0
	}
	mkdir -p "$(dirname "$rule")"
	install -m 644 "${root}/share/zwift.lua" "$rule"
	if grep -Eq 'zwiftapp|hypr\.apps\.zwift' "$hypr_config"; then
		log "Hyprland already loads a Zwift window rule."
		return 0
	fi
	cat >>"$hypr_config" <<'EOF'

-- BEGIN omarchy-zwift
-- Zwift window rule. The file is ~/.config/hypr/apps/zwift.lua.
require("hypr.apps.zwift")
-- END omarchy-zwift
EOF
	if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && command -v hyprctl >/dev/null 2>&1; then
		hyprctl reload
		hyprctl configerrors
	fi
	log "Added the Zwift window rule."
}

wine_env() {
	export WINEPREFIX="$prefix"
	export WINEDEBUG="${WINEDEBUG:--all}"
	export DISPLAY="${DISPLAY:-:0}"
	unset WAYLAND_DISPLAY
}

setup_prefix() {
	if zwift_running; then
		log "Zwift is running. Leaving the Wine prefix alone."
		return 0
	fi
	wine_env
	if [[ ! -d $prefix ]]; then
		log "Creating the Wine prefix."
		wineboot -i
	fi
	wine reg add 'HKCU\Software\Wine' /v Version /t REG_SZ /d win10 /f >/dev/null
	wine reg add 'HKCU\Software\Wine\Drivers' /v Graphics /t REG_SZ /d x11 /f >/dev/null

	local system32="${prefix}/drive_c/windows/system32"
	local dxvk_d3d11="${system32}/d3d11.dll"
	local stub_d3d11
	stub_d3d11="$(stat -c '%s' /usr/lib/wine/x86_64-windows/d3d11.dll)"
	if [[ ! -f $dxvk_d3d11 ]] || [[ "$(stat -c '%s' "$dxvk_d3d11")" -le "$stub_d3d11" ]]; then
		local tarball="${cache}/dxvk-${dxvk_version}.tar.gz"
		log "Installing DXVK ${dxvk_version} into the prefix."
		fetch "$dxvk_url" "$tarball" "$dxvk_sha"
		local tmp
		tmp="$(mktemp -d)"
		tar -C "$tmp" -xzf "$tarball"
		cp "${tmp}/dxvk-${dxvk_version}/x64/d3d11.dll" "${tmp}/dxvk-${dxvk_version}/x64/dxgi.dll" "$system32/"
		rm -rf "$tmp"
		wine reg add 'HKCU\Software\Wine\DllOverrides' /v d3d11 /t REG_SZ /d native /f >/dev/null
		wine reg add 'HKCU\Software\Wine\DllOverrides' /v dxgi /t REG_SZ /d native /f >/dev/null
	else
		log "DXVK is already in the prefix."
	fi

	local compiler="${system32}/d3dcompiler_47.dll"
	local stub_compiler
	stub_compiler="$(stat -c '%s' /usr/lib/wine/x86_64-windows/d3dcompiler_47.dll)"
	if [[ ! -f $compiler ]] || [[ "$(stat -c '%s' "$compiler")" -le "$stub_compiler" ]]; then
		log "Installing native d3dcompiler_47. Wine's copy leaves the pairing screen blank."
		winetricks -q d3dcompiler_47
	else
		log "Native d3dcompiler_47 is already in the prefix."
	fi
}

install_game() {
	if zwift_running; then
		log "Zwift is running. Skipping the game update."
		return 0
	fi
	log "Downloading or updating Zwift from the official CDN. The first run is about 5 GB."
	zwift-bootstrap install
}

main() {
	install_packages
	install_launcher
	install_window_rule
	setup_prefix
	install_game
	cat <<EOF

Zwift is installed.

  Start it from the app launcher, or run:  zwift-start

Sign in inside the game. Pair a Wi-Fi trainer on the same network, or use
Zwift Companion. Leave the in-game movie button off.

EOF
}

main "$@"
