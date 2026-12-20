# realism persistence and cohesion compilation

Standalone mods for GTA VI story mode. Pick the mods you want and install them individually.

## CRUMPLE · 0.9.1 (test build)

**[Download CRUMPLE 0.9.1 test (.zip)](https://github.com/wrenward/crumple/raw/54927b7787d9e48f307719c3230998272f061dbe/crumple.zip)** · [Changelog](CHANGELOG.md) · [View the script](mods/crumple/Crumple.luau) · [Report a bug](https://github.com/wrenward/crumple/issues/new?template=bug_report.yml)

CRUMPLE makes crashes leave a mark. Clip a corner hard enough and you can blow the tire on that side. Hit another car head-on and you may have to reverse to break free.

| Feature | What to expect |
| --- | --- |
| Structural damage | Your car and nearby traffic can crumple more deeply on impact. |
| Tire damage | A heavy hit can burst a tire on your car. The script estimates which corner took the hit. |
| StickyCars | A hard head-on collision can lock the cars together briefly. Try reversing out. You may see the tires spin and smoke. |

### Installation

Requires VISE for offline story mode. [Previous 0.7 download and release notes](CHANGELOG.md)

1. Close the game and extract `crumple.zip`.
2. Remove earlier Crumple scripts (including `Crumple.luau`) and standalone StickyCars from your VISE `scripts` folder.
3. Copy **`scripts/Crumple-0.9.1.luau`** from the ZIP into that folder. Keep only one copy. The [source in this repo](mods/crumple/Crumple.luau) is the same script under a shorter name.
4. For collision logs, also copy [`RPCC-Deformation-0.1.luau`](mods/crumple/RPCC-Deformation-0.1.luau). This optional observer keeps logging during missions and makes no gameplay or save changes.
5. Start story mode. Crumple runs automatically and pauses when VISE signals a story mission.

### Known limitations

- NPC collisions and prolonged sideswipes are still being tuned. When reporting a crash, mention whether the vehicles scraped or hit directly.
- Story save support is experimental. The script tries to save body health, engine health, dirt and burst tires for one vehicle. It cannot recreate the shape of dents or individual scratches. Use a separate save when testing.

### Troubleshooting and removal

If nothing changes, look for `[Crumple 0.9.1] loaded` in `vise.log`. If the line is missing, check that VISE is running and the script is directly inside `scripts`.

To uninstall, close the game, remove the Crumple script and any installed deformation observer from the scripts folder and restart. Removing the script won’t repair damage already saved by the game.

[Report a problem](https://github.com/wrenward/crumple/issues/new?template=bug_report.yml) with the mod version, vehicles, approximate speeds and what happened. A short clip or relevant log lines help.
