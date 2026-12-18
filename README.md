# realism persistence and cohesion compilation

Standalone mods for GTA VI story mode. Pick the mods you want and install them individually.

## CRUMPLE · 0.7

**[Download CRUMPLE 0.7 (.zip)](https://github.com/wrenward/crumple/raw/1721924cf01d3b60e0f8f9313fa625005a07cda5/crumple.zip)** · [Changelog](CHANGELOG.md) · [View the script](mods/crumple/Crumple.luau) · [Report a bug](https://github.com/wrenward/crumple/issues/new?template=bug_report.yml)

CRUMPLE makes crashes leave a mark. Clip a corner hard enough and you can blow the tire on that side. Hit another car head-on and you may have to reverse to break free.

| Feature | What to expect |
| --- | --- |
| Structural damage | Your car and nearby traffic can crumple more deeply on impact. |
| Tire damage | A heavy hit can burst a tire on your car. The script estimates which corner took the hit. |
| StickyCars | A hard head-on collision can lock the cars together briefly. Try reversing out. You may see the tires spin and smoke. |

### Installation

**Requires VISE.** Tested with GTA VI build `1.0.2.1` using VISE installed through the Vodka launcher. Other setups are unverified.

1. Close the game and extract `crumple.zip`.
2. Open the extracted `crumple/scripts` folder.
3. Copy **`Crumple.luau`** into your game’s existing VISE `scripts` folder. If you’re updating, replace the old file and remove any other versions of CRUMPLE or standalone StickyCars from that folder.
4. Start story mode. CRUMPLE runs automatically.

Example of the installed file on Windows

```text
C:\Grand Theft Auto VI\vodka-win64\scripts\Crumple.luau
```

Use the ZIP linked above for the mod. GitHub’s **Code → Download ZIP** downloads the entire repository.

### Known limitations

- NPCs hitting scenery show increased deformation. Collisions between two NPC vehicles can still look like the base game.
- Low-speed bumps can cause more damage than expected in 0.7.
- Story save support is experimental. The script tries to save body health, engine health, dirt and burst tires for one vehicle. It cannot recreate the shape of dents or individual scratches. Use a separate save when testing.

### Troubleshooting and removal

If nothing changes, look for `[Crumple 0.7] loaded` in `vise.log`. If the line is missing, check that VISE is running and the script is directly inside `scripts`.

To uninstall, close the game, remove `Crumple.luau` from the scripts folder and restart. Removing the script won’t repair damage already saved by the game.

[Report a problem](https://github.com/wrenward/crumple/issues/new?template=bug_report.yml) with the mod version, vehicles, approximate speeds and what happened. A short clip or relevant log lines help.
