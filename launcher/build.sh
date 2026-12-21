#!/usr/bin/env bash
# Builds heart_of_gaia-launcher.exe (Windows, cross-compiled with mingw-w64):
#   launcher/build.sh [output exe]   (default: export/heart_of_gaia-launcher.exe)
# --no-insert-timestamp: the same code makes the same exe, so installed launchers only
# update themselves when it really changed (launcher.txt, publish-update.sh).
set -euo pipefail
out=$(realpath -m "${1:-$(dirname "$0")/../export/heart_of_gaia-launcher.exe}") # before the cd: relative to the caller
cd "$(dirname "$0")"
mkdir -p "$(dirname "$out")"
obj=$(mktemp --suffix=.o)
trap 'rm -f "$obj"' EXIT
x86_64-w64-mingw32-windres launcher.rc -O coff -o "$obj"
x86_64-w64-mingw32-g++-posix -std=c++17 -O2 -Wall -Wextra -Werror launcher.cpp "$obj" -o "$out" \
	-mwindows -static -Wl,--no-insert-timestamp \
	-lwinhttp -lbcrypt -lgdi32 -lmsimg32 -lshell32 -lole32 -luuid -ladvapi32
echo "$out"
