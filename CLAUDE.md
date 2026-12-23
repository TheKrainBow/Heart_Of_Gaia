# Agents guide

## Versions and server updates

- Releases are git tags named `vMAJOR.MINOR.PATCH` (for example `v1.0.0`).
- The game server updates itself automatically when a version tag is pushed
  (`git tag vX.Y.Z && git push origin vX.Y.Z`). Pushing plain commits to `master` does not update it.
- Pushing to GitHub needs the dedicated key (no ssh-agent, the default key is refused):
  `GIT_SSH_COMMAND='ssh -i ~/.ssh/id_ed25519_github -o IdentitiesOnly=yes' git push origin master vX.Y.Z`.
- Clients and the server must run the same version: a change to the network protocol
  (`scripts/net/`) needs a new tag, or players on an old build will be out of step.

## Changelog

Versions and their changes are tracked in `CHANGELOG.md`, newest first.

- Every player-visible change goes under `[next]` as part of the same commit that makes it.
- Before tagging, rename `[next]` to the new version (`[vX.Y.Z]`) and add a fresh empty `[next]` above it.
- Format: a `[version]` line, then sections (`World`, `Heroes`, `Multiplayer`, `Fixes`, `Compatibility`...),
  each followed by bullets starting with `• `. Write for players, in the present tense, one change per line.
  Leave out internal refactors and tooling.
- Use `Compatibility` for anything that breaks old saves, or requires clients and server to update together.

## Project
`Heart_Of_Gaia` is Heart of Gaïa, a PC rhythm action RPG in third person with online co-op (up to 3 players per room): three forest-spirit heroes, Gardien, Archer and Barde. Player-facing text is in French (README, UI, commit messages so far).

**Stack**: Godot 4.8 stable (GDScript, Forward Plus), Git LFS for `*.glb` and `*.png`, gdtoolkit 4 (`gdformat`, `gdlint`).

## Architecture
- `project.godot`: main scene `scenes/ui/main_menu.tscn`; autoloads `Settings`, `Audio`, `Conductor`, `Net`, `Game`.
- `scenes/ui/`: main menu and hero select; `scenes/world/`: village, forest and test scenes; `scenes/characters/`: one scene per hero and the player.
- `scripts/core/`: autoloads (`settings.gd` saves `user://settings.cfg`, `conductor.gd` the beat).
- `scripts/net/`: `net.gd` (autoload `Net`, same script on server and clients so the RPCs line up), `server_main.gd` (headless dedicated server), remote player puppets. `room_arena.gd` (one per room on the server: the knights and the heroes as points), `server_hero.gd`.
- `scripts/tools/`: `build_hero_animations.gd` writes `assets/animations/<hero>.tres`; `hero_post_import.gd` runs at GLB import.
- `assets/`: GLB heroes, generated animations, audio, world assets (LFS).
- `launcher/` (ignored by Godot, `.gdignore`): the Windows launcher, C++ (`launcher.cpp`, `Update.hpp`: manifest and versions, tested by `test_update.cpp`), adapted from ft_vox's; `build.sh` cross-compiles it with mingw-w64. `background.bmp` comes from `background_source.png` (`scripts/tools/make_launcher_background.gd`), `gaia.ico` from `make_icon.py`. `launcher/deploy/`: the publishing on this VM (below).
- `export_presets.cfg`: "Windows Desktop" exports `gaia.exe` (the unchanged Godot template), `gaia.pck`, `gaia.console.exe` to `export/windows/`. `user://` is `%APPDATA%\.heart_of_gaia` (`config/custom_user_dir_name`), the launcher's folder too.
- Main flow: main menu → create / join a room on the server → hero select → village; each client sends its own state 20 times a second, the server relays the players, and simulates the enemies of each room.

## Links
- Depends on: the game server `gaia.maagosti.fr`, UDP 7777 (`Net.DEFAULT_SERVER`); `-- --server host[:port]` overrides it.
- Deployed, on the agentic VM:
  - Launcher updates: a pushed `vX.Y.Z` tag is published by `launcher/deploy/deploy-tags.sh` (systemd user timer `gaia-deploy.timer`, every minute; a copy installed in `~/gaia-deploy` by `deploy-tags.sh install <checkout>`). The tagged commit must be on `master`, `CHANGELOG.md` must have a non-empty `[vX.Y.Z]`, and X.Y.Z must be newer than every published version. It builds in the `gaia-build` Docker container (no network: Godot, Windows templates, mingw-w64; `launcher/deploy/export.sh`) and publishes to `~/gaia-updates` (`publish-update.sh`), served on port 8091 by `gaia-updates.service` as `https://gaia.maagosti.fr/`. Log: `deploy.log` there.
  - Game server: system unit `gaia-server.service` (user `gaia`, `/opt/heart-of-gaia`); `gaia-update.timer` runs `/usr/local/sbin/gaia-update` (source: `launcher/deploy/gaia-update`, installed by hand with sudo), which deploys the latest *published* version, writes its `version.txt` and restarts the server. `server.txt` of the updates links to its `/var/lib/gaia-deploy/deployed`.

## Commands
- Run: `F5` in the editor; server: `godot --headless --path . -s res://scripts/net/server_main.gd -- --port 7777`.
- Tests and lint: `bash ci/check.sh` (Windows: `ci/check.ps1`): import, script check, `gdformat --check`, `gdlint`, `tests/run_tests.gd`. A net bot: `tests/net_client.gd`.
- Code generation: `godot --headless --path . -s res://scripts/tools/build_hero_animations.gd` (after changing poses).
- Windows build: `launcher/deploy/export.sh` (game and launcher to `export/`, needs the Windows export templates and mingw-w64); launcher only: `launcher/build.sh`.
- Release: rename `[next]` to `[vX.Y.Z]` under a fresh `[next]`, commit on `master`, `git tag vX.Y.Z && git push origin master vX.Y.Z`; the VM publishes it, then updates the server.

## Gotchas
- Enemies (`scripts/enemies/`): `knight_base.gd` (shared, visual), `knight.gd` (the sim: LOCAL offline, SERVER in a room arena), `knight_puppet.gd` (what a client shows from the server snapshots). The server has no trees or rocks: knights walk through them. Server scripts must not name the `Net` autoload at load time from `net.gd` (cyclic): `room_arena.gd` is `load`ed.
- Do not touch: `assets/animations/*.tres` (generated, overwritten by `build_hero_animations.gd`).
- Any change to the RPCs of `scripts/net/net.gd` breaks clients of another version (Godot's RPC checksum): it needs a new tag, see Versions above.
- LFS files must be pulled (`git lfs pull`) before importing or exporting; without them the GLB/PNG are 132-byte pointers.
- `ci/check.sh` fails on any `WARNING:` or `ERROR:` line in Godot's output.
- Only the exact same version joins the server: `Net` sends `version.txt` (next to the exe, or at the project root for a server run from source; "dev" without it) in Godot's authentication step, before any RPC. Closing the peer inside the auth callback crashes Godot: defer it.
- A tag that fails to publish (see `deploy.log`) is never retried as is: fix it with a newer tag. Never move or delete a published tag.
- `launcher/background.bmp` and `gaia.ico` are generated but committed: rerun their scripts after changing the source.
