# RPCC — credits

Thanks to the modders who published their experiments, tools and source. The original field-test notes describe the RPCC implementations as independently written. No third-party runtime, game assets, or external mod source files are bundled. Links are pinned to the research revisions.

## RealisticDamage by LoronsoDev

Vehicle stiffness research, native wheel and breakable part controls, engine part damage and progressive wear. MIT.

- [RealisticDamage.cpp#L1-L35](https://github.com/LoronsoDev/gta6-vise-mods/blob/84b6147505e230113bfc282f5c24f7f46eecf917/RealisticDamage/RealisticDamage.cpp#L1-L35)
- [RealisticDamage.cpp#L174-L250](https://github.com/LoronsoDev/gta6-vise-mods/blob/84b6147505e230113bfc282f5c24f7f46eecf917/RealisticDamage/RealisticDamage.cpp#L174-L250)
- [RealisticDamage.cpp#L317-L370](https://github.com/LoronsoDev/gta6-vise-mods/blob/84b6147505e230113bfc282f5c24f7f46eecf917/RealisticDamage/RealisticDamage.cpp#L317-L370)
- [RealisticDamage.cpp#L320-L330](https://github.com/LoronsoDev/gta6-vise-mods/blob/84b6147505e230113bfc282f5c24f7f46eecf917/RealisticDamage/RealisticDamage.cpp#L320-L330)
- [RealisticDamage.cpp#L253-L315](https://github.com/LoronsoDev/gta6-vise-mods/blob/84b6147505e230113bfc282f5c24f7f46eecf917/RealisticDamage/RealisticDamage.cpp#L253-L315)

## Real Garages VI by korpsicle

Engine restore observations and body health verification.

- [real_garages.luau#L600-L625](https://github.com/korpsicle/real-garages-vi/blob/1ee450713c3541b373ce6e5145724930a2730f60/mod/scripts/real_garages.luau#L600-L625)

## vise-lethal by weedude12

Bullet type 4 identification and incoming ped modifier research. MIT.

- [plugin.cpp#L238-L264](https://github.com/weedude12/vise-lethal/blob/a79e961285ebaeb3cf1271bb5355569fbc52c4c3/src/plugin.cpp#L238-L264)
- [plugin.cpp#L198-L225](https://github.com/weedude12/vise-lethal/blob/a79e961285ebaeb3cf1271bb5355569fbc52c4c3/src/plugin.cpp#L198-L225)

## SorryOfficer by keiranross

Road limit validation and patrol geometry research. GPL-3.0. RPCC uses its own officer checks, independent line trace and fail-closed star policy.

- [sorryofficer.luau#L1275-L1305](https://github.com/keiranross/SorryOfficer/blob/73703225d09d66aca363af5169fefeb5791c383b/sorryofficer.luau#L1275-L1305)
- [sorryofficer.luau#L1352-L1387](https://github.com/keiranross/SorryOfficer/blob/73703225d09d66aca363af5169fefeb5791c383b/sorryofficer.luau#L1352-L1387)
- [sorryofficer.luau#L1502-L1534](https://github.com/keiranross/SorryOfficer/blob/73703225d09d66aca363af5169fefeb5791c383b/sorryofficer.luau#L1502-L1534)

## Vice Wars by CrumbleCode

Checking for passenger shots before changing tasks in the optional Gangland encounter. MIT.

- [turfwar.cpp#L3225-L3265](https://github.com/CrumbleCode/vice-wars/blob/723c614389fb64cef0cd197b7aaca61d627ffa68/src/turfwar.cpp#L3225-L3265)
- [turfwar.cpp#L3366-L3450](https://github.com/CrumbleCode/vice-wars/blob/723c614389fb64cef0cd197b7aaca61d627ffa68/src/turfwar.cpp#L3366-L3450)
- [turfwar.cpp#L3818-L3835](https://github.com/CrumbleCode/vice-wars/blob/723c614389fb64cef0cd197b7aaca61d627ffa68/src/turfwar.cpp#L3818-L3835)

## Viral by Sonur11

Incident-specific observers inspired the optional player visibility log. MIT.

- [README.md#L26-L68](https://github.com/Sonur11/Viral/blob/fe62af3fe088131bd9e6ac2c74eed9310c96feb5/README.md#L26-L68)

## VISE by letilav0

Runtime, native profile, SDK, model and scenario reference.

- [natives.1.0.2.1.json](https://github.com/letilav0/VISE/blob/83a5137b951cffa4571c416f22414a1b0bd3f8f2/profiles/natives.1.0.2.1.json)

## Native reference

[ragetools/vi-natives](https://github.com/ragetools/vi-natives) helped identify call signatures, road limits and damage types.


## Additional research references

- [Perpetuity by wShimp](https://github.com/wShimp/Perpetuity) — inspiration for persistent scene planning and casting in Dead Letter.
- [VISE 0.9.7](https://github.com/letilav0/VISE/tree/v0.9.7) — runtime, npc_director, phone_comms and list_menu_helpers; obtain these from the official VISE bundle, not this release.
- [ragetools/vi-data](https://github.com/ragetools/vi-data) — location and scenario references; game assets not included.
- [ragetools/vi-scripting](https://github.com/ragetools/vi-scripting) — script-array reference for experimental appearance diagnostics.
- [SixNG by holdmysocks](https://github.com/holdmysocks/SixNG) — wardrobe definition and colour/tint research for the experimental appearance probe.

Original RPCC design and development: Wren and collaborators. No new license is declared by this release. Respect upstream licenses and credits.
