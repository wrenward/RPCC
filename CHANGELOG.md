# Release history

[All mods and installation instructions](README.md)

## RPCC · 22 December 2026 · Experimental field preview

- Public repository renamed RPCC; original history and issue tracker retained.
- Crumple 0.9.5 (standalone download and dedicated branch): dual catastrophic crush gate intended to prevent ordinary impacts from triggering extreme occupant damage; native wheel requests, weight/speed scaling and progressive engine wear retained.
- Hemorrhage Player 0.4: softened supplemental crash loss, independent of stock damage.
- Dead Letter 0.4.6 Tier 1: scene-based native phone contracts, first-owner flow and staged payments; final payout and rotation still need live confirmation.
- Aftermath 0.2, Ballistics 0.7, Hemorrhage 0.2, Jurisdiction Speeding 0.3 and Gangland-StreetLab 0.7.1 included as exact current deployed script copies.
- Diagnostic scripts separate from active gameplay: Pulse 0.1, Appearance Probe 0.3, Census 0.1, Deformation 0.1, Forensics 0.1, Impact 0.1, People/Traffic 0.1, Wound Probe 0.2.
- Seatbelt Silent 0.1 and Persistent Sling 0.1 are legacy optional files, not part of the currently deployed build.
- Source hashes and release archive checksums provided. Current install evidence is VISE 0.9.7 / game 1.0.2.1. No stable release or full-suite live validation is claimed.

## CRUMPLE 0.9.1 · Test build · December 20, 2026

[Download the 0.9.1 test ZIP](https://github.com/wrenward/RPCC/raw/54927b7787d9e48f307719c3230998272f061dbe/crumple.zip)

- Sustained sideswipes can retain reduced damage for up to 0.32 seconds through gaps in contact prediction. A direct hit can interrupt that protection.
- Adjusted deformation for overturned vehicles and for collisions where two NPC vehicles detect each other above 18 km/h.
- Crumple pauses when VISE reports a story mission. A vehicle being controlled by a script alone no longer triggers that pause.
- Added an optional read-only deformation observer for collision logs.

Remove older Crumple scripts and standalone StickyCars before installing. The story save key is unchanged.

## CRUMPLE 0.7 · December 17, 2026

[Download the original 0.7 ZIP](https://github.com/wrenward/RPCC/raw/1721924cf01d3b60e0f8f9313fa625005a07cda5/crumple.zip)

- Increased impact deformation for the player’s vehicle and nearby traffic.
- Added tire failure based on the estimated point of impact on the player’s car.
- Included StickyCars for heavy head-on impacts, with wheelspin when trying to pull free.
- Included experimental story save support for vehicle health, dirt and burst tires.

**Upgrade note** — Remove standalone StickyCars and older CRUMPLE scripts before installing this version.
