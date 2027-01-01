# Third-party notices

Outlaw Menu is an independent, unofficial mod for Far Far West. It is not
affiliated with or endorsed by Evil Raptor, Fireshine Games, the UE4SS team,
Nexus Mods, or the authors of the projects credited below.

## Outlaw Menu

Original code and documentation are MIT licensed. Copyright (c) 2026 jlaiii.
See `LICENSE`.

## FFWTools — CanvasView and MousePanel

`Scripts/CanvasView.lua` and `Scripts/MousePanel.lua` are adapted from the
MIT-licensed FFWTools in-game trainer by the FFWTools contributors:
https://github.com/ohhhhhhhhha/far-far-west-desktop-trainer

The adaptations:
- configurable host UserWidget class and caller-supplied MousePanel module;
- a menu-manager resolver that still finds `BP_Menu_C_1` while the game's
  freecam Pawn is active;
- optional horizontal/vertical margins, plus test-only mouse helpers (disabled
  for normal use);
- Outlaw Menu routes clicks from its own native mouse-key handler, so the
  MousePanel legacy `OnClicked` / `F_ChildClick` script-hook path is disabled
  when the panel is used by this mod.

The full FFWTools MIT license is included at
`licenses/FFWTools-MIT.txt` and inside the mod folder.

## FFWTrainer — Joker catalog data and adapted patterns

`Scripts/JokerData.lua` (the 153 collectible Joker catalog used by the
JOKERS tab) was generated from FFWTrainer's Far Far West 0.3.0.7 card data
exports (`Cards.lua` and `CardText.lua`). Several implementation patterns
were also adapted from FFWTrainer:

- **Progress inventory edits**: the read/append-row, native-getter
  verification, `F_ForceSave`, and save-object read-back technique used by
  `Scripts/PlayerProgress.lua`.
- **Stats cap**: the `UI_Equipment_Item_C.amountAvailableUpgrades = -1`
  approach and upgrade-label refresh used for the COMBAT tab's
  **Stats Cap +60** toggle.
- **Joker spawning**: the direct (`F_AddJokerRuntime_Server`) and ground
  (`F_SpawnJoker_Server`, drop in front of the player) modes, 2-second
  cooldown, and nearby-drop guard used by `Scripts/Jokers.lua`.

- Project: https://github.com/ohhhhhhhhha/far-far-west-desktop-trainer
- License: MIT, Copyright (c) 2026 FFWTools contributors — see
  `licenses/FFWTrainer-MIT.txt` and inside the mod folder.

The Joker names, descriptions, identifiers, and numeric data are
game-derived from Far Far West baseline 0.3.0.7. The MIT license does not
relicense game-derived names, descriptions, numeric data, or identifiers;
those retain their respective rights. No raw game assets are distributed.

## FarFarWestCheatMod — research reference

[FarFarWestCheatMod](https://github.com/ohhhhhhhhha/FarFarWestCheatMod)
(MIT, Copyright (c) 2026 FarFarWestCheatMod contributors) was reviewed as
a read-only research reference for Far Far West 0.4.0.2 cheat behavior and
safe-call rules. No code was copied from it into Outlaw Menu; its license
text is retained in the project's `research/` tree during development and
is not shipped.

## UE4SS

The WithUE4SS archive includes the UE4SS runtime (v3.0.1-1183, build
`cdbc0b66`) and the standard UE4SS mods.

- Project: https://github.com/UE4SS-RE/RE-UE4SS
- License: MIT — see `licenses/UE4SS-MIT.txt`.
- UE4SS bundles or links other third-party components; their respective
  notices are available from the upstream project and its release archives.

The loader package used for testing was originally assembled by
[anro772/ue4ss-far-far-west](https://github.com/anro772/ue4ss-far-far-west).
That repository had no license file at the time this release was assembled;
the UE4SS runtime remains under the upstream MIT license.

## Far Far West 0.4.0.2 signatures and settings

The four startup signatures and `UE4SS-settings.ini` in the WithUE4SS archive
come from [halu103/farfarwest-frostburn-modkit](https://github.com/halu103/farfarwest-frostburn-modkit)
(MIT), release v1.2.8, whose README targets this exact game build:

- `config/ue4ss/UE4SS_Signatures/FName_Constructor.lua`
- `config/ue4ss/UE4SS_Signatures/GNatives.lua`
- `config/ue4ss/UE4SS_Signatures/ProcessLocalScriptFunction.lua`
- `config/ue4ss/UE4SS_Signatures/StaticConstructObject.lua`
- `config/ue4ss/UE4SS-settings.ini`

- License: MIT — see `licenses/Halu103-ModKit-MIT.txt`.
- Source: https://github.com/halu103/farfarwest-frostburn-modkit

Those files let UE4SS start on Far Far West 0.4.0.2 (executable CL 5353).
Outlaw Menu itself is not part of that kit.

## Imported mod features (v0.5.25)

The v0.5.25 features were integrated in Outlaw Menu's own Lua modules using the public mod pages and the downloaded packages as implementation references. No files from these mods are bundled or redistributed; the implementations are our own Lua code, and their original authors retain rights to their work.

- **WeaponSHOP - Open the Shop Anywhere** by **MörkBTW** (Nexus Mods 43) — `WeaponShop.lua` direct widget-open, reuse and close behavior.
- **Basically Free Titles** by **Chivved** (Nexus Mods 36) — `DataTweaks.lua` live title DataTable edits (free gold price, purchase/visibility/challenge unlocks).
- **Increased Aim FOV** by **NotOfficeChair** (Nexus Mods 35) — `AimFov.lua` aim zoom-loss scaling on `BP_Item.weaponAimFocal`.
- **Auto Grabber** by **GoldBl4d3** (Nexus Mods 34) — `AutoGrab.lua` nearby chest/ammo/gold-ore interaction, radius and category options.
- **Speedometer** by **Stormyblade** (Nexus Mods 31) — `Speedometer.lua` mission HUD overlay with current/average/max speed, units and layouts.
- **More Enemies** by **Ettokun** (Nexus Mods 29) — `MoreEnemies.lua` runtime spawn-count/delay scaling on event and horde blueprints.
- **Unrestricted Jokers** by **EmoUsedHM01** (Nexus Mods 24) — `DataTweaks.lua` live Joker DataTable edits (shop/Gamba/loot flags and challenge clearing).
- **Auto Bhop Dash** by **dzhorismo** (Nexus Mods 39) — `AutoBhop.lua` frame-loop ground dash automation with configurable interval.
- **More Players Mod** by **Ettokun** (Nexus Mods 63) — inspiration for `MorePlayers.lua` host lobby-cap (4/6/8) option and companion detection. Nexus 63's permissions do not allow re-uploading its files, so its DLL/pak are not included; our module does not reproduce its native 5+ mission-objective fixes or native scaling.

Mod pages:
- https://www.nexusmods.com/farfarwest/mods/43
- https://www.nexusmods.com/farfarwest/mods/36
- https://www.nexusmods.com/farfarwest/mods/35
- https://www.nexusmods.com/farfarwest/mods/34
- https://www.nexusmods.com/farfarwest/mods/31
- https://www.nexusmods.com/farfarwest/mods/29
- https://www.nexusmods.com/farfarwest/mods/24
- https://www.nexusmods.com/farfarwest/mods/39
- https://www.nexusmods.com/farfarwest/mods/63

## Imported mod features (v0.5.24)

The v0.5.24 features were integrated in Outlaw Menu's own Lua modules using the public mod pages and the downloaded packages as implementation references:

- **Magic Bullet** by **1Stalk** (Nexus Mods 82) — `Aimbot.lua` Magic Bullet hooks, target selection and hit-result redirection.
- **No Friendly Fire (Lua Version)** by **RRaccoonO** (Nexus Mods 118) — `NoFriendlyFire.lua` damage-hook and health-restore approach.
- **Jetpack Deluxe** by **BattleBradley** (Nexus Mods 120) — `Jetpack.lua` implements the C++ mod's horizontal LaunchCharacter movement math and fuel rewind in Lua; the original's Hover Pack bytecode patch and skin swap are not copied.
- **Exploding Hats** by **Hahagaming** (Nexus Mods 131) — `ExplodingHat.lua` hat watcher, explosion pool selection, ripple and BP_Nuke spawner logic.

Mod pages:
- https://www.nexusmods.com/farfarwest/mods/82
- https://www.nexusmods.com/farfarwest/mods/118
- https://www.nexusmods.com/farfarwest/mods/120
- https://www.nexusmods.com/farfarwest/mods/131

These are feature adaptations/integrations, not copies of the original mod folders; original authors retain rights to their work.

## Game content

Far Far West and its assets remain the property of their respective owners.
Outlaw Menu ships no game assets or game code.
