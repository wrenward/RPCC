# Realism Persistence and Cohesion Compilation (RPCC)

**Modular GTA VI offline story-mode experiments for VISE.** RPCC extends existing game systems for realistic consequences, persistence and cohesion. Crumple is one of the modules and can be installed on its own.

## Downloads · 22 December 2026 field preview

- [Full RPCC suite (.zip)](releases/RPCC-2026.12.22-preview.zip) — 8 currently deployed gameplay scripts, 9 optional diagnostic scripts, and 2 legacy optional add-ons.
- [Crumple 0.9.5 standalone (.zip)](releases/Crumple-0.9.5-standalone.zip) — only Crumple (includes StickyCars), plus optional deformation observer.
- [SHA-256 checksums](releases/SHA256SUMS.txt) · [Release history](CHANGELOG.md) · [Credits](CREDITS.md) · [GitHub releases](https://github.com/wrenward/RPCC/releases)
- [Crumple-only branch](https://github.com/wrenward/RPCC/tree/crumple-only) · [Previous Crumple 0.9.1 test ZIP](https://github.com/wrenward/RPCC/raw/54927b7787d9e48f307719c3230998272f061dbe/crumple.zip)

**Experimental preview, not stable.** Exact source copied from the current development installation; earlier checks and limited live tests are not a full-suite compatibility guarantee. Use a separate save. Only VISE scripts are provided; no game files, executable, runtime installer, game assets, VISE libs, or raw playtest logs.

### Gameplay modules

| Module | Version | Summary |
| --- | --- | --- |
| [Crumple](mods/crumple/Crumple.luau) | 0.9.5 | Speed/mass/contact-sensitive vehicle deformation, native wheel and panel breakability, StickyCars and crash injury; mission damage enabled. |
| [Aftermath](mods/aftermath/Aftermath.luau) | 0.2 | Bounded, session-only wreck persistence, 24h road / 72h remote. |
| [Ballistics](mods/ballistics/Ballistics.luau) | 0.7 | Requests 3x incoming bullet damage for the active player; other damage types unchanged. |
| [Hemorrhage](mods/hemorrhage/Hemorrhage.luau) | 0.2 | Experimental NPC injury/bleeding behavior. |
| [Hemorrhage Player](mods/hemorrhage/Hemorrhage-Player-0.4.luau) | 0.4 | Softened supplemental crash trauma; not a general damage multiplier. |
| [Jurisdiction](mods/jurisdiction/Jurisdiction.luau) | 0.3 Speeding | Witnessed speeding enforcement with sight/geometry checks; broader NPC policing is not implemented. |
| [Gangland / StreetLab](mods/gangland-streetlab/Gangland-StreetLab-0.7.1.luau) | 0.7.1 | Experimental native-driven gang encounter test and local behavior sandbox; **F4 debug menu**. |
| [Dead Letter](mods/dead-letter/Dead-Letter-0.4.6-Tier1.luau) | 0.4.6 Tier 1 | Native phone contract preview with first-owner progression, staged payments and a scene-based target; no photograph verification yet. |

### Installation

Requires the official [VISE 0.9.7](https://github.com/letilav0/VISE/releases/tag/v0.9.7) runtime for game/native profile **1.0.2.1** (the inspected development installation). The Appearance Probe header also references 1.0.3.1; compatibility on other builds is not established.

1. Close the game. Back up your saves and existing scripts outside the watched scripts folder.
2. Extract the package elsewhere. Copy the desired files from its **scripts/** folder into your existing VISE scripts directory. For the full current gameplay preview, copy all eight; scripts may be selected independently, subject to VISE helpers. Do not overwrite VISE's own libraries.
3. Remove earlier versions of those same scripts from the watched folder (including files with old versioned names). Crumple already includes StickyCars, so do not load standalone StickyCars or a second Crumple. For Dead Letter, leave the standard VISE `lib/npc_director.luau` in place; Gangland uses `phone_comms` and `list_menu_helpers` from VISE.
4. Use a separate test save. Start VISE story mode; confirm loaded versions in `vise.log` before testing. Install optional scripts only when specifically needed.

Optional **diagnostics/** (in the ZIP: **optional/diagnostics/**) are field tools, not required gameplay dependencies. They may add log volume and frame cost. The Appearance Probe 0.3 is not live-validated and uses temporary Ctrl+F3 / Ctrl+Shift+F3 controls; Wound Probe makes experimental visual requests and is not read-only. Do not load probes into an ordinary playthrough. The **legacy/** folder (in the ZIP: **optional/legacy/**) contains earlier saved Seatbelt Silent 0.1 (K toggle) and Persistent Sling 0.1 experiments; neither was present in the inspected current installation or revalidated with this release.

### Known limitations

- Crumple 0.9.5 and Hemorrhage Player 0.4 adjust the cabin-crush and supplemental crash gates. Full severe-impact calibration and mission compatibility are unverified. NPC/NPC deformation and rollover behavior remain internal validation gaps. Community [issue #1](https://github.com/wrenward/RPCC/issues/1) reports earlier-build vehicle-mass/low-speed damage concerns, including excessive light-car deformation and engine fragility in 0.9.1; a 0.9.5 retest remains pending. Native break permissions do not guarantee wheel loss. Exact dent/scratch persistence not supported.
- Dead Letter 0.4.6: one Jason field test verified advance, scene and attributed death. Final payment/reload/next-day rotation not live-verified. This build does not yet implement photographic evidence. Old save record formats cannot necessarily be read by earlier builds.
- Gangland is experimental, uses a temporary debug menu and is not a completed autonomous world simulation. Other modules still require cross-module and story testing.
- Any saved gameplay effects may remain after uninstall. Remove scripts while the game is closed and restore a separate pre-test save. The old public Crumple 0.9.1 package is retained for rollback, not installed alongside the new one.

[Report an issue](https://github.com/wrenward/RPCC/issues/new?template=bug_report.yml) with module/version, release tag or download link if known, full suite or standalone, game/VISE build, reproduction steps and relevant log lines. Remove personal paths or other private information before sharing.
