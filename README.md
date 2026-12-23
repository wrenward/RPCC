# Crumple 0.9.5 — standalone field preview

**[Download Crumple 0.9.5 standalone](releases/Crumple-0.9.5-standalone.zip)** · [Checksum](releases/SHA256SUMS.txt) · [Credits](CREDITS.md)

Crumple is part of [RPCC](https://github.com/wrenward/RPCC) but runs independently. Includes StickyCars; do not load the standalone StickyCars script or multiple Crumple versions. Requires VISE; inspected environment 0.9.7 / game native profile 1.0.2.1. No runtime, DLLs or game assets included.

Use a separate save. Close the game, remove all old versions from the watched scripts folder, copy scripts/Crumple.luau, and start story mode. Optional RPCC-Deformation-0.1.luau is an observer; copy it only for testing. Confirm [Crumple 0.9.5] loaded in vise.log.

0.9.5 retains native wheel/panel break requests, weight/speed-based deformation, StickyCars, progressive engine wear and single vehicle persistence. It raises the catastrophic occupant damage gate to require a severe speed change and new deformation, but further live calibration is pending. Mission damage enabled; use a disposable save. NPC/NPC and rollover behavior, light-car engine fragility, and actual wheel breakage remain under test.

[Previous public 0.9.1 test](https://github.com/wrenward/RPCC/raw/54927b7787d9e48f307719c3230998272f061dbe/crumple.zip) · [Open issue #1](https://github.com/wrenward/RPCC/issues/1). Remove the new script and restore the old script and spare save to roll back. Removing scripts does not reverse damage saved by the game.
