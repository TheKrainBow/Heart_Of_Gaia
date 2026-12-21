#!/usr/bin/env bash
# Builds what the launcher publishes, from a checkout with its LFS files:
#   launcher/deploy/export.sh   ->  export/windows/ (gaia.exe, gaia.pck, gaia.console.exe)
#                                   export/heart_of_gaia-launcher.exe
# Needs Godot 4.8 ($GODOT or godot) with its Windows export templates, and mingw-w64.
# deploy-tags.sh runs it in the gaia-build container.
set -euo pipefail
cd "$(dirname "$0")/../.."
godot=${GODOT:-godot}
rm -rf export/windows && mkdir -p export/windows
"$godot" --headless --path . --import
"$godot" --headless --path . --export-release "Windows Desktop" export/windows/gaia.exe
for f in gaia.exe gaia.pck gaia.console.exe; do
	[ -s "export/windows/$f" ] || { echo "export: export/windows/$f missing" >&2; exit 1; }
done
launcher/build.sh export/heart_of_gaia-launcher.exe
