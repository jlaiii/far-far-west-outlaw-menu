# AGENTS.md — Outlaw Menu (Far Far West)

Outlaw Menu is an in-game 14-tab mod menu for **Far Far West 0.4.0.2**
(Steam build 27610343, Unreal Engine 5.8.4). It is a **UE4SS Lua mod**:
plain Lua scripts in `OutlawMenu/Scripts/` (no build step, MIT licensed).

This file is the entry point for AI coding agents (and humans) who want to
debug, extend or fork the mod. Read it first, then the docs it links to.

## v0.5.33 changes (read first)

- **Explosive Bullets (`ExplodingHat.lua`, COMBAT):** `bulletMode` OFF/SMALL/NUKE; shot detection from local PlayerState `playerRuntimeStats` weapon slots (`datasWepA_*`/`datasWepB_*` → `S_ItemDatas.currentMagazineAmmos` + item signature); blast point from `Teleport.lookHit(6000)` (camera LineTrace) or 800 cm forward fallback; SMALL 18-explosion `F_Explosion_Server` ripple (`explosionFire1_noPuddles`), NUKE `BP_Nuke_C` via GameplayStatics; 0.35 s cooldown; saved `explodingHat.bulletMode`; `ExplodingHat.attach({ Teleport = Teleport })` supplies `lookHit`.
- **Unlimited Jump (`Cheats.lua`, COMBAT):** `unlimitedJump` toggle refills numeric pawn `jumpsLeft` to 9 on the 33 ms fast tick; saved `cheats.toggles.unlimitedJump`.
- **Noclip camera (`Noclip.lua`):** freecam spawns at exact camera location (no +100 cm forward offset), local pawn hidden while freecam active (`hidePlayerForFreecam`/`restoreHiddenPlayer`), freecam camera copies player camera `PostProcessSettings`/`PostProcessBlendWeight` (fallback PPW=0), 80 ms entry guard for 1.8 s; exits restore pawn visibility.
- **PLAYERS pawn resolution (`Players.lua`):** `pawnMap()`/`buildSnapshot()` prefer each PlayerState's `GetPawn()` (`PawnPrivate`/`Pawn` fallback) and rank candidates readable-location + live/lobby + owned over ghost/stale; avoids old pawn actors at (0,0,0) after death/respawn breaking position-based friend actions. Never compare two UE4SS userdata with `==`/`~=` (native `__eq` can crash UE4SS — dumps 22:42/22:44/22:51); `Util.unwrap` uses `rawequal`.
- **Spawn Jetpack (`Jetpack.lua`, MOVEMENT):** `M.spawn()` (button `jetpack-spawn`, action `jetpackSpawn`) resolves `/Game/Items/BP_Item_Jetpack.BP_Item_Jetpack_C` via `StaticFindObject` (never `LoadAsset`/`GetAsset` for this asset — dev probes crashed UE4SS) and calls `AC_PlayerItems.F_SpawnItem(class, pawn, true, false, 0)`; spawns and equips the Jetpack in hand, 0.8 s cooldown, duplicate guard while a Jetpack is equipped.
- **UI:** COMBAT tab now has 15 toggles / 8 rows (`Explosive Bullets` and `Unlimited Jump` added; actions header moved to y=404); no button IDs removed.

## v0.5.32 changes (read first)

- **Safe wrapper access (`Util.lua`):** `U.unwrap` only calls `:get()` on plain-table wrappers and `LocalUnrealParam` / `RemoteUnrealParam` userdata (inventory rows, hook params) — never on `AActor` / `UObject` / `UScriptStruct` / `TArray` / `UFunction` userdata (calling `:get()` on those raises caught UE4SS errors that crashed the Lua VM under stress). `U.text` / `U.safeString` only call `ToString()` on `FNameUserdata` / `FText` / `FString` wrappers.
- **Host reuse (`CanvasView.lua`):** normal close hides the UMG host in place (`attached` stays true); only `abandon=true` (controller/world change) detaches/removes it. Avoids `StaticConstructObject` on GC'd widget trees. `Renderer:focusInput(id)` / `clearInputFocus()` support the editable profile name box.
- **Deferred input (`main.lua`):** `RegisterKeyBind` callbacks only set `pendingMenuToggle` / `pendingClick` / `queueInput(kind, value)`; the 33 ms `fastMenuLoop` drains them via `drainPendingInputs()` (menu toggle with 0.20 s guard, mouse click hit-test, candidate hotkeys, F2 Weapon Shop). Never call `ExecuteInGameThread` or render inside a keybind callback. `renderer.focusedInput ~= nil` suppresses letter hotkeys while typing in the profile name box.
- **Mod Profiles (`main.lua`, SETTINGS tab):** `PF` table holds `prev/next/save/load/new/rename/delete/default`, `PF.build` (parses `profileVersion=2` config, migrates v1 to "Default"), `PF.applyRuntime` (applies settings via `applySavedProfile`, hotkeys via `keyById`, Noclip speed, re-registers hotkeys). UI ids: input `profileName`; buttons `profile-prev`, `profile-next`, `profile-save`, `profile-load`, `profile-new`, `profile-rename`, `profile-delete`, `profile-default`. Config stores `profile.count/active/default` + `profile.<i>.name` + `profile.<i>.settings.<section>` and still mirrors legacy top-level sections.
- **Cosmetics (`DataTweaks.lua`, CHARACTER tab):** `unlockSkins` (`DT_PlayerSkins`, 37 rows), `unlockMounts` (`DT_MountSkins`, 7 rows), `freeTitles` (`DT_PlayerTitles`, 40 rows); originals saved per row/field and restored on OFF/RESET; `M.catalog('skins'|'mounts'|'titles')` returns display names for the `<`/`>` browser. UI: `cosmetic-skins`/`-mounts`/`-titles` toggle buttons (`cosmeticToggle`), `cosmetic-<kind>-prev/next` (`cosmeticBrowse`).
- **Max Upgrade Points:** `stats60` toggle id unchanged; label changed from "Stats Cap +60" to "Max Upgrade Points"; same `UI_Equipment_Item_C` upgrade budget patch (`-1`).

## Where things are

| Path | What it is |
| --- | --- |
| `OutlawMenu/Scripts/main.lua` | Entry point: menu shell, 14 tabs (draw commands), click routing, actions, hotkeys, runtime loops (v0.5.31: one scheduler per cadence 33/50/100/150/200/300/500/1000 ms, per-frame loop skips disabled features, model deep-compare skips unchanged menu redraws, coalesced deferred profile save + single HUD refresh, click backlog guards), startup. UI scaling (v0.5.29): layout in 980×740 base coords, uniform `uiScale` up to 1.35 (fit viewport, floor 0.5, centered margins); draw commands + hit boxes scaled after build. v0.5.30: bound-only hotkey registration at startup (candidate keys registered lazily for capture), left-click early-out while closed, native UI open→closed input recovery watchdog (8 s window), pcall-guarded hotkey/delayed callbacks, no `debug.traceback` on error. |
| `OutlawMenu/Scripts/DropLoop.lua` | Mission Item Drop Loop (v0.5.7). Good template for a mission-only module. |
| `OutlawMenu/Scripts/Players.lua` | PLAYERS tab (v0.5.11, expanded v0.5.12–v0.5.14): co-op session player list (names via `PlayerState:GetPlayerName`, health, distance) + player-targeted Server RPC actions (teleport to/bring/heal/revive/freeze/low gravity/speed/voodoo/shroom/clear buffs/launch/spin/bonk/big bonk/drop gold-souls-uranium/Joker/prop/gift pack/spawn boss/explosion FX) + ATTACH TO PLAYER / DETACH (local pawn follows the selected friend's head per frame with Flying mode + collision off, look/shoot kept, movement restored on detach) and team toggles (AUTO REVIVE, AUTO HEAL, Revive All, Heal All, Bring All, Freeze All, Gift 20 Each to All toggle — 20 gold+souls+uranium pickups per friend, auto-repeats every 5 s (300-pickup world cap), Clear Buffs All). Rate-limited; rejects (0,0,*) target positions. |
| `OutlawMenu/Scripts/Cheats.lua` | COMBAT toggles/actions, movement/character values, fast re-apply tick, reset-all. Includes **Enemies Ignore You** (v0.5.27, fixed v0.5.28): zeroes `detectRadius`/`detectRadiusCached`, clears `attackTarget`/`attackTargetTypes`/subclass player-target fields, pauses enemy actor ticks, holds player invincible while ON (owned flag; God Mode preserved); restores originals on OFF/RESET/left world (local-world/offline/session-host; 150 ms tick). Also **menu close mouse restore** (v0.5.28, hardened v0.5.30): MousePanel `SetFocusToGameViewport` + main `releaseGameplayInput`/native-transition watchdog (`forceGameplayInput`). |
| `OutlawMenu/Scripts/Noclip.lua` | Free-camera Noclip and Combat Noclip (frame-synced camera-look flight). |
| `OutlawMenu/Scripts/Aimbot.lua` | Aim assist, All Crits, Ricochet Auto-Aim, Bow Homing probe, ESP; **Magic Bullet** (v0.5.24) hooks `BP_PlayerBullet_C:F_StartBullet` + `BP_Item_C:F_TraceBullet` to silently redirect shots to the nearest enemy in the Aim FOV. |
| `OutlawMenu/Scripts/NoFriendlyFire.lua` | **No Friendly Fire** (v0.5.24): host-side player-vs-player damage guard hooks (`BP_Player_C:F_ServerDamages`, `BP_PlayerState_C:F_ClientDamagesServer`, `F_DamageFeedback`, `OnRep_playerHeal`), brief invincibility + health restore; COMBAT toggle; saved `noFriendlyFire.enabled`. |
| `OutlawMenu/Scripts/ExplodingHat.lua` | **Exploding Hat** (v0.5.24; v0.5.30 removed `NotifyOnNewObject`): bounded 0.5 s class scan for hat objects near the local player; SMALL 18-blast ripple via `F_Explosion_Server` or NUKE `BP_Nuke`; tick-driven delayed queue (never many ExecuteWithDelay callbacks); COMBAT OFF/SMALL/NUKE; saved `explodingHat.mode`. **Explosive Bullets** (v0.5.33): shot detection from local PlayerState weapon-slot magazine drops → same SMALL/NUKE blast at `Teleport.lookHit` impact; COMBAT OFF/SMALL/NUKE; saved `explodingHat.bulletMode`. |
| `OutlawMenu/Scripts/Jetpack.lua` | **Jetpack Deluxe** (v0.5.24): `Character:LaunchCharacter` hook for jetpack momentum, 4-way air control, cruise speed 500–3000, `transitionDuration=0`; rewinds `T_Fuel` for infinite fuel; MOVEMENT toggle + cruise −/+; saved `jetpack.enabled`/`jetpack.cruiseSpeed`; Hover Pack bytecode patch not ported. |
| `OutlawMenu/Scripts/World.lua` | Time of day / weather / atmosphere snapshot, 14-prop spawner, Rainbow Trail, Giant Heads. |
| `OutlawMenu/Scripts/Teleport.lua` | Teleport to Look (line trace + safe landing), objective/boss teleport. |
| `OutlawMenu/Scripts/PlayerProgress.lua` | Resource rows, hero/weapon/magic levels. v0.5.31: `state()` 1.25 s cache + `invalidateState()`, `{ deferSave = true }` mutator option (no sync `F_ForceSave` in the click path). |
| `OutlawMenu/Scripts/Jokers.lua`, `JokerData.lua` | 153-Joker catalog and spawner. |
| `OutlawMenu/Scripts/WeaponShop.lua` | **Weapon Shop** (v0.5.25; Nexus 43; input fix v0.5.30): opens/reuses/closes `UI_Equipment_Selection_Weapons_C`, F2 binding, NPC fallback; snapshots/restores pre-shop `isMenuOpened`/`isAnySpecialMenuOpened` flags and forces gameplay input on close when no UI owns it, with a 1.5 s post-close watchdog. |
| `OutlawMenu/Scripts/DataTweaks.lua` | **Basically Free Titles** (Nexus 36) + **Unrestricted Jokers** (Nexus 24): live `DT_PlayerTitles` / `DT_PlayerJokers` row edits with originals saved/restored; safe string `FindRow`; v0.5.31 caches resolved field names per table operation (toggle ~17–19 ms). |
| `OutlawMenu/Scripts/AimFov.lua` | **ADS FOV Boost** (Nexus 35): scales held `BP_Item.weaponAimFocal` per saved original; OFF/-50/-75/-100%; restores on OFF/reset. |
| `OutlawMenu/Scripts/AutoGrab.lua` | **Auto Grabber** (Nexus 34): mission-only chest/ammo/gold-ore interaction via `F_Interact(controller, 0)`; categories, radius 200–2000 (default 1000), 2 per 0.2 s. |
| `OutlawMenu/Scripts/MoreEnemies.lua` | **More Enemies** (Nexus 29; crash fix v0.5.30): x1–x10 runtime spawn-array expansion and √delay scaling on live event/horde actors + their class CDOs via C++-filtered `FindAllOf('Actor')` (no `ForEachUObject` / `FindAllOf('Object')`), saved originals, 5 s incremental rescan, host-side only. |
| `OutlawMenu/Scripts/MorePlayers.lua` | **More Players (Host)** (Nexus 63 inspired): `BP_Manager_Multiplayer_C.MaxPlayers` 4/6/8, restore 4, companion detection; lobby cap only (no native 5+ fixes/scaling). |
| `OutlawMenu/Scripts/Speedometer.lua` | **Speedometer HUD** (Nexus 31): passive CanvasView overlay in missions; km/h / mph / m/s, 3 layouts, live/average/max; hidden in lobby. |
| `OutlawMenu/Scripts/AutoBhop.lua` | **Auto Bhop Dash** (Nexus 39): frame-loop Left Shift ground dash automation, interval 0.05–1.0 s (default 0.20), diagnostics. |
| `OutlawMenu/Scripts/DebugReport.lua` | **Debug & Issue Capture**: timestamped report folder + zip in `OutlawMenu/debug-reports` (module states, logs, config, crash info, `diagnostics.txt`, `diagnostics-prev.txt`; zip helper in `%TEMP%`). |
| `OutlawMenu/Scripts/Diagnostics.lua` | **Runtime diagnostics** (v0.5.26): FPS/frame timing, 22 wrapped tick/frame functions, errors/slow ticks, Lua memory, module states; writes `diagnostics-last.txt` every 10 s (v0.5.31; 5 s before) with a `Frame hitches (>=50 ms)` line, precomputed tick labels; startup rotates to `diagnostics-prev.txt` and logs `CRASH: DIAG ...` when a newer crash dump exists. |
| `OutlawMenu/Scripts/Economy.lua`, `Hud.lua` | Gold/Souls inventory rows, game save call, HUD refresh. v0.5.31: `setValue(..., { deferSave = true })` skips the synchronous save for the main profile pipeline; `Hud.refreshAll` does one cached widget lookup + one cache refresh + one update pass. |
| `OutlawMenu/Scripts/CheatMenu.lua` | Re-implementations of the game's built-in cheat-menu features (mission controls etc.). |
| `OutlawMenu/Scripts/SelfRevive.lua` | Self Revive (COMBAT toggle, automatic since v0.5.8): ghost/lethal detection, `F_Revive_Server` revive RPC, health/shield restore, 3 s protection, 0.5 s revive cooldown. No prompt window, no Y/N keys, no time freeze. |
| `OutlawMenu/Scripts/CanvasView.lua`, `MousePanel.lua`, `Util.lua` | UMG canvas renderer (v0.5.31 `Util.log` keeps one append handle + `U.flushLog`) (v0.5.18 always removes valid host on hide/abandon across level changes; v0.5.30 validates host/root/tree/slots and rebuilds stale pooled primitives, input/scroll widgets and buttons; skips invalid button hosts in show), mouse hit-testing, reflection helpers (`U.valid`, `U.field`, `U.text`, `U.log`, `U.setJournal` for `actions.log`, v0.5.30 `U.menuInputFlags`, `U.forceGameplayInput`). |
| `tools/DevTest.lua` | Development-only command-file test helper and probe console (`bench`, `savetest` added for v0.5.31; `enemyprobe:list|raw|clear|types:<spec>` added for v0.5.27/28); v0.5.26 fast bridge (`@id|command` → `test-result.txt`/`test-status.txt`, ~75 ms poll), `fastboot`/`fastsaloon`/`fastmission[:filter]`, `uiwidgets`/`uiclick`/`uiinvoke`/`diag*`. **Never ship it in a release archive.** |
| `tools/devctl.py` | Workspace-only CLI for the DevTest bridge: `boot`, `saloon`, `mission`, `cycle`, `cmd`, `diag`, `status`, `log` (not shipped). |
| `docs/DEVELOPING.md` | Architecture, module contract, step-by-step "add a feature", imported mod module notes (v0.5.24), conventions and pitfalls. |
| `docs/TESTING.md` | How to install a dev copy, drive the game with DevTest, read the log, clean up. |
| `README.md` | Short front page: what it is, features table, install, controls, co-op note, links. |
| `docs/REFERENCE.md` | Full reference: detailed feature behaviour, the game classes/fields/functions behind each feature, limitations, troubleshooting, save safety, screenshots. |
| `docs/index.html` | GitHub Pages project website (`https://jlaiii.github.io/far-far-west-outlaw-menu/`), served from `main` `/docs` — one self-contained static page (inline CSS, no JS, no animations); `docs/site-img/` holds its image copies. |
| `CHANGELOG.md`, `TEST-EVIDENCE.md` | What changed in each version, and exactly what was verified live (and what was not). |

## Hard rules

1. **Offline and co-op with friends only.** Every change is client-side; do
   not add anything designed to disrupt other players. Co-op is supported
   as host **and** guest (v0.5.10) — do not hard-block guests. Put the
   friends-only rule in the menu once (SETTINGS -> CLIENT-SIDE / CO-OP and
   ABOUT), not in every tab: use it online only with friends in your
   own/friends' lobbies. A matchmade guest was removed by the game while
   dropping items ("The ban hammer has spoken!"), which is why the notice
   exists; hosts process Server RPCs from guests, so the features work in a
   friend's session. Anything that calls Server RPCs should still degrade
   cleanly (clear reason) when no session is ready.
2. **Never fake an unavailable feature.** Stat Points, Joker Slots, Prestige,
   Giant Heads, Bow Homing, End Game LOSE, Reset Save File and Open Shader Map
   had no working game mechanism on the tested build; they show an honest
   "not available" message (see `PlayerProgress.lua`, `World.lua`,
   `CheatMenu.lua`). If you make one work, prove it live first.
3. **Never ship dev artifacts:** `DevTest.lua`, `test-command.txt`,
   `config.txt`, `*.log`, `crash_*.dmp`. Release archives contain only the
   files listed in `docs/DEVELOPING.md` → "Packaging".
4. **Verify live or say you didn't.** Every change is checked in the running
   game (DevTest, `UE4SS.log`) and recorded in `TEST-EVIDENCE.md`. If you
   cannot run the game, mark the change as untested instead of claiming it
   works.
5. **Back up saves before any feature writes to them**
   (`%LOCALAPPDATA%\FarFarWest\Saved\SaveGames`). Restore originals after
   testing.
6. **Keep the module isolation.** New features are optional modules loaded
   through `loadOptional` in `main.lua`, so a missing or broken module never
   takes down the core menu. If a module is `nil`, the tab must show the
   reason string from `stateWithReason` instead of erroring.
7. **Preserve existing behaviour.** Existing tabs, button ids, hotkeys
   (Insert/F8 menu, N Noclip, H Combat Noclip, J Teleport - the last three
   are rebindable in the SETTINGS tab for Noclip/Combat Noclip and the
   TELEPORT tab for Teleport, stored in `config.txt`), `RESET ALL CHEATS`
   coverage and the version-free menu header. F8/F9/F10/F11/F12 and Insert
   are taken (menu, UE4SS console, common screenshot keys).
8. **Version bumps:** `local VERSION = 'x.y.z'` in `main.lua`, plus
   `CHANGELOG.md`, `README.md` and a `TEST-EVIDENCE.md` section. The menu
   itself shows only the tested game build (`FAR FAR WEST 0.4.0.2`), not the
   mod version, so tab screenshots stay valid across releases.
9. **Co-op with friends (host or guest) is supported (v0.5.10+).** God Mode
   and Drop Loop are no longer gated on `isHost`; the only co-op wording is
   the small friends-only note in SETTINGS/ABOUT. Self Revive is an
   automatic COMBAT toggle and also runs as God Mode's safety revive while
   God Mode is ON (so guests stay alive when the host applies damage).
   The **PLAYERS** tab (v0.5.11, expanded v0.5.14) lists session players and lets you act on a
   selected friend through Server RPCs on your own PlayerState
   (`F_SetActorLocRot_Server`, `F_HealPlayer_Server`, `F_RevivePlayer`,
   `F_DamageActor_Server`, `F_SpawnActor_Server`, `F_SpawnJoker_Server`);
   live-verified as a guest, including AUTO REVIVE. Keep `Players.tick()` in
   the 300 ms loop and call `Players.resetAll()` from RESET ALL CHEATS.

## Fast path: add or debug a feature

1. Read `docs/DEVELOPING.md` and skim `OutlawMenu/Scripts/DropLoop.lua` top to
   bottom (about 470 lines; the cleanest complete module).
2. Write or extend a module `OutlawMenu/Scripts/<Name>.lua` that returns `M`
   with `M.state()` (plain table including `available`), mutators returning
   `true, message` or `false, message`, `M.tick()` if it needs a loop, and
   `M.resetAll()` if it has state to reset. Log with `U.log('[Name] ...')`.
3. Wire it into `main.lua` (five places: `loadOptional`, `S.<Name> =`,
   `buildModel` via `stateWithReason`, the tab UI in `layout`, actions in
   `handleAction` via `moduleCall`, a guarded loop in `start()` if needed,
   and `resetCheats`).
4. Test it in game with DevTest (`docs/TESTING.md`): write a command to
   `ue4ss/Mods/OutlawMenu/test-command.txt` and read `ue4ss/UE4SS.log`.
5. Update `README.md` (feature + how it works), `CHANGELOG.md` and
   `TEST-EVIDENCE.md` with what you verified.

## Verify before you claim anything

- **Syntax:** `luac -p OutlawMenu/Scripts/*.lua` (UE4SS embeds Lua 5.4) or any
  Lua 5.4 parser. There is no automated test suite.
- **Startup log** in `<FarFarWest>\Binaries\Win64\ue4ss\UE4SS.log`: lines
  prefixed `[OutlawMenu]`, including `Outlaw Menu vX.Y.Z loaded...`. Runtime
  errors are logged as `[OutlawMenu] ERROR [<key>] <message>` (throttled per
  key) and usually also appear in the menu's status line.
- **DevTest:** every command is logged as `[OutlawMenu] DevTest command: <cmd>`
  followed by its result lines (`DIAG ...`, `[DropLoop] ...`, etc.).
- **State dumps:** `state`, `dropstate`, `espstate`, `rapidstate`,
  `ammostate`, `combatstate`, `players`, `playersprobe`, `read`, `invdump`
  show the live state as the mod sees it.

## What this repository does not contain

- The maintainer's probe notes and research logs. Script comments may cite
  `research/...` files; those are not published. The durable findings are in
  `docs/REFERENCE.md` ("How each feature works"), `CHANGELOG.md` and `TEST-EVIDENCE.md`.
- A packaging script. Official zips are assembled from `OutlawMenu/` plus the
  UE4SS runtime and the installer scripts (see `docs/DEVELOPING.md` →
  "Packaging"); the latest built zips are on the GitHub Releases page.
- The game or UE4SS binaries. Use the WithUE4SS release archive: it bundles
  UE4SS v3.0.1-1183 with the `UE4SS-settings.ini` and signatures validated for
  Far Far West 0.4.0.2 (CL 5353).
