#!/usr/bin/env bash
# Publishes the vX.Y.Z tags anyone pushes to GitHub, for the launcher (gaia-deploy.timer
# runs it every minute; `install` sets it up). A tag is published when its commit is on
# master, CHANGELOG.md has a non-empty [vX.Y.Z], and X.Y.Z is newer than every published
# version. The game server follows by itself: gaia-update deploys the latest published
# version (so the server never runs a version players cannot download).
# Pushed code never runs on this machine outside a container: each build runs in one
# with no network that only sees that commit's files (gaia-build: Godot, its Windows
# templates, mingw-w64). The scripts that publish are the copies `install` made, not the tag's.
# What happens goes to <updates>/deploy.log, served with the updates, for collaborators.
#   deploy-tags.sh install <repo checkout>   once, and after changing launcher/deploy/:
#                                            build image, clone, systemd user units
#   deploy-tags.sh                           poll once (the timer)
# Adapted from ft_vox's scripts/deploy-tags.sh.
set -euo pipefail
DEPLOY_DIR=${DEPLOY_DIR:-$HOME/gaia-deploy}
UPDATES_DIR=${UPDATES_DIR:-$HOME/gaia-updates}
UPDATES_PORT=${UPDATES_PORT:-8091}
DEPLOY_REPO=${DEPLOY_REPO:-https://github.com/TheKrainBow/Heart_Of_Gaia.git}
GODOT_BIN=${GODOT_BIN:-$(command -v godot || true)}
IMAGE=gaia-build
repo=$DEPLOY_DIR/repo # a clone with its LFS files: git archive would leave LFS pointers
bin=$DEPLOY_DIR/scripts
seen=$DEPLOY_DIR/seen.txt # "<commit> <tag>" per handled tag
work=$DEPLOY_DIR/work

log() { echo "$(date -u '+%F %TZ') $*"; }
# "<commit> <tag>" for each tag, annotated ones peeled to their commit.
tags() { git -C "$repo" for-each-ref refs/tags --format='%(if)%(*objectname)%(then)%(*objectname)%(else)%(objectname)%(end) %(refname:strip=2)'; }
fetch() { git -C "$repo" fetch -q --prune --prune-tags --force origin '+refs/heads/master:refs/remotes/origin/master' '+refs/tags/*:refs/tags/*'; }

if [ "${1:-}" = install ]; then
	src=$2
	templates=$DEPLOY_DIR/templates/4.8.stable
	[ -x "$GODOT_BIN" ] || { echo "No Godot binary (GODOT_BIN)." >&2; exit 1; }
	[ -f "$templates/windows_release_x86_64.exe" ] || { echo "No Windows export templates in $templates." >&2; exit 1; }
	mkdir -p "$DEPLOY_DIR" "$UPDATES_DIR"
	rm -rf "$bin" && cp -r "$src/launcher/deploy" "$bin"
	context=$(mktemp -d)
	cp "$bin/Dockerfile" "$GODOT_BIN" "$context/" && cp -r "$templates" "$context/templates"
	docker build -q -t "$IMAGE" "$context"
	rm -rf "$context"
	[ -d "$repo" ] || git clone -q --no-checkout "$DEPLOY_REPO" "$repo"
	fetch
	# Tags already there are not published again.
	[ -f "$seen" ] || tags > "$seen"
	# The server's version, as the server deploy records it (gaia-update).
	ln -sfn /var/lib/gaia-deploy/deployed "$UPDATES_DIR/server.txt"
	# The systemd user units: the update server and the timer that runs this script.
	units=$HOME/.config/systemd/user
	mkdir -p "$units"
	for u in gaia-deploy.service gaia-deploy.timer gaia-updates.service; do
		sed "s|@DEPLOY_DIR@|$DEPLOY_DIR|g; s|@UPDATES_DIR@|$UPDATES_DIR|g; s|@UPDATES_PORT@|$UPDATES_PORT|g" "$bin/$u" > "$units/$u"
	done
	systemctl --user daemon-reload
	systemctl --user enable --now gaia-updates.service gaia-deploy.timer
	exit 0
fi

# deploy-tags.sh one <commit> <tag>: handles one tag (its own process: set -e holds).
if [ "${1:-}" = one ]; then
	commit=$2 tag=$3
	fail() { log "$tag: $*"; exit 1; }
	[[ $tag =~ ^v([0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4})$ ]] || exit 0
	version=${BASH_REMATCH[1]}
	[ ! -f "$UPDATES_DIR/versions/$version.txt" ] || { log "$tag: already published"; exit 0; }
	git -C "$repo" merge-base --is-ancestor "$commit" origin/master || fail "the tagged commit is not on master"
	notes=$DEPLOY_DIR/notes.md
	git -C "$repo" show "$commit:CHANGELOG.md" > "$DEPLOY_DIR/CHANGELOG.md" 2>/dev/null || : > "$DEPLOY_DIR/CHANGELOG.md"
	"$bin/changelog-section.sh" "$DEPLOY_DIR/CHANGELOG.md" "v$version" > "$notes"
	grep -q '[^[:space:]]' "$notes" || fail "no [v$version] notes in CHANGELOG.md (rename [next] to [v$version] under a fresh [next])"
	last=$(tail -n 1 "$UPDATES_DIR/versions.txt" 2>/dev/null | cut -d' ' -f1 || true)
	if [ -n "$last" ] && [ "$(printf '%s\n%s\n' "$last" "$version" | sort -V | tail -n 1)" != "$version" ]; then
		fail "older than the published $last: tag a newer version"
	fi
	# The commit's files, LFS included, then the sandboxed build.
	git -C "$repo" -c advice.detachedHead=false checkout -q -f "$commit"
	git -C "$repo" lfs pull || fail "git lfs pull failed"
	rm -rf "$work" && mkdir -p "$work"
	git -C "$repo" ls-files -z | (cd "$repo" && tar --null -T - -cf -) | tar -xf - -C "$work"
	log "$tag: building $(git -C "$repo" rev-parse --short "$commit")"
	timeout 30m docker run --rm --init --network none --user "$(id -u):$(id -g)" \
		--cap-drop ALL --security-opt no-new-privileges --memory 6g --pids-limit 1024 \
		-v "$work:/src" -w /src "$IMAGE" bash launcher/deploy/export.sh > "$work.log" 2>&1 \
		|| { tail -n 40 "$work.log"; fail "build failed (last lines above)"; }
	NOTES=$notes "$bin/publish-update.sh" "$work/export/windows" "$UPDATES_DIR" "$version" "$work/export/heart_of_gaia-launcher.exe"
	log "$tag: published; the server follows within a minute"
	exit 0
fi

out=$UPDATES_DIR/deploy.log
if [ -f "$out" ] && [ "$(stat -c %s "$out")" -gt 1000000 ]; then tail -n 2000 "$out" > "$out.tmp" && mv "$out.tmp" "$out"; fi
exec >> "$out" 2>&1
fetch || { log "git fetch failed"; exit 1; }
# seen.txt without <tag>'s line, plus <line>.
mark() { { awk -v t="$1" '$2 != t' "$seen"; echo "$2"; } > "$seen.tmp"; mv "$seen.tmp" "$seen"; }
# New or moved tags, oldest version first: each must be newer than the last published.
while read -r commit tag; do
	[ -n "$tag" ] || continue
	grep -qxF "$commit $tag" "$seen" && continue
	"$0" one "$commit" "$tag" < /dev/null || log "$tag: FAILED"
	mark "$tag" "$commit $tag"
done < <(tags | sort -k2,2V)
rm -rf "$work"
