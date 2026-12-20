# Release history

[All mods and installation instructions](README.md)

## CRUMPLE 0.9.1 · Test build · December 20, 2026

[Download the 0.9.1 test ZIP](https://github.com/wrenward/crumple/raw/54927b7787d9e48f307719c3230998272f061dbe/crumple.zip)

- Sustained sideswipes can retain reduced damage for up to 0.32 seconds through gaps in contact prediction. A direct hit can interrupt that protection.
- Adjusted deformation for overturned vehicles and for collisions where two NPC vehicles detect each other above 18 km/h.
- Crumple pauses when VISE reports a story mission. A vehicle being controlled by a script alone no longer triggers that pause.
- Added an optional read-only deformation observer for collision logs.

Remove older Crumple scripts and standalone StickyCars before installing. The story save key is unchanged.

## CRUMPLE 0.7 · December 17, 2026

[Download the original 0.7 ZIP](https://github.com/wrenward/crumple/raw/1721924cf01d3b60e0f8f9313fa625005a07cda5/crumple.zip)

- Increased impact deformation for the player’s vehicle and nearby traffic.
- Added tire failure based on the estimated point of impact on the player’s car.
- Included StickyCars for heavy head-on impacts, with wheelspin when trying to pull free.
- Included experimental story save support for vehicle health, dirt and burst tires.

**Upgrade note** — Remove standalone StickyCars and older CRUMPLE scripts before installing this version.
