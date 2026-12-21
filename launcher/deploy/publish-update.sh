#!/usr/bin/env bash
# Publishes a Windows build for heart_of_gaia-launcher.exe (launcher/Update.hpp):
#   publish-update.sh <build folder> <updates folder> <version> [launcher exe]
# <version> is the tag without its v (X.Y.Z); it must be newer than every published one.
# The updates folder keeps every version:
#   files/<sha256>       each file once (never deleted: any version may fetch it)
#   versions/<v>.txt     the manifest of version <v>
#   versions/<v>.md      its notes (NOTES=<file>, from CHANGELOG.md), shown by the launcher
#   versions.txt         "<v> <date>" per line, oldest first
#   heart_of_gaia-launcher.exe, launcher.txt   the launcher and its sha256 (self-update)
#   server.txt           the server's version: a link to the server deploy's state (gaia-update)
# version.txt (in the build folder, then listed by the manifest) tells the game its
# version (scripts/net/net.gd). Index and manifests are replaced in one rename each: a
# launcher never sees half of a version.
# Adapted from ft_vox's scripts/publish-update.sh.
set -euo pipefail
dist=$1 out=$2 version=$3 launcher=${4:-}
[[ $version =~ ^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$ ]] || { echo "Version $version: X.Y.Z expected." >&2; exit 1; }
last=$(tail -n 1 "$out/versions.txt" 2>/dev/null | cut -d' ' -f1 || true)
if [ -n "$last" ]; then
	newest=$(printf '%s\n%s\n' "$last" "$version" | sort -V | tail -n 1)
	if [ "$last" = "$version" ] || [ "$newest" != "$version" ]; then
		echo "Version $version is not newer than the last published one, $last." >&2
		exit 1
	fi
fi
mkdir -p "$out/files" "$out/versions"
tmp="$out/.publish.tmp" # same folder as its targets: each mv below is one rename
trap 'rm -f "$tmp"' EXIT

echo "$version" > "$dist/version.txt"
lines=$( (cd "$dist" && find . -type f | sed 's|^\./||' | LC_ALL=C sort) | while IFS= read -r path; do
	hash=$(sha256sum "$dist/$path" | cut -d' ' -f1)
	if [ ! -f "$out/files/$hash" ]; then
		cp "$dist/$path" "$out/files/$hash.tmp"
		chmod 644 "$out/files/$hash.tmp"
		mv "$out/files/$hash.tmp" "$out/files/$hash"
	fi
	echo "file $hash $(stat -c %s "$dist/$path") $path"
done)
if [ -n "${NOTES:-}" ]; then
	cp "$NOTES" "$tmp" && chmod 644 "$tmp" && mv "$tmp" "$out/versions/$version.md"
fi
{ echo "version 1"; echo "$lines"; } > "$tmp"
chmod 644 "$tmp"
mv "$tmp" "$out/versions/$version.txt"
{ cat "$out/versions.txt" 2>/dev/null || true; echo "$version $(date -u +%Y-%m-%d)"; } > "$tmp"
chmod 644 "$tmp"
mv "$tmp" "$out/versions.txt"
echo "Published version $version ($(echo "$lines" | wc -l) files) to $out"
if [ -n "$launcher" ]; then
	cp "$launcher" "$tmp" && chmod 644 "$tmp" && mv "$tmp" "$out/heart_of_gaia-launcher.exe"
	# Installed launchers update themselves when this hash is not their own.
	sha256sum "$launcher" | cut -d' ' -f1 > "$tmp" && chmod 644 "$tmp" && mv "$tmp" "$out/launcher.txt"
fi
