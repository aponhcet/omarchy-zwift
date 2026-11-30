#!/bin/bash
# Checks for the Zwift installer. The uninstall cases use a fake home and
# fake commands. They do not read or write the real game, prefix, or desktop.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

fail() {
	echo "qa: $*" >&2
	exit 1
}

command -v python3 >/dev/null 2>&1 || fail "python3 is required"
command -v bash >/dev/null 2>&1 || fail "bash is required"

version=$(tr -d '[:space:]' <VERSION)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "VERSION must be major.minor.patch"
grep -qx "## $version" CHANGELOG.md || fail "CHANGELOG.md has no section for $version"
notes=$(mktemp)
awk -v version="$version" '
	$0 == "## " version { capture = 1; next }
	capture && /^## / { exit }
	capture { print }
' CHANGELOG.md | sed '/./,$!d' >"$notes"
[[ -s $notes ]] || fail "CHANGELOG.md section $version is empty"
rm -f "$notes"

[[ -f LICENSE && -f README.md && -f install.sh && -f uninstall.sh ]] || fail "missing repo files"
[[ -x install.sh && -x uninstall.sh && -x share/zwift-start && -x share/zwift-show ]] ||
	fail "install.sh, uninstall.sh, zwift-start, and zwift-show must be executable"
[[ -f share/zwift.desktop && -f share/zwift.lua && -f share/remove-zwift-rule.py ]] ||
	fail "missing launcher files"

bash -n install.sh
bash -n uninstall.sh
bash -n test/qa.sh
sh -n share/zwift-start
sh -n share/zwift-show
for fake in test/fakepath/*; do
	[[ -x $fake ]] || fail "$fake must be executable"
	bash -n "$fake"
done

if command -v shellcheck >/dev/null 2>&1; then
	shellcheck -x install.sh uninstall.sh share/zwift-start share/zwift-show test/fakepath/*
elif [[ -n ${CI:-} ]]; then
	fail "shellcheck is required on CI"
fi

grep -q 'exec "$dest/install.sh" "$@"' install.sh || fail "install re-exec must keep arguments"
grep -q 'exec "${root}/uninstall.sh"' install.sh || fail "install.sh --uninstall must run uninstall.sh"
grep -q 'zwift-bootstrap-bin' uninstall.sh || fail "uninstall must remove zwift-bootstrap-bin"
if grep -E 'pkg-drop.*(wine-staging|winetricks|cabextract)|pacman -R' install.sh uninstall.sh; then
	fail "uninstall must not remove Wine"
fi

grep -q 'bash <(curl -fsSL https://raw.githubusercontent.com/aponhcet/omarchy-zwift/main/install.sh)' README.md ||
	fail "README install command"
grep -q 'bash <(curl -fsSL https://raw.githubusercontent.com/aponhcet/omarchy-zwift/main/uninstall.sh)' README.md ||
	fail "README uninstall command"
grep -q '^## Test' README.md || fail "README needs a Test section"
grep -q '^## Release' README.md || fail "README needs a Release section"
grep -q 'bash test/qa.sh' README.md || fail "README must show the test command"

grep -q '@BIN@' share/zwift.desktop || fail "desktop entry must use the @BIN@ placeholder"
grep -q 'zwiftapp' share/zwift.lua || fail "window rule must match zwiftapp"
grep -q 'VIDEO_CAPTURE_ENABLED' share/zwift-start || fail "launcher must keep video capture off"

tmp=$(mktemp -d)
cp test/fixtures/hyprland-inline.lua "$tmp/inline.lua"
cp test/fixtures/hyprland-marked.lua "$tmp/marked.lua"
python3 share/remove-zwift-rule.py "$tmp/inline.lua"
python3 share/remove-zwift-rule.py "$tmp/marked.lua"
grep -q 'LIBVA_DRIVER_NAME' "$tmp/inline.lua" || fail "rule remover dropped unrelated config"
grep -q 'totalwarhammer3' "$tmp/inline.lua" || fail "rule remover dropped a later window rule"
if grep -q 'zwiftapp' "$tmp/inline.lua"; then
	fail "rule remover left the inline Zwift rule"
fi
grep -q 'keep = 1' "$tmp/marked.lua" || fail "rule remover dropped text before the marker"
grep -q 'keep = 2' "$tmp/marked.lua" || fail "rule remover dropped text after the marker"
if grep -q 'omarchy-zwift' "$tmp/marked.lua"; then
	fail "rule remover left the marked block"
fi
rm -rf "$tmp"

python3 test/uninstall_cases.py

echo "qa: ok"
