# Testing and debugging live

Outlaw Menu has no automated test suite: every behaviour is verified in the
running game. This page explains how to set up a development copy, drive it
from a script with `tools/DevTest.lua`, read the log, and clean up afterwards.

## 1. What you need

- **Far Far West 0.4.0.2** (Steam AppID `3124540`, build 27610343, UE 5.8.4).
  Other game versions are untested - class names, RPCs and fields used by the
  mod are tied to this build.
- **UE4SS v3.0.1-1183** with the 0.4.0.2 settings and signatures. The easiest
  source is the `OutlawMenu-vX.Y.Z-WithUE4SS.zip` release archive: it contains
  `dwmapi.dll`, `ue4ss\` (UE4SS core, `UE4SS-settings.ini`, signatures) and
  `ue4ss\Mods\OutlawMenu\`.
- The development helper `tools/DevTest.lua` from this repository.

Paths below use `<Win64>` for the game's binary folder, typically

```
<Steam>\steamapps\common\FarFarWest\FarFarWest\Binaries\Win64
```

(the folder that contains `FarFarWest-Win64-Shipping.exe`).

## 2. Development install

```
<Win64>\ue4ss\Mods\OutlawMenu\Scripts\*.lua        the mod (OutlawMenu/Scripts/ in this repo)
<Win64>\ue4ss\Mods\OutlawMenu\Scripts\DevTest.lua  copy of tools/DevTest.lua  (dev only!)
<Win64>\ue4ss\Mods\OutlawMenu\enabled.txt          enables the mod in UE4SS
<Win64>\ue4ss\Mods\OutlawMenu\test-command.txt     command file DevTest polls (you create/overwrite it)
<Win64>\ue4ss\Mods\OutlawMenu\config.txt           saved mod profile + hotkeys + noclip speed (written by SETTINGS)
<Win64>\ue4ss\UE4SS.log                            the log
```

`main.lua` only loads `DevTest.lua` if the file exists next to it, so a
normal install never runs it. To update after editing, copy your changed
`.lua` files into `Scripts\` and restart the game.

DevTest is a development tool: **never copy it into a release archive** and
remove it (with `test-command.txt` and any test `config.txt`) before you take
a "clean" verification run.

## 3. Launching and getting into a session

1. Back up your saves first if you are going to use anything that writes
   progress or resources: `%LOCALAPPDATA%\FarFarWest\Saved\SaveGames`.
2. Start the game (for example `Start-Process 'steam://rungameid/3124540'`).
3. On the title screen: accept the notice/OK prompt, choose **CREATE
   SESSION**, then **OFFLINE/LAN**. After loading you are in the saloon
   (`BP_Player_Lobby_C` pawn).
4. With DevTest installed the menu opens by itself once the player pawn
   exists (`DevTest auto-opened the menu in ...` in the log). Otherwise press
   **Insert** or **F8**. Keyboard and mouse input only reach the game while
   its window is focused.
5. **To test mission-only features** start a mission from the saloon.
   - `callfn:BP_Player_Lobby_C:F_StartMissionPreparation` (DevTest) opens the
     mission selection; pick a marker and start the mission (the game loads the
     map for roughly 30-45 s). `cheatmenu:returnToLobby` goes back to the
     saloon. Mission-only features include the Drop Loop, the built-in mission
     controls and Joker spawning; permanent resource edits are saloon-only.
   - **Starting the mission without a foreground click:** the game captures the
     mouse and warps the OS cursor to screen centre, so `ffw-click.ps1
     -Foreground` on START MISSION can miss. A background click selects the
     marker (e.g. WOODLANDS at 2560x1440 `(1797, 507)`), then
     `callfn:UI_StartMission_C:F_ClickStartButton` (0 args) starts the selected
     mission directly (verified 2026-12-29).

## 4. Driving DevTest

DevTest polls `test-command.txt` every **400 ms**. Write a single command
into the file (overwrite it; no newline needed). Every command is logged as

```
[OutlawMenu] DevTest command: <command>
```

followed by its result lines. Notes:

- Leave **more than ~500 ms** between two writes; a command overwritten before
  the poll is missed.
- **Identical consecutive text is ignored** (so re-writing the same command
  does nothing). Interleave another command - `speed` is a cheap no-op - or
  vary the command (for example `dropadjust:amount:0`).
- `DevTest unknown command: ...` means the text did not match any branch in
  `runCommand` at the bottom of `tools/DevTest.lua`.

From PowerShell:

```powershell
$mod = '<Win64>\ue4ss\Mods\OutlawMenu'
Set-Content -LiteralPath "$mod\test-command.txt" -Value 'open' -NoNewline
Start-Sleep -Milliseconds 700
Set-Content -LiteralPath "$mod\test-command.txt" -Value 'state' -NoNewline
Start-Sleep -Milliseconds 700
Select-String -Path '<Win64>\ue4ss\UE4SS.log' -Pattern 'DevTest command:|DevTest |\[DropLoop\]' |
    Select-Object -Last 40 | ForEach-Object { $_.Line }
```

DevTest commands that mirror menu buttons call the same action path as a
real click (`runAfterAction` -> `S.action(...)`), log `DevTest <label>
ok=true|false message=<menu status>` and re-render the menu.

### Command reference

Core / state

| Command | Effect |
| --- | --- |
| `open` / `close` | Show/hide the menu. |
| `tab:<id>` | Switch tab: `resources`, `progress`, `jokers`, `combat`, `aimbot`, `movement`, `character`, `world`, `mission`, `players`, `props`, `teleport`, `settings`, `about`. |
| `state` | Dump menu, noclip/combat noclip, cheats, progress, jokers, aimbot, world, teleport, self revive state (large; the main verification tool). |
| `read` | Log current Gold/Souls. |
| `invdump` / `invrefresh` | Dump the runtime inventory rows / call the game's inventory-cache and HUD refresh. |
| `diagnose`, `uiinfo`, `hudtext`, `pawninfo`, `pcinfo`, `playerstats`, `fintype:` | UI, HUD, pawn, controller and class diagnostics. |

Economy and progress

| Command | Effect |
| --- | --- |
| `presetGold:<n>` / `presetSouls:<n>` | Apply a Gold/Souls preset through the menu action path. |
| `resource:<id>:<set\|add>:<amount>` | Edit a resource (`blueprints`, `questTokens`, `xpTickets`, `fishcoins`, `jingleBells`). |
| `progress:<id>` | Progress action (`maxHero`, `maxWeapon`, `weaponXp1000`, `weaponXp10000`, `maxAllWeapons`, `maxAllMagic`, `statPoints1`, `statPoints10`, `jokerSlots1`, `jokerSlotsMax`). |
| `devsetrow:<key>:<amount>` | Diagnostic direct row write/append (use only to restore originals). |

Combat, movement, aim

| Command | Effect |
| --- | --- |
| `cheat:<id>` | Toggle a cheat: `god`, `infiniteDash`, `noReload`, `infiniteAmmo`, `noRecoil`, `rapidFire`, `noSpellCd`, `freezeAi`, `thirdPerson`, `stats60`, `lowGravity`, `youNormalSpeed`. (Self Revive is its own `selfrevive` command.) |
| `cheatact:<id>` | One-shot action (`refillAmmo`, `resetSpellCd`, `killAll`, `heal`, `revealMap`, ...). |
| `cheatadj:<key>:<delta>` / `cheatreset:<key>` | Adjust/reset a value (`runSpeed`, `jump`, `size`, `slowMotion`, plus `thirdPersonDistance`, `damage`, `fov`). |
| `resetcheats` | Run the RESET ALL CHEATS action (all modules' `resetAll`). |
| `rapidstate`, `ammostate`, `combatstate` | Dump Rapid Fire, Infinite Ammo, Combat Noclip diagnostics. |
| `noclip`, `noclipspeed:<n>`, `noclipcombat`, `speed` | Noclip toggles/speed preset; `speed` logs the freecam MoveSpeed (also the no-op interleave command). |
| `combatup:true\|false`, `combatdown:true\|false`, `combatfwd:...`, `combatback:...`, `combatleft:...`, `combatright:...` | Force Combat Noclip movement inputs (set them back to `false` after testing). |
| `aimtoggle:<id>`, `aimcycle:<key>`, `aimadj:<key>:<delta>`, `aimreset`, `espstate` | Aim assist / ESP toggles, modes, adjustments, reset and ESP state dump. |

World, mission, teleport, Jokers, props

| Command | Effect |
| --- | --- |
| `worldtime:<day\|dusk\|night\|default>`, `worldweather:<normal\|rain\|storm\|fog\|clear>`, `worldreset` | Sky / weather presets and restore. |
| `worldtoggle:<giantHeads\|rainbowTrail>` | World toggles. |
| `propnav:<n>`, `propspawn`, `propspawn:<id>`, `propclear` | Props selector / spawn / clear. |
| `cheatmenu:<fn>` | Built-in cheat action: `finishObjective`, `callExtraction`, `spawnBoss`, `spawnModifier`, `addUranium`, `addDisturbance`, `endGameWin`, `returnToLobby`, `startStorm`, `stopStorm`, `revealMap`, `unlockAllChallenges`, `unlockAllDifficulties`. |
| `teleportlook`, `teleportobj`, `teleportboss`, `rebindteleport`, `rebindnoclip`, `rebindcombat` | Teleport actions and key-rebind UI actions. |
| `jokerstep:<n>`, `jokermode`, `jokerspawn` | Browse Jokers, cycle DIRECT/GROUND, spawn selected (mission only). |
| `selfrevive` | Self Revive toggle (automatic since v0.5.8: while ON, every lethal hit/ghost is revived immediately; state logs `enabled=`, `auto=true`, `godSafety=`, `revives=`, `lastError=`, `protectionRemaining=`). `callfn:BP_Player_C:F_RequestDeath_Client` in a mission triggers the ghost window. `selfreviveyes` / `selfreviveno` are accepted but only log that Self Revive is automatic (no prompt any more). While God Mode is ON the same auto-revive runs as a safety net (`godSafety=true` when Self Revive toggle is OFF). |
| `state` (relevant fields) | `STATE cheats` lists `god:on/off` and any toggle marked `(unavailable)` with the reason under `STATE cheats unavailable ...` (e.g. a missing game field); `STATE selfrevive` lists `enabled`, `auto`, `godSafety`, `revives`, `inMission`, `protectionRemaining`, `lastError`. |

Drop loop (v0.5.7+; co-op host + guest since v0.5.10)

| Command | Effect |
| --- | --- |
| `dropstate` | Dump `active`, `inMission`, `isHost`, `friendsOnly`, `interval`, `amount`, `dropped`, per-item counts, `failed`, `tracked`, `pulled`, `reason`, selected items. |
| `droponce` | Drop one batch now through `DropLoop.dropOnce()` (subject to the mission check). |
| `dropadjust:<interval\|amount>:<delta>` | Adjust a setting through `DropLoop.adjust` directly. |
| `droptoggle` | Menu action `dropLoopToggle` through the action path (OFF when running; ON only in a mission). |
| `dropitem:<gold\|souls\|uranium>` | Menu action `dropItemToggle`. |
| `dropamount:<1-10>` | Menu action `dropAmountPreset`. |
| `dropinterval:<delta>` / `dropamountadj:<delta>` | Menu action `dropAdjust` for interval (seconds, e.g. `0.05`) or amount (e.g. `1`). |

`dropstate` reports `friendsOnly=true` and `isHost` (offline/host true, a
guest false). The loop works in both (v0.5.10) — spawn calls go to the session
host. Online, use it only with friends in their lobby (a matchmade guest was
removed by the game in v0.5.7 with "The ban hammer has spoken!"). Testing real
co-op needs a second client; everything else can be tested offline.

Players / co-op (v0.5.11)

| Command | Effect |
| --- | --- |
| `players` | Dump `Players.state()`: `available`, `count`, `others`, `isHost`, `local`, `selected`, `autoRevive`, `autoHeal`, `revives`, `heals`, `pending`, then each player `[name key LOCAL/HOST status hp/max sh/max dist revivable]`. |
| `playersprobe` | Raw dump: local controller/PS/pawn, `BP_GameState_C.PlayerArray` entries with `GetPlayerName()`/`GetPawn()`/health/shield/`isHost`, live `BP_PlayerState_C` / `BP_Player_C` / `BP_Player_Lobby_C` / `BP_PlayerGhost_C` / `BP_PlayerController_C` instances and pawn links. |
| `playersel:<key>` | Select a player through the menu action (`playerSelect`). `<key>` is the full `BP_PlayerState_C ...` path shown by `players`. |
| `playeract:<action>[:key]` | Run a player action through `S.action('playerAction', ...)`: `teleport`, `bring`, `heal`, `revive`, `dropGold`, `dropSouls`, `dropUranium`, `spawnJoker`, `spawnProp`, `launch`, `spin`, `bonk` (10 dmg), `bigBonk` (50 dmg), `gift` (gift pack), `freeze`, `clearBuffs`, `lowGravity`, `speedBoost`, `voodoo`, `shroom`, `boss` (mission only), `explosion`, `attach`, `detach`. Uses the selected player when `key` is omitted (detach ignores selection). Results log as `DevTest playeract <action> ok=... message=...` and `[Players] ...`. `attach` logs `attach ON target=... mode=5 headOffset=...`; check `players` shows distance equal to the head offset (164 cm in the live test); `detach` logs `attach detach from <name> (manual)`. |
| `playerteam:<id>` | Run a team action through `S.action('playerTeam', ...)`: `autoRevive`, `autoHeal`, `reviveAll`, `healAll`, `bringAll`, `freezeAll`, `giftAll`, `clearBuffsAll`. `giftAll` queues **10 Gold + 10 Souls + 10 Uranium per friend** (30 pickups per friend) and finishes in two 300 ms ticks (~0.6 s); check `giftAll start friends=N each gold=10 souls=10 uranium=10` and `giftAll complete spawned=30*N failed=0 ... g=10 s=10 u=10` in the log. |
| `instinfo:BP_Manager_Buffs_C\|BuffList` | Read the replicated buff manager list right after a buff action (`Items=<array n=...>` should go from n=0 to n≥1 after `playeract:freeze`). |
| `playeract:bonk` + `players` | `bonk` is rate-limited (1.25 s) and deals 10 damage through `F_DamageActor_Server`; use it to test HEAL, AUTO HEAL and AUTO REVIVE (down a friend with ~13 bonks; auto-revive confirms within ~0.5 s). |

To test as a guest, join a friend's lobby/mission with this dev build loaded
(the friend needs no mod). Player actions work through your own PlayerState
Server RPCs and are processed by the host; watch `[Players]` lines and the
`players` state. The `isHost` field on *other* players' PlayerStates reads
false on a guest — only your own role is shown. `players` logs `status=down
hp=0.0/...` for a downed friend; `[Players] revive attempt ... via ps:ok` then
`[Players] revive confirmed <name> (...) revives=1` confirms the revive.

Generic reflection / probing (no code changes needed)

| Command | Effect |
| --- | --- |
| `findclass:<substr>` / `classes:<keyword>` | Find loaded classes by name. |
| `classinfo:<Class[:kw]>` | List properties/functions of a class (optionally filtered by keywords). |
| `instinfo:<Class[:kw]\|prop\|prop>` | Dump a live instance: fields, nested paths, functions. |
| `cdoinfo:<Class[:kw]>` | Dump a class-default object (static defaults). |
| `actors:<substr>` | List actors in the world whose name contains the text. |
| `fnparams:<kind>:<fn>` | List the parameters of a reflected function. `<kind>`: `gs` (BP_GameState_C), `ps` (BP_PlayerState_C), `pc` (player controller), `gi` (game instance), `menu` (BP_Manager_Menu_C), `stats`, `lobbylive`. |
| `callfn:<Class>:<Fn>[:args]` | Call a reflected function on a live instance (see `parseCallArgs` for argument syntax). |
| `arradump:<path>`, `setprop:<path>=<value>` | Dump an array property / set a property value on a live object. |
| `spawnprop:<classpath>:<dist>`, `spawnpropserver:<classpath>:<dist>`, `destroyprops`, `destroyclass:<name>` | Prop/actor spawning probes. |
| `trigger:<buttonId>`, `click:<buttonId>`, `clickraw:<buttonId>` | Legacy mouse-panel trigger probes. Outlaw Menu routes its own clicks from the left-mouse key binding, so these do **not** fire Outlaw Menu buttons - use `runAfterAction` commands or real foreground clicks. |

`tools/DevTest.lua` also contains older probe commands (`v04*`, `v06*`,
`camwatch`, `pcminfo`, ...) kept from development rounds; they are harmless
diagnostics.

## 5. Reading the log

`<Win64>\ue4ss\UE4SS.log` is the primary verification channel. Useful
patterns:

- `OutlawMenu` - everything this mod prints (`print` from `U.log`).
- `DevTest command:` - each command DevTest received.
- `[DropLoop]`, `[Cheats]`, `[Noclip]`, `[Aimbot]`, `[Players]` - module log tags.
- Player buffs live in `/Game/Spells/Buffs/UO_Buff_*_C` (`canBeAppliedToPlayer=true`: PlayerFrozen 3 s, LowGravityField 3.5 s, Speed_VeryFast_Lasting 1 s, Voodoo 10 s, Shroom 1 s); apply with own-PS `F_AddBuff_Server(TargetPawn, ownPawn, BuffClass)`, clear with `F_RemoveBuff_Server(TargetPawn, BuffClass)`.
- `ERROR [` - throttled error reports from `reportError(key, err)`;
  the first line after startup problems is usually `outlaw menu failed to
  start` or `optional module <Name> unavailable`.
- `Outlaw Menu v<version> loaded:` - startup banner (two lines at startup: a
  short "Insert or F8 opens the menu" line and the capability summary).

Example filter:

```powershell
$log = '<Win64>\ue4ss\UE4SS.log'
Select-String -Path $log -Pattern 'OutlawMenu\]|\[Cheats\]|\[Aimbot\]|\[DropLoop\]|\[Noclip\]|\[Players\]' |
    Select-Object -Last 120 | ForEach-Object { $_.Line }
```

## 6. Saving evidence, cleaning up

1. Record what you ran and what the log showed in `TEST-EVIDENCE.md` (results
   table plus the key log lines), including what was **not** tested.
2. Restore saves you backed up, or put original values back through the mod.
3. Remove the development files from the live mod folder:

   ```powershell
   $mod = '<Win64>\ue4ss\Mods\OutlawMenu'
   Remove-Item -LiteralPath "$mod\Scripts\DevTest.lua","$mod\test-command.txt","$mod\config.txt" -ErrorAction SilentlyContinue
   ```

4. Restore the clean release scripts (or re-run the installer) and confirm a
   clean start: the log should contain `Outlaw Menu v... loaded`, no
   `DevTest` lines, and no `[OutlawMenu] ERROR`.
5. A release archive must not contain `DevTest.lua`, `test-command.txt`,
   `config.txt`, logs or crash dumps.

## 7. Known testing limits

- Verified in solo Offline/LAN and (v0.5.11) live co-op **as a guest** in
  several hosts' Canyon/Woodlands/Far West missions: player list/names,
  teleport to player, bring, launch, heal, auto-heal, revive, auto-revive,
  bonk, gold/souls/Joker pickups and prop spawning. Host-side use of the
  PLAYERS tab was not separately live-tested (same Server RPCs, processed
  locally by the host). God Mode as a guest relies on local health top-ups
  plus the automatic revive safety net; Drop Loop relies on the host
  processing spawn RPCs. See `TEST-EVIDENCE.md` v0.5.11 and v0.5.10.
- **PLAYERS rapid-click crash:** six `LAUNCH PLAYER UP` presses in 3 s (moving
  a remote pawn to Z 1555+) crashed the game on 2026-12-29
  (`crash_2026_12_29_03_54_47`). All player actions now have cooldowns and
  launch is +280 cm; do not remove the cooldowns without re-testing.
- **PLAYERS attach:** `ATTACH TO PLAYER` moves the local pawn every rendered
  frame in Flying mode with collision off; it must run from the per-frame loop
  (not the 300 ms tick) to stay on the target's head. Rotation is deliberately
  untouched so look/shoot works. `DETACH` / `resetAll` / either Noclip toggle
  restore collision and movement. Do not send the per-frame position through a
  Server RPC (past rapid-move crash); the friend still sees the attached pawn.
- **PLAYERS gift-all batching:** `GIFT 10 EACH ALL` stays batched (8 per
  type per friend per 300 ms tick; finishes in two ticks, 30 pickups per
  friend); do not spawn huge pickup piles in one frame.
  The job is cancelled by `resetAll`; clicking while active is rejected.
  v0.5.17 adds a **5 s cooldown** (`giftAll = 5.0` in `COOLDOWNS`) and a
  **300-pickup cap** (`GIFT_ALL_MAX_WORLD_PICKUPS`; counts
  `BP_Pickable_Gold_C` / `BP_Pickable_Soul_C` / `BP_Pickable_Fuel_C` before
  starting). Do not remove these — a session with 14 gift-all clicks (~840
  pickup actors) ended in a UE4SS Lua crash (`crash_2026_12_29_05_12_38`).
- **Crash journal (v0.5.17):** `ue4ss\Mods\OutlawMenu\actions.log` is rotated
  to `actions-prev.log` each launch; startup checks for a newer
  `ue4ss\crash_*.dmp` vs `last-crash.txt` and copies the last 25 journal lines
  into `UE4SS.log` with a `CRASH:` prefix. To verify: start once, check the
  `session start` + `CRASH:`/`journal:` lines, trigger a few menu actions and
  confirm `actions.log` grows; restart and confirm `actions-prev.log` holds the
  previous session and no false `CRASH:` appears. Release archives must not
  contain `actions.log`, `actions-prev.log` or `last-crash.txt`.
- **Menu level-change regression (v0.5.18):** open the menu in the saloon
  (or a mission), have the host start a mission (or trigger any level/world
  change), and verify `UE4SS.log` shows `world/controller changed while menu
  open: menu closed`, the old overlay is gone, cursor/input is released, and
  Insert/F8 opens a fresh menu in the new level and closes cleanly. Root cause:
  `CanvasView.Renderer:hide(abandon=true)` skipped `SetVisibility(2)` /
  `RemoveFromParent` on the PlayerController-owned UMG host; old host remained
  attached across level travel.
- **Weapons & Spells Anywhere (v0.5.19, default ON):** in the saloon
  `BP_Player_Lobby_C.canUseWeapons` and `AC_PlayerItems.isInShootingRange`
  must be true; pressing Q should spawn `BP_Item_SpellCast_*` and LMB should
  equip/fire the weapon (muzzle flash). Toggling it OFF must restore
  `canUseWeapons=false` and the empty item. If saloon casting breaks, check
  these two fields first (`F_CanCastSpellHere` / `F_ThrowSpellInLobbyMessage`).
- **Freeze / gift toggles (v0.5.19):** `KEEP FROZEN`/`FREEZE ALL` re-apply
  `UO_Buff_PlayerFrozen_C` every 2.4 s and remove it on OFF; verify with
  `instinfo:BP_Manager_Buffs_C|BuffList` (`Items=<array n=1>`) after >3 s
  and `n=0` after OFF. `GIFT 20 EACH` toggle drops 20×3 per friend, repeats
  every 5 s, pauses at the 300-pickup cap, and OFF stops future repeats.
- **Click-spam guard + installer/doctor (v0.5.23):** launch and check
  `UE4SS.log` for `menu input guard: 0.20 s click debounce, coalesced render`.
  Open the menu and send rapid real clicks across the tab bar/buttons (e.g.
  200 clicks at 8 ms); the game must stay responsive with no crash, the log
  must show sparse `action ...` lines plus throttled
  `menu click ignored: 0.20 s guard active (N ignored total)`, and normal
  clicks (>=0.2 s apart) must still switch tabs/toggle options. Installer:
  run `install-outlaw-menu.ps1 -SourceDir <weird path with spaces & ' [ ]> -GameWin64 <fake Win64> -SkipLaunch -NoPause` and via
  `INSTALL-OUTLAW-MENU.bat -GameWin64 ...`; verify full install, config
  preservation, other UE4SS mods kept, backup created, ModOnly refusal
  without UE4SS, ModOnly success with UE4SS, and the doctor report. The old
  trailing-backslash `-SourceDir "C:\...\folder\"` self-elevation bug must
  not return (`Illegal characters in path`).
- **Startup toast + ABOUT version (v0.5.22):** restart the game and watch
  for `startup toast shown: Outlaw Menu v0.5.22 loaded (bottom-left, 15 s)`
  in `UE4SS.log`; screenshot within 15 s should show the bottom-left panel
  `OUTLAW MENU v0.5.22 LOADED` / `Mod menu ready - press INSERT or F8 to
  open` on the boot/title notice screen. After the 15 s window the log
  reads `startup toast hidden after 15 s` and the panel is gone. Open
  `tab:about` and check the `Version 0.5.22` line under `OUTLAW MENU`.
- **Saved mod profile / hotkeys (v0.5.21):** DevTest commands
  `modsave` (action `saveSettings`), `modclear` (action `clearKeybinds`) and
  `modprofile` (logs hotkey labels + compact module states as
  `DIAG modprofile ...`). Procedure: change toggles/values (e.g.
  `cheat:god`, `cheatadj:runSpeed:0.5`, `aimtoggle:esp`, `aimadj:fov:5`,
  `aimcycle:mode`, `selfrevive`, `worldweather:rain`, `worldtime:dusk`,
  `dropamount:5`, `dropitem:souls`, `dropinterval:0.1`,
  `playerteam:autoRevive`, `noclipspeed:10`), run `modsave`, check
  `config.txt` contains `profileVersion=1` and the `cheats.*`/`aim.*`/
  `selfRevive.*`/`world.*`/`drop.*`/`players.*` lines, restart the game and
  confirm startup logs `saved mod profile loaded: ...` + each module's
  `saved settings restored` line. With a friend in the lobby also save
  `KEEP FROZEN` (`playeract:freezeHold`), `playerteam:freezeAll`,
  `playerteam:giftAll`, restart and confirm they restore when the friend
  appears (`freezeHold restored for <name>`, `saved freezeAll toggle
  restored`, `saved giftAll toggle restored`). `modclear` must write
  `noclipKey=none`, `teleportKey=none`, `combatKey=none`, log
  `all mod hotkeys unbound ...`, and `DIAG modprofile hotkeys ... Unbound`;
  rebinding (SETTINGS button + key press) writes the key id and keeps the
  other two as `none`. `resetcheats` resets every module and saves the
  cleared profile while keeping hotkeys/Noclip speed. Real UI clicks: SETTINGS
  tab buttons `SAVE MOD SETTINGS` / `CLEAR ALL HOTKEYS` / `RESET ALL MOD
  OPTIONS` (FFW window is 2560x1440 reference with `ffw-click.ps1`).
  After testing remove the test `config.txt` before the clean install.
- **DropLoop pickup cap + Self Revive guard (v0.5.20):** in a mission set all three
  items, amount 10, interval 0.30 s and start the loop; it must auto-stop with
  `loop auto-stopped: N pickup actors in world (limit 300)` around 300 actors,
  and restarting must fail with `Too many pickups on the ground (N)` while the
  game stays alive. Check Self Revive pauses after 3 attempts on the same ghost
  or 5 revives in 3 s (`auto revive paused: ...`). Destroy test pickups with
  `destroyclass:BP_Pickable_Gold_C` / `_Soul_C` / `_Fuel_C` (DevTest).
- **Idle loop cost (v0.5.17):** menu refresh 500 ms (was 250 ms), spell/ammo
  fast tick 33 ms (was 16 ms), ESP overlay skips `aimbot.state()` unless ESP
  is on, Drop Loop returns before `context()` when off, Noclip boost probe
  throttled to 0.2 s while freecam is inactive, per-frame combat/attach calls
  are skipped unless active. Verify no regression in noclip/attach/aim assist
  if touching these loops.
- **PLAYERS removed actions / origin guard:** `PUSH`, `KNOCK OUT` and
  `LAUNCH ALL` were removed after live tests (no pawn movement; damage cap
  ~25/hit; a `(0,0,0)` stale-pawn read sent targets to the map origin).
  `locationOf()` rejects `(0,0,*)` and out-of-range positions — keep that
  guard for every action that moves or spawns at a target position.
- **Forced death is not a damage test:** `callfn:BP_Player_C:F_RequestDeath_Client`
  swaps to the ghost even with God Mode's `invincible=true`; to test God Mode
  use real enemy hits (e.g. `cheatmenu:spawnBoss` and let the boss attack).
- The Drop Loop was stress-checked at 50 pickups/s (amount 5 x all three at
  0.30 s) and 30/s (amount 1 x all three at 0.10 s); the maximum setting
  (amount 10 x all three at 0.10 s) was not stress-tested.
- Some values are only observable through game fields/HUD read-backs (there
  is no screenshot-based regression test); record the fields you checked.
- **Imported mod tools (v0.5.24, local DevTest only):**
  - `modstate` prints `NoFriendlyFire`, `ExplodingHat`, `Jetpack` and `Aimbot` Magic Bullet state.
  - `spawntarget` spawns `BP_Enemy_TrainingTarget_C` 4 m ahead of the camera; enable Magic Bullet (`tab:aimbot` + `trigger:aim-magicbullet`), press `1` to equip, close the menu and left-click to fire. Expect `[Aimbot] Magic Bullet: hitscan shot redirected to ...` and/or `projectile redirected ...`.
  - `hattest:small|nuke` calls `testBlast()`; `spawnhat:small|nuke` spawns a `BP_PhysicObject_Hat_C` with velocity so the watcher path can be checked. Expect `[ExplodingHat] SMALL blast x18` / `NUKE x1` and a responding game. Remember `hattest:off` calls `testBlast()` (which turns SMALL back on) — turn it off through the COMBAT button (`trigger:cheat-explodingHat`) in normal tests.
  - `jetpacktest` currently requires the older `_debugForceJetpack` test hook and is obsolete; test Jetpack Deluxe with a real equipped jetpack: toggle ON, hold W/A/S/D in flight, confirm `[Jetpack] movement active ...` and `CharacterMovement.Velocity` follows input/momentum; check `T_Fuel` gets reset (`T_Fuel` property; `GetPlaybackPosition` float return, `SetPlaybackPosition(NewPosition,bFireEvents,bFireUpdate)`).
  - No Friendly Fire needs two players. Run as host with both players; one shoots the other with NO FRIENDLY FIRE ON and OFF and compare `playerHeal` / deaths. Do not call `F_ServerDamages` with nil/uninitialized object arguments from DevTest — invalid reflection arguments can crash UE4SS Lua.
  - Check `config.txt` after SAVE MOD SETTINGS: `aim.magicBullet=1`, `noFriendlyFire.enabled=1`, `explodingHat.mode=small`, `jetpack.enabled=1`, `jetpack.cruiseSpeed=1500`; restart should log `saved mod profile loaded: ... no friendly fire, exploding hat, jetpack`.
  - **Imported mod tools (v0.5.25, local DevTest only):** `weaponshop`, `speedometer`, `spdunit`, `spdlayout`, `autobhop`, `autobhopadj:<delta>`, `aimfov`, `autograb`, `autograbcat:<key>`, `autograbradius:<delta>`, `moreenemies:<n>`, `moreplayers`, `freetitles`, `unrestrictedjokers`, `debugreport`; `newmods` dumps all new module states; `objrow:<tablePath>:<row>` safely inspects a DataTable row; `objprobe`/`objcall` inspect objects/fields; `spawnprop:<class>[:distance]` now sets actor location after spawning. Test AutoGrab in a mission (add `spawnprop:/Game/GPE/BP_GoldOre.BP_GoldOre_C:150` with chests OFF); MoreEnemies should grow its patched object/array count after mission blueprints stream in, and turning x1 must log `restored ... fields`. After tests delete `test-command.txt`, `config.txt`, `debug-reports\\` and test crash dumps.
  - **Enemies Ignore You (v0.5.27, hardened v0.5.28):** use `cheat:enemyIgnore` in a mission with live enemies (optionally `cheatmenu:spawnBoss` + `teleportboss`; FarWest Cryptic Saloon_B/Necromancer_B are the stress cases). With God Mode OFF verify `instinfo:BP_PlayerState_C:invincible=true` and health unchanged while ON for >15 s, enemy probes show `types=[]`, radius/cached 0, cleared target fields; `callfn:<BossClass>:IsActorTickEnabled` returns false; toggle OFF and confirm `invincible=false`, tick true, types `[6]`, radii restored, targetPlayer/TwistTarget valid and attacks resume. Test God Mode interplay (God ON + Ignore ON → Ignore OFF keeps invincible=true; God OFF → invincible=false). Spawn-while-ON: enable first, then spawn boss/teleport in. Existing spawned boss hazards may remain visible/harmless until expiry. Local/offline/session-host only; remove test artifacts and restore clean install.
  - **Menu close mouse restore (v0.5.28):** in a mission open the menu with F8, click a COMBAT toggle, close with F8 (also test Close button), then move the mouse and confirm the camera rotates and the cursor is hidden. Logs must show `MousePanel hide done ... lookIgnored=false err=nil`, `menu input release (menu-close): ...`, `menu closed`. On v0.5.27 this reproduced as a visible cursor with dead mouse-look; v0.5.28 adds viewport focus + GameOnly + release watchdog.
  - **UI scaling and click mapping (v0.5.29, live):** open the menu at 2560×1440 / 1920×1080 and confirm the scene is 1323×999 with base sizes ×1.35 (body ~17.5 px, tabs ~15 px, title ~35 px); click COMBAT tab (966,323 at 2560×1440) and `Enemies Ignore You` (1497,576) and expect `action tab value=combat` / `action toggleCheat value=enemyIgnore`; close with F8 and confirm `menu closed` + `lookIgnored=false`. Sweep all 14 tabs for clipped/overlapping labels (v0.5.29 checked via full shots of COMBAT/SETTINGS/PLAYERS + a 14-tab capture sheet). Smaller viewports (`uiScale < 1.35`, floor 0.5) were not live-tested in v0.5.29.
  - **Crash hardening smoke tests (v0.5.30):** confirm startup log has 31 scripts loaded and no `ERROR`; toggle Jetpack (real Space jump logs `Character:LaunchCharacter hook active` and `calls=1`, OFF), No Friendly Fire (logs `hooks active`, ON/OFF; hooks are pcall-guarded), Exploding Hat SMALL/NUKE/OFF (no Notify), More Enemies x10 → restored x1 (`multiplier x10 applied ...` / `restored ... fields`), Auto Grabber, Speedometer, save settings, key capture/rebind (real K then back to N; click cancels capture), and native pause open → F8 menu open → F8 close → click Resume (`input recovery active: native UI closed after menu close`, diagnose `cursor=false menuUi=false special=false lookIgnored=false`). Run randomized stress across all 14 tabs/actions, real F8/F2/shop/menu clicks, WASD/Space/fire and world transitions; abort the harness after 3 consecutive bridge timeouts and check for new `crash_*.dmp` / log errors.
  - **Freeze / resource-edit stability smoke tests (v0.5.31):** with DevTest in a dev build run `bench` in the saloon (expect `renderMenu` ~3 ms when the model is unchanged, `PlayerProgress.state` 0.00 ms cached, `Diagnostics.text()` ~2–3 ms); in a mission with the menu closed do `diagreset`, wait 60 s, `diagwrite` and expect 0 hitches / 0 slow ticks / max frame ~16 ms; open the menu for 30 s and repeat (max frame ≤ ~25 ms on the open tick, 0 hitches). Resource edits: `resource:xpTickets:add:100` should log `...; saving...` then `profile save requested (deferred): ...` and `profile save confirmed: ...`; a burst of 5 edits must produce ONE `profile save requested`; restart and verify the values persisted; `close` right after an edit logs `(deferred, menu-close)`. Delete or restore the save/values after testing. For real clicks open the menu at 2560×1440, click RESOURCES tab (677,324) and XP Tickets `+1K` (1326,707): expect `action resourcePreset value=xpTickets`, footer `...; saved.` and the game HUD updated. Note: `unrestrictedjokers` toggles in ~17–19 ms (was ~220), `moreenemies:2` ~80 ms, first-time `enemyIgnore` ON ~90 ms, first-time ESP/Jetpack hook installs ~200 ms once per session.
  - **Known v0.5.30 limits:** the original v0.5.29 4-player lobby crash was not re-created (no second co-op client/account available); single-client LAN lobby, More Players cap cycling 4/6/8, and PLAYERS tab with one local player were tested. All stress runs were offline/LAN single-player (Canyon, Woodlands, Lobby); online co-op/friends sessions and the post-mission map-board button click path remain untested (the map board opened via the mission-endgame cheat kept cursor/hover but did not activate buttons after the cheat ended the mission; pause-menu clicks worked normally after the overlay closed).
  - **Fast dev loop (v0.5.26, workspace-only):** copy `tools/DevTest.lua` to the live `Scripts/` folder and use `python tools/devctl.py boot` (launch/fastboot → saloon), `mission [woodlands]`, `saloon`, `cycle`, `diag --full`, `cmd "<command>"`, `status`, `log`. The bridge runs inside the game (75 ms poll, `test-result.txt` acks, `test-status.txt` snapshot), so it works while the game is in the background with no screen-coordinate clicks. `fastmission` selects only visible contracts and waits for the Wanted panel before starting; never broadcast `UI_Template_LargeButton_C.disp_Click` with no args (crashed UE4SS in testing). Verify Diagnostics via `cmd diagwrite` then read `diagnostics-last.txt`; crash breadcrumbs can be tested with a dummy newest `crash_*.dmp` then removed. Always delete `test-status.txt`, `test-result.txt`, `test-command.txt`, `diagnostics*.txt`, `debug-reports\\`, `last-crash.txt` and test dumps before a clean release install.
