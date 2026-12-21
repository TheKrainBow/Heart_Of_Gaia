# Agents guide

## Versions and server updates

- Releases are git tags named `vMAJOR.MINOR.PATCH` (for example `v1.0.0`).
- The game server updates itself automatically when a version tag is pushed
  (`git tag vX.Y.Z && git push origin vX.Y.Z`). Pushing plain commits to `master` does not update it.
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
