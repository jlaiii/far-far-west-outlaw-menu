# Outlaw Menu v0.5.33 — test evidence

**Date:** 1 January 2027 (late evening)  
**Mod:** Outlaw Menu v0.5.33 — Explosive Bullets, Unlimited Jump, Noclip camera polish, PLAYERS co-op fix, UE4SS wrapper comparison safety  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4, 2560×1440, 75 FPS cap  
**Tools used:** DevTest bridge (`tools/DevTest.lua` + `tools/devctl.py`, dev-only, not shipped), real mouse/keyboard injection scripts in `%TEMP%` (`ff_stress_31.py`, `ff_spam_31.py`, `ff_ultra_spam.py`), real public co-op sessions (as guest), screenshots in `%TEMP%`.

## Verified live (v0.5.33 dev build, 2027-01-01 ~22:20–23:10 local)

- **Explosive Bullets (Woodlands mission, dev):** `bullets:small` → one shot (ammo state mag 10/10 → 9/10) logged `ExplodingHat: Explosive Bullets SMALL BLAST ON`, `Explosive Bullets SMALL BLAST: shot blast at look trace`, `explosions use game F_Explosion_Server ('explosionFire1_noPuddles')`, `SMALL blast x18 at 6181 -30358 1548`; `bullets:nuke` → next shot (mag 9 → 8) logged `Explosive Bullets NUKE: shot blast at look trace`, `NUKE x1 at 6178 -30392 1666`; `bullets:off` clean. Diagnostics after: 75 FPS, avg 13.33 ms, max 14 ms, hitches 0, errors 0, 0 crash dumps.
- **Unlimited Jump (dev lobby):** `cheat:unlimitedJump` ON → `Unlimited Jump: ON (jump again while in the air)`, `jumpsLeft` refilled to 9; real Space presses mid-air raised Z 342.7 → 437.2 → 546.2 while `jumpsLeft` stayed 9; OFF restored normal single jumps; 0 errors.
- **Noclip camera (Woodlands mission, dev):** before fix the freecam spawned +100 cm forward and had PPW 0; after fix freecam spawns at camera location (distance-from-pawn 82.0 = camera height), freecam camera copies player camera PP (log `freecam post-process matched to player camera`, fallback `disabled (PPW 0)`), probe showed FOV 109.99, focal 8.318, PPW 1.0 constant across enter and exit; hidden original pawn restored on exit (`SetActorHiddenInGame(false)`); entry frames show identical view/zoom to the gun view. Remaining: ~2 game-native blurred transition frames + weapon draw animation on exit (engine-driven, not mod).
- **COMBAT UI (2560×1440, real F8 + mouse clicks):** opened menu with real F8, clicked COMBAT tab (953,324) → `action tab value=combat`; screenshot `%TEMP%f-v0533-combat-ui.png` shows 15 toggles in 8 rows (`Explosive Bullets: OFF`, `Unlimited Jump: OFF`) and the moved ACTIONS grid. Real clicks on Explosive Bullets (1600,672) twice → `SMALL BLAST ON` then `NUKE ON`; Unlimited Jump (953,717) → `Unlimited Jump ON`; screenshot `%TEMP%f-v0533-combat-on.png` shows both highlighted and footer `Unlimited Jump: ON (jump again while in the air).`
- **Profile persistence:** DevTest `modsave` wrote `config.txt` with `cheats.toggles.unlimitedJump=1`, `explodingHat.bulletMode=nuke` at top level and in `profile.1.settings.*`.
- **PLAYERS co-op fix — real public session (guest, Desert mission, host OnlyDota2):** PLAYERS state showed 2 players, selected friend OnlyDota2 with real name/health/distance. `playersprobe` showed both PlayerStates with `GetPawn()` returning valid `BP_Player_C` actors. Real mouse click **HEAL TO FULL** (1770,553) → `action playerAction value=heal target=BP_PlayerState_C ...` + `[Players] heal OnlyDota2 +10 via F_HealPlayer_Server`; panel updated Health 84 → 100 and button disabled (`%TEMP%f-v0533-players-heal.png`). DevTest `playeract:heal` earlier healed host 84 → 100 (confirmed in next state read); `playeract:teleport` → `[Players] teleport to OnlyDota2 ok`, `Teleported to player OnlyDota2. (26557.2, -5706.2, 716.3)`; `playeract:dropGold` → `dropped 3 Gold at OnlyDota2` (pickup count 5); `playeract:spin` → `spin OnlyDota2 yaw=136`; `playeract:freeze` in lobby → `buff frozen applied to shrek fan23 via F_AddBuff_Server (pawn:ok)`. A second public session (host shrek fan23, Saloon lobby) verified `players` state `count=2 others=1 selected=shrek fan23 status=lobby`, `playeract:gift` → `gift pack at shrek fan23: gold=2 souls=2 uranium=2`, `spin`, `freeze`.
- **Stale-pawn bug reproduced before fix:** after the host died/respawned, `BP_Player_C_2147472791` stayed in the level at `loc=(0,0,0)` with `localPlayerState` = host PS while the new pawn `BP_Player_C_2147472019` was at `(26131,-5588,563)`; `players` showed `OnlyDota2 ... dist=?` and `playeract:gift` returned `Could not read OnlyDota2's position.`; on a later tick `bring` still sent a move and `heal` worked. Fix in `Players.lua` `pawnMap()`/`buildSnapshot()` (GetPawn ownership + ranking) prevents selecting stale origin pawns.
- **UE4SS userdata `__eq` crash:** DevTest `playerarrayprobe` crashed UE4SS (`crash_2027_01_01_22_42_24`, `22_44_49`, `22_51_21`, `UE4SS.dll` AV in `push_multicastsparsedelegateproperty+0x6ae` / `call qword ptr [rax+58h]`) when comparing two different `RemoteUnrealParam`/actor userdata with `==`/`~=`. `Util.unwrap` now uses `rawequal`; `playerarrayprobe`/`playersprobe`/`players` then ran cleanly with no dumps.
- **Stress — full spam suite (`ff_spam_31.py`, 23:05:11–23:07:06 local, v0.5.33 dev build with new actions included in the action pool):** bridge storm 350 cmds, open/tab/close 30×, 80-edit burst, real input flood 14 s (123 events), 250-cmd burst + triggers, real input flood 10 s (90 events) → **845 commands, p50 9 ms / p95 21 ms / max 31 ms, 0 failures, 0 ERROR lines, 0 new crash dumps**; diagnostics 76.1 FPS, avg 13.14 ms, max 18.00 ms, hitches 0, Lua memory 12082.8 KB, errors 0, slow module ticks 0.
- **Stress — ultra input spam (`ff_ultra_spam.py`, 23:07:22–23:09:40 local):** 1,500 rapid real clicks across RESOURCES, 80 rapid F8 toggles, 400-click XP Tickets +1K mash, 400-click all-14-tab mash, fastsaloon attempt while menu open (stayed in lobby because the click storm had started freecam; expected dev limitation), 12 s saloon click flood (350 events) → alive, 0 new crash dumps, 0 bridge failures, 0 ERROR lines; diagnostics 73.8 FPS, avg 13.55 ms, max 67.00 ms, 1 frame hitch >=50 ms (67 ms, during the world/click storm), errors 0, slow module ticks 0.
- **Spawn Jetpack (MOVEMENT → SPAWN JETPACK, added at user request, verified via DevTest bridge only — no real mouse/keyboard):** offline lobby, menu opened with bridge `open`, `tab:movement`, `trigger:jetpack-spawn` → `action jetpackSpawn value=nil`, `[Jetpack] spawn requested via AC_PlayerItems.F_SpawnItem (equipped=itemJetpack)`; the Jetpack appeared equipped in the player's hands (screenshot `%TEMP%\ff-v0533-jetpack-spawn.png`, `%TEMP%\ff-v0533-jetpack-spawn2.png`) and `trigger:jetpack-toggle` logged `equipped jetpack detected: itemJetpack` + `takeoff momentum blend disabled` + `ON`. Second trigger returned footer `Jetpack is already in your hands.` and `actors:BP_Item_Jetpack_C` stayed `matched=1` (duplicate guard). In a Woodlands mission (`devctl.py mission`): fresh spawn worked (`spawn requested via AC_PlayerItems.F_SpawnItem (equipped=itemJetpack)`, `actors:BP_Item_Jetpack_C matched=1 liveActors=2964`) — jetpack class is loaded in both lobby and mission. `Jetpack.spawn` uses `StaticFindObject('/Game/Items/BP_Item_Jetpack.BP_Item_Jetpack_C')`; no LoadAsset/AssetRegistry loading (dev probes of LoadAsset/GetAsset crashed UE4SS and were removed from DevTest).
- **Clean build / install / clean launch (v0.5.33):** `tools\build-release.ps1 -SkipDesktop` → PASS on mod files (34 = 31 scripts + enabled.txt + 2 licenses), docs (incl. `docs/REFERENCE.md`), installer scripts + START-HERE, WithUE4SS loader core (18 files), no helper/config/log/crash artifacts. Clean install via `release/install-outlaw-menu.ps1 -SourceDir release/build-full -GameWin64 ... -SkipLaunch -NoPause` → exit 0, `SUCCESS! Outlaw Menu v0.5.33 is installed.`, backup `Win64\OutlawMenu-Backups\20270101-233018`; live folder = 31 scripts, `enabled.txt` `OutlawMenu v0.5.33`, `licenses/`, no `DevTest.lua`, no `config.txt`. Save files restored from `%TEMP%\ffw-save-backup-20270101-1400` (Gold 9,999,999, Souls 10,000, etc.), crash dumps removed. Clean launch `steam://rungameid/3124540` 23:30:31: `session start v0.5.33 2027-01-01 23:30:31`, `mod profiles: no saved options yet...`, `Outlaw Menu v0.5.33 loaded`, `startup toast shown: Outlaw Menu v0.5.33 loaded` 23:30:38, `startup toast hidden after 15 s` 23:30:53, 0 ERROR lines, 0 crash dumps, menu closed. Final reinstall from the final build: backup `Win64\OutlawMenu-Backups\20270101-233128`, clean launch 23:31:37 (`session start v0.5.33`, `Outlaw Menu v0.5.33 loaded`, toast shown 23:31:43 / hidden 23:31:58, 0 ERROR lines, 0 crash dumps, menu closed). Final v0.5.33 ZIPs were rebuilt after docs/evidence were finalized; final sizes/SHA-256 are in `HANDOFF.md`, `nexus-upload/UPLOAD-CHECKLIST.md` and `release/dist/SHA256SUMS.txt`.
- **Publication (2027-01-01 ~23:40 local, after explicit user approval):** v0.5.33 published to GitHub (`main`, Release `v0.5.33` with both ZIPs + `SHA256SUMS.txt`, GitHub Pages rebuilt showing v0.5.33) and Nexus Mods page 153 (Version `0.5.33`, description updated from `nexus-upload/DESCRIPTION.bbc`, both files updated with the old v0.5.32 files archived into Previous files; v0.5.32 ZIPs copied to `nexus-upload/archive-v0.5.32/`). Commit hash, ZIP SHA-256 and Nexus scan status are recorded in `HANDOFF.md` and `nexus-upload/UPLOAD-CHECKLIST.md`.

- **Jetpack panel UI (2560×1440 screenshot):** JETPACK DELUXE toggle (224 px), new **SPAWN JETPACK** button (156 px, id `jetpack-spawn`, action `jetpackSpawn`) right beside it, Cruise Speed label/controls fit in the same panel; footer messages `Jetpack spawned.` / `Jetpack is already in your hands.`.
- **Unlimited Jump boot noise fix:** guarded the 150 ms/50 ms re-apply logs when no local pawn exists; startup with Unlimited Jump saved ON no longer logs `No local player is ready.` every 5 s at the title screen.

## Outlaw Menu v0.5.32 — test evidence

**Date:** 1 January 2027 (evening)  
**Mod:** Outlaw Menu v0.5.32 — stress/crash hardening, Mod Profiles, skin/mount/title unlocking, Max Upgrade Points labeling  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4, 2560×1440, 75 FPS cap  
**Tools used:** DevTest bridge (`tools/DevTest.lua` + `tools/devctl.py`, dev-only, not shipped), WinDbg `cdbX64.exe` (installed via `winget Microsoft.WinDbg`), custom minidump string scan, real mouse/keyboard injection scripts in `%TEMP%` (dev-only).  
**Crash evidence copies:** `%TEMP%\ff-crash-evidence-v0531\` (`crash_2027_01_01_21_12_20`, `21_34_31`, `21_39_21`, `21_40_39`, `21_41_47` + UE4SS/actions logs).

## Crash investigation (user goal: "spam it, try to crash it")

1. **Spam reproduced real crashes** in v0.5.31: two dumps during bridge/real-input storms (21:12, 21:14), then deterministic reproducers: rapid F8 toggling + mixed click storms crashed after ~11–15 open/close cycles (`UE4SS.dll+0xC77550`/`+0xC77C38`/`+0xC781E9`, AV inside UE4SS Lua/property code). cdb stacks: `LuaMadeSimple::process_lua_function` → `LuaType::push_structproperty/push_uint32property` → crash; and `LuaType::auto_construct_object` (StaticConstructObject) → `UObject::HasAnyInternalFlags` → crash.
2. **Root causes found:**
   - `Util.unwrap` called `:get()` on all userdata. Dump strings showed thousands of caught UE4SS errors: `Util.lua:14: attempt to call a TrivialObject value (method 'get')`, `handle_unreal_property_value: Was unable to retrieve property 'Get' mapped to 'UserDefinedStruct /Game/Items/Assets/S_ItemDatas.S_ItemDatas'` / `S_PlayerRuntimeStats`. Probe: inventory rows are `LocalUnrealParam:` userdata whose `:get()` works and returns the real row `UScriptStruct`; `AActor:`/`UObject:`/`UScriptStruct:`/`TArray:`/`UFunction:` userdata do NOT support `:get()` or `ToString()`; `FNameUserdata:`/`FText:` do support `ToString()`.
   - Keybind callbacks (`RegisterKeyBind` F8/Insert/F2/mouse/letters) called `ExecuteInGameThread` and ran full menu render/actions inside the callback; log showed `UFunction expected 1 parameters, received 2` (SetBackgroundColor), `[Lua::Registry::get_function_ref] Ref was not function`, then the VM crash.
   - Normal menu close detached the UMG host; repeated rebuilds called StaticConstructObject after widget-tree GC while Lua still held wrappers.
3. **Fixes:** param-wrapper-only `U.unwrap`; safe `U.text`/`U.safeString`; keep host attached hidden on normal close; input callbacks only flag/queue intents and the 33 ms menu loop executes them.

## Verified live (v0.5.32, 2027-01-01 ~21:20–22:10 local)

- **Idle baseline with heavy cheats ON (Infinite Ammo, Rapid Fire, No Recoil, No Reload, Infinite Dash, No Spell CD, Weapons & Spells Anywhere, God, Self Revive, Aimbot+ESP+Magic Bullet):** 45 s menu closed + 30 s menu open — alive, 0 dumps, 0 errors.
- **F8 storm reproducer (previously crashed at ~11–15 cycles):** 7 rounds × 240 F8 presses at ~42 ms (24 ms gaps) → **145 menu open/close cycles**, 0 crash dumps, 0 ERROR lines, 0 `input-queue` errors.
- **Mixed reproducer (previously crashed round 4):** 29 rounds of (open + tab combat + 220 rapid real clicks + 20 bridge `state` commands + 12 real F8 toggles) → game alive, 0 dumps, 0 errors.
- **Full spam suite (`ff_spam_31.py`) on the v0.5.32 build (2027-01-01 22:04–22:06 local):** bridge storm 350 cmds, open/tab/close loop 30×, 80-edit burst, real input flood 14 s (124 events), 250-cmd burst + triggers, real input flood 10 s (90 events) → **845 commands, p50 2 ms / p95 20 ms / max 29 ms, 0 failures, 0 ERROR lines, 0 new crash dumps**; diagnostics 75.0 FPS, avg 13.33 ms, max 14 ms, hitches 0, errors 0, slow ticks 0.
- **Profiles (DevTest + real input):**
  - Fresh config → `profiles count=1 active=1 selected=1 default=nil input=Default`.
  - `SAVE CURRENT` → `profile saved: Default (config.txt)`, config.txt `profileVersion=2`, `profile.count=1`, per-profile sections written.
  - `Infinite Ammo ON` + save on Default; `NEW Chill` (copied current), `God ON` + save Chill; `profiles` → count=2, `input=Chill`; `<` selects Default; `LOAD` → `saved mod profile loaded: ...`, state `god:off, infiniteAmmo:on`.
  - `RENAME Raid`, `NEW AllOut`, `Rapid Fire ON`, `Infinite Dash ON`, save, `SET AS STARTUP DEFAULT` → `default=3`; selecting Chill + `DELETE` → count=2, default re-indexed to 2, selected AllOut.
  - **Restart with default set:** startup log `startup profile: raid nix (startup default)`; state `god:off, infiniteDash:on, infiniteAmmo:on, rapidFire:on`.
  - **Real mouse/keyboard typing:** clicked the name box at (1603,424) on 2560×1440 → `focused=profileName`; Ctrl+A + typed `Raid Nix` (real key events, includes N/J/H-range letters) → `inputtext profileName=raid nix`, noclip stayed `active=false` (hotkeys suppressed while typing); clicked RENAME (1601,553) → `profile renamed: AllOut -> raid nix`, `focused=nil`, input restored to new name.
  - **Legacy migration:** wrote a v0.5.31-style config (`profileVersion=1`, `cheats.toggles.god=1`, `cheats.toggles.infiniteAmmo=1`, `aim.fov=40`, `noclipSpeed=8`) → log `legacy saved settings migrated to profile "Default" (startup default)`, `startup profile: Default (startup default)`, state `god:on, infiniteAmmo:on`.
- **Cosmetics (CHARACTER tab, real clicks at 2560×1440):**
  - Browsing: `<`/`>` on all 3 lists works: `3/37 Anvil`, `2/7 Rodulph`, `2/40 Bottomless Pit`.
  - `UNLOCK ALL SKINS` ON → `[DataTweaks] character skins unlocked (37 rows, 53 edits)`; OFF → `character skins restored (222 fields)`.
  - `UNLOCK ALL MOUNT SKINS` ON → `7 rows, 7 edits`; OFF → `restored (21 fields)`.
  - `FREE TITLES` ON → `free titles applied to 40 rows`; OFF → `restored (160 fields)`.
  - Screenshots: `%TEMP%\ff-v0532-character.png`, `%TEMP%\ff-v0532-settings.png`.
  - Not visually confirmed inside the game's own customization/title screens (DataTable edit + restore verified; UI claim flow not driven).
- **Max Upgrade Points:** renamed `stats60` toggle (`MAX UPGRADE POINTS`) — not re-driven in the saloon upgrade screen in this session; the underlying `tickStats60` patch logic is unchanged from v0.5.31 (where it was verified in earlier docs).
- **Not re-tested this session:** mission stress run (the dev fastmission harness could not enter a mission after earlier lobby Noclip tests left the lobby pawn as `BP_Player_C`; in-lobby reproduction suites above were used instead), co-op/online (single client), upgrading skins in the game menu.

- **Clean build/install/launch (v0.5.32):** `tools\build-release.ps1 -SkipDesktop` → PASS on mod files (34 = 31 scripts + enabled.txt + 2 licenses), docs, installer scripts, UE4SS core; zips in `release\dist` (`OutlawMenu-v0.5.32-WithUE4SS.zip` 21,975,324 B `96E7F5BD…`, `OutlawMenu-v0.5.32-ModOnly.zip` 13,234,873 B `0BF702F9…`). Clean install via `release/install-outlaw-menu.ps1 -SourceDir release/build-full ... -SkipLaunch -NoPause` exit 0 (live backup `Win64\OutlawMenu-Backups\20270101-220711`); live folder = 31 scripts, `enabled.txt` `OutlawMenu v0.5.32`, `licenses/`, no `DevTest.lua`, `config.txt` removed. Save restored from `%TEMP%\ffw-save-backup-20270101-1400`. Clean launch `steam://rungameid/3124540` 22:07:23: `session start v0.5.32 2027-01-01 22:07:23`, `mod profiles: no saved options yet (open SETTINGS > MOD PROFILES and click SAVE CURRENT)`, `Outlaw Menu v0.5.32 loaded`, `startup toast shown`, 0 ERROR lines, 0 crash dumps; menu closed.
- **Publication (2027-01-01 ~22:15 local):** GitHub `main` commit `bd7f5fe9056da7311358962f603744be29f4375c` (20 files), Release `v0.5.32` with both ZIPs + `SHA256SUMS.txt`, Pages built for `bd7f5fe` (live site shows v0.5.32); Nexus page 153 Version `0.5.32`, new short description (156/350) + rewritten full description saved, Main `Outlaw Menu v0.5.32 - With UE4SS (Recommended)` updated (10:15 PM, 21.0 MB, scan cleared/downloadable), Optional `Outlaw Menu v0.5.32 - ModOnly (For Existing UE4SS)` updated (10:18 PM, 12.6 MB, old v0.5.31 files archived into Previous files); virus scan cleared for both files (~22:23 local, green checks + download buttons). Public description header re-pasted once to fix missing spaces between the three intro lines (now three clean lines) and saved.

# Outlaw Menu v0.5.31 — test evidence

**Date:** 1 January 2027  
**Mod:** Outlaw Menu v0.5.31 (freeze / stutter / resource-edit stability pass after a user report)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**User report (source):** Nexus Mods page 153 posts — Pear2Rahna, 01 Jan 2027 10:41 (viewed in the logged-in Firefox window): *"Game would randomly freeze after installation and after changing the value in resources"*. No GitHub issues (`/issues` empty) and no further detail in the thread.  
**Scope:** background/idle work and resource-edit stalls; no new features, tabs, actions or button IDs; 31 scripts; 14 tabs.

## What was found (code audit + live profiling)

- `main.lua` registered 18 independent `LoopInGameThreadWithDelay` chains plus a per-frame `LoopInGameThreadAfterFrames` loop that called diagnostics-wrapped `Jetpack.update` / `AutoBhop.update` every frame even when off and allocated a closure each frame.
- `Diagnostics.tick` (5 s) built a snapshot by calling every module's `state()` on the game thread (inventory `ForEach` walks in `PlayerProgress.state`, `FindAllOf` scans in `Players.state` / `World.state`, `FindFirstOf` lookups), plus a file write.
- While the menu was open, `updateVisible` rebuilt every module's state and re-rendered all UMG widgets twice a second (`updateVisible` → `renderMenu` → `buildModel`; CanvasView's `model == lastModel` check could never match a fresh table).
- `Util.log` opened, appended and closed `actions.log` for every line; startup ran `io.popen('dir ... crash_*.dmp')` (spawns `cmd.exe`) synchronously during mod load.
- Resource / Progress / Gold / Souls edits synchronously ran (inside the click): multiple inventory `ForEach` walks, native `F_GetAmountFromInventory` verifications, `gi:F_ForceSave()`, `Hud.refresh` (full HUD widget-tree walk + 11 reflected update calls) **and** `Hud.refreshProgress` (another tree walk + 8 calls), then a full menu rebuild — guaranteed multi-frame hitches, worse on slower disks/CPUs, and repeated on every rapid click.
- `DataTweaks` re-resolved every row field name with `ForEachProperty` per row/field on Unrestricted Jokers toggle (~220 ms).
- Rejected as causes for this report: no `ForEachUObject` / `NotifyOnNewObject` / delayed-callback storms in shipped scripts; all `while` loops are bounded; `MousePanel` F_ChildClick hook is inactive (`externalClicks = true`).

## Fix summary

- 18 timers → 8 per-cadence schedulers (33/50/100/150/200/300/500/1000 ms), each task still pcall-isolated; per-frame loop skips disabled features (`Jetpack.isEnabled`, `AutoBhop.isEnabled`, active checks) and allocates nothing.
- Diagnostics: 10 s interval, precomputed wrapper labels, new `Frame hitches (>=50 ms)` line; state caches (`PlayerProgress.state`, `Players.state`, `World.state` 1.25 s; World atmosphere miss cache 8 s; Cheats pawn-fallback miss cache 0.5 s; SelfRevive game-state cache 1 s; HUD stats-widget cache 1 s validated).
- `renderMenu` deep-compares the built model with the last rendered one and skips the UMG render when unchanged; actions/open force a redraw; `openMenu` no longer refreshes the game HUD.
- Resource/Progress/Gold/Souls edits: `{ deferSave = true }` writes the runtime row only; profile pipeline (100 ms tick) debounces 0.30 s → calls game's `F_ForceSaveSmallDelay()` (non-blocking; fallback `F_ForceSave`) → one `Hud.refreshAll` pass → message `...; saved.` → save-object verification at +0.9 s (forced-save fallback). Flush immediately on menu close / world change. Bursts coalesce into one save + one HUD refresh.
- Click backlog guards: `clickPending` on left mouse; `scheduledActionPending` in `scheduleAction`.
- `Util.log` persistent append handle + `U.flushLog()` from the 100 ms tick (important lines flush immediately); startup crash-dump `dir` moved to the first scheduler tick.
- `DataTweaks.findProp` per-operation cache (~220 ms → ~17–19 ms).
- `VERSION = '0.5.31'`, `enabled.txt` = `OutlawMenu v0.5.31`.

## Results summary (v0.5.31, 2027-01-01 13:57–14:30 local, 2560×1440, 75 FPS cap)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — `tools/check_lua.py OutlawMenu tools` clean for all 31 scripts + DevTest (note: a temporary Lua 200-local limit error in `start()` during development was fixed by scoping the scheduler block and removing two dead helpers). |
| Baseline benchmarks (saloon, menu open) | **Pass** — v0.5.30 → v0.5.31: `renderMenu` 10.67 ms → 3.00 ms (unchanged-model skip), `Diagnostics.text()` 9.00 ms → 2.50 ms, `PlayerProgress.state` 6.67 ms → 0.00 ms (cached), `Players.state` 0.67 ms → 0.00 ms, `Hud.refreshProgress` 5.33 ms → 0.00 ms. `FindAllOf('Actor')` ~1.5–2 ms, `FindFirstOf` ~0 ms on this PC. |
| Mission idle (menu closed, Woodlands, 60 s) | **Pass** — FPS 75.0, avg 13.33 ms, max 16 ms, frame hitches ≥50 ms: 0, errors 0, slow ticks 0. |
| Mission menu open (30 s) | **Pass** — FPS 75.0, avg 13.33 ms, max 25 ms (open tick), hitches 0, errors 0, slow ticks 0. |
| Deferred save pipeline — single edit | **Pass** — `resource:xpTickets:add:100` → message `XP Tickets: 101600 -> 101700; saving...` → `profile save requested (deferred): moneyTicket=101700` → `profile save confirmed`. |
| Deferred save pipeline — burst | **Pass** — 5 edits in quick succession (XP Tickets +100 ×2, Fishcoins +100, Jingle Bells +100, Gold preset 100,800) produced **one** save request `moneyFishCoin=5800, moneyJingleBell=3811, moneyTicket=101800, moneygold=100800` → confirmed; footer shows `Gold set to 100,800; saved.` |
| Persistence across restart | **Pass** — restarted game: XP Tickets 103,400, Fishcoins 5,800, Jingle Bells 3,811, Gold 100,800; magic levels 99,000 (`maxAllMagic` batch save, one request with 6 keys → confirmed). |
| Close flush / UI triggers | **Pass** — edit then immediate `close` → `profile save requested (deferred, menu-close): moneyTicket=103400` → confirmed; 6 rapid `trigger:res-xpTickets-1` → six actions (+600), one save request `moneyTicket=102400` → confirmed. |
| Real mouse click (RESOURCES → XP Tickets +1K at 1326,707) | **Pass** — `action resourcePreset value=xpTickets`; value 104,400 → 105,400; footer `XP Tickets: 104400 -> 105400; saved.`; in-game top HUD refreshed to `105,400 XP TICKETS`, `10,300 SOULS`, `102,800 GOLD`, `3,811 JINGLE BELLS` (screenshots `%TEMP%\ffw31-menu.png`, `%TEMP%\ffw31-after-click.png`). 10 rapid foreground clicks (60–70 ms apart) → 5 accepted by the 0.20 s debounce (105,400 → 110,400) → one deferred save `moneyTicket=110400` → confirmed; F8 close → `menuUi=false lookIgnored=false moveIgnored=false`, mouse inactive; diagnostics FPS 75.7, avg 13.21 ms, max 31 ms, hitches 0, errors 0, slow ticks 0. |
| Mission edits | **Pass** — `presetGold:101000` in mission → deferred save confirmed; `resource:xpTickets:add:100` in mission refused (`Return to the saloon to edit permanent progress.`) with no HUD refresh or hitch. |
| Stress (mission, 3 rounds, 310 bridge commands + real F8/WASD/Space/clicks) | **Pass** — game alive, 0 failed commands, 0 new crash dumps, 0 `ERROR` lines; post-stress `mouseinfo`: buttons 43, active=false, hook=none; `diagnose`: `menuUi=false menuOpened=false special=false chatOpen=false lookIgnored=false moveIgnored=false shopOpen=false`. Hitches during stress came from explicit heavy toggles (see per-action profile); none from idle/resource paths. |
| Per-action hitch profile (mission, fresh session) | **Pass (with notes)** — open menu 14 ms / max frame 22 ms; all 14 tabs 10–18 ms / max frame 16–31 ms / 0 hitches; aimbot/ESP/magic/jetpack/autobhop/speedometer/autograb/weaponshop/aimfov/god/noReload/infiniteAmmo/freezeAi/world time/weather/noclipspeed/Gold presets ≤ 30 ms max frame, 0 hitches; `moreenemies:2` 80 ms (one-off, 87 ms hitch); `enemyIgnore` ON 89 ms (first-time field discovery); `unrestrictedjokers` improved 227/219 ms → 17/19 ms after the DataTweaks cache (188 rows; restore 1,316 fields). First-time ESP/Jetpack hook installs cost ~200 ms once per session (stress round 1). |
| Sustained feature-ON profiles | **Pass** — More Enemies x2 (16 s), Auto Grabber, Aimbot+ESP, No Friendly Fire, Self Revive, God Mode, Freeze AI, Enemies Ignore You, Speedometer, Jetpack, Auto Bhop, ADS FOV, Drop Loop, More Players 8, Weapon Shop (8–15 s each): max frame 14–21 ms, hitches 0, errors 0, slow ticks 0. |
| Diagnostics snapshot cadence | **Pass** — `diagnostics-last.txt` written every 10 s (`Frame hitches` line present); no slow ticks or hitches during 60 s idle despite 6 snapshots. |
| Save restore | **Pass** — pre-test save backup restored (`%TEMP%\ffw-save-backup-20270101-1400`): Gold 9,999,999, Souls 10,000, XP Tickets 101,100, Fishcoins 5,500, Jingle Bells 3,511; Blueprints/Quest Tokens 9,999,999; game files and game-generated backup saves untouched. |
| Clean install + clean launch | **Pass** — final package built with `tools\build-release.ps1` into a temp release dir, installed from `release\build-full` with `install-outlaw-menu.ps1 -SkipLaunch -NoPause`; clean launch via Steam: `session start v0.5.31`, `journal: crash detection active (no crash_*.dmp found in ue4ss folder)`, `[Diagnostics] installed: tracking 22 module tick(s)`, `Outlaw Menu v0.5.31 loaded`, startup toast shown → hidden after 15 s, `diagnostics-last.txt` 0 errors / 0 slow ticks / 0 frame hitches; no DevTest/config/test files in the live folder; real F8 open/close at the title screen verified cursor/mouse-look clean. |
| Publication | **Pass** — GitHub `main` (jlaiii/far-far-west-outlaw-menu) updated, tag/release `v0.5.31` with both ZIPs + `SHA256SUMS.txt`, Pages built; Nexus Mods page 153 updated to v0.5.31 with both files and changelog (hashes/verification in `nexus-upload/UPLOAD-CHECKLIST.md`). |
| Known untested | Online friends co-op / second client (single-client solo + lobby only, same as v0.5.30); original 4-player lobby crash trigger; post-mission cheat map-board buttons (unchanged from v0.5.30). |

---

# Previous release — v0.5.30 test evidence

**Date:** 1 January 2027  
**Mod:** Outlaw Menu v0.5.30 (crash-stability + input hardening patch after v0.5.29 publish)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** real crash triage + crash/input hardening (`WeaponShop`/native-UI input restore, unsafe object iteration removal, guarded callbacks, stale UMG recovery, idle work trim, bound-only hotkey callbacks, menu-closed mouse early-out, conditional ammo refill RPCs). No UI or feature changes from v0.5.29; 31 scripts.

## Crash triage (v0.5.29, 2027-01-01 06:29:18 local)

- **Dump:** `ue4ss\crash_2027_01_01_06_29_18.1406108.dmp` (38,384,570 B) — `EXCEPTION_ACCESS_VIOLATION` read at `0x2ba000279` from `UE4SS.dll+0xc77550` (`luaH_get` table lookup; same offset as the 2026-12-29 06:23 crash). Exception context: `Rax/Rbx=0x2ba000270`, `Rdi=0x1c918957950`, `Rip=0x7ffa4e867550`.
- **Mod diagnostics at 06:29:14:** uptime 943 s, FPS 75.0, Lua memory 3308 KB, `Errors since start: 0`, `Slow module ticks (>=50 ms): 0`, 22 tracked ticks; `NoFriendlyFire hooked=false`, `Jetpack on=false`, `ExplodingHat mode=off`, `WeaponShop` closed; game in `L_Lobby` with 4 players (Sentry event `4d023f62…`: `net.players=4`, `net.map=L_Lobby`, session started 12:27:11Z).
- **Last logged actions (UE4SS.log):** COMBAT toggles No Reload / No Recoil / Rapid Fire / Infinite Ammo / Infinite Dash ON (06:27:51–58); menu close 06:27:58; Combat Noclip ON/OFF 06:28:21–25; menu opens PLAYERS, `freezeHold` chaosgod55 ON/OFF 06:28:33/35, close 06:28:37; WeaponShop open/close ×4 06:28:52–06:29:00; Combat Noclip ON/OFF ×2 06:29:07–13; teleport-to-look ×4 06:29:14.020, 14.420, 15.567, 16.153; crash 06:29:18.47 (~2 s later). No Lua errors/ERROR lines in log; no Windows Application Error event.

## Crash triage (v0.5.30 development dumps, 2027-01-01 06:53–08:00 local)

- **`crash_0653.dmp` + `crash_0705.dmp`:** both in UE4SS Lua/UFunction wrapper paths (`ForEachUObject` trampoline `UE4SS+0x31bff0` → `push_object` → UFunction wrapper; 0705 direct `luaH_getint` on `BP_Manager_Fishes_C:OnFailed`). `MoreEnemies.tick()` used `ForEachUObject` every 2 s and `ExplodingHat` had `NotifyOnNewObject` registered. Fixed by deleting `ForEachUObject`/`FindAllOf('Object')`/`NotifyOnNewObject` from shipped scripts.
- **`crash_0736.dmp`:** game-exe access violation at `FarFarWest-Win64-Shipping.exe+0x15a53d1` (`cmp eax,[rdx+0x38]`, rdx=0) 8 ms after `tab:settings` during menu render in `L_Map_Canyon`; stale pooled UMG widget passed to a UFunction after a native UI transition. Fixed by CanvasView/MousePanel validity checks + one-time rebuild; identical seed-33 stress sequence re-ran in Woodlands and Canyon without a dump.
- **`crash_0800.dmp`:** `UE4SS.dll+0xc77550` in `luaL_traceback → pushglobalfuncname → findfield → luaH_next` while tracing an uncaught callback error in Lobby (real W/S/click after freecam Noclip with menu open). Fixed by plain-`pcall` guarding every external callback boundary (`RegisterKeyBind`, `RegisterHook`, delayed/frame loops, Noclip guard/retries) and removing `debug.traceback` handlers; errors are logged via throttled `reportError`. Seed 22 saloon plus 20+ additional rounds ran without a dump or `[Lua::call_function]` error.
- **Evidence kept outside the repo:** `%TEMP%\ff-crash-evidence\` (`crash_0653/0705/0736/0800.dmp`, matching `UE4SS-*.log`); not shipped.

## Results summary (v0.5.30 development, 2027-01-01 07:30–08:25 local)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass (dev)** — `check_lua.py OutlawMenu` clean after all script edits; final release syntax check runs before build. |
| WeaponShop / menu input | **Pass** — real F2 open→close with menu open, F8 close: `[WeaponShop] input restore (shop-close): ... special true->false`, `menu closed`; diagnose `visible=false cursor=false menuUi=false special=false lookIgnored=false shopOpen=false`. Real F8/F2/menu click orders verified in Canyon. |
| Native UI transition | **Pass** — native pause menu open → F8 menu open → F8 close → click Resume: `input recovery active: native UI closed after menu close`, diagnose clean (`cursor=false menuUi=false special=false lookIgnored=false`); WeaponShop open/close + world change + shop→menu→close tested. |
| UMG stale-widget fix | **Pass** — Seed 33 Canyon settings-tab render (crash_0736 trigger) and all 14 tabs cycled 3× with menu open; no `TrivialObject` error, no crash, 255 pooled buttons. |
| Key capture / rebind | **Pass** — settings `rebindNoclip` → real `K`: `noclip hotkey set to K`, `config.txt noclipKey=K`, captureKey=false; real `L` ignored; real `K` toggled Noclip; capture again → real `N`: restored `noclipKey=N`; capture then real mouse click: `Noclip key change cancelled.` captureKey=false. |
| Hooks / toggles | **Pass** — Jetpack `Character:LaunchCharacter hook active` + real Space jump (`calls=1`, OFF), NoFriendlyFire hooks active + ON/OFF, ExplodingHat SMALL/NUKE/OFF, MoreEnemies x10 applied to 34 objects / restored 102 fields, AutoGrab ON/OFF, Speedometer ON/OFF, save settings, Magic Bullet both hooks registered + 6 real shots fired + OFF, ESP + aim assist ON/OFF; no errors. |
| Stress (post-fix code) | **Pass** — Canyon seed 33 (8 rounds), Canyon seed 46 (8 rounds), Woodlands seed 33 (10 rounds) & 44 (8 rounds), Lobby/saloon seeds 22, 23, 45 (8 rounds each): all alive, `input_bad=[]`, no new crash dumps, no `ERROR` / `stack traceback` / `[Lua::call_function]` lines. Harness now aborts after 3 consecutive command timeouts. |
| Multiplayer-lite | **Pass (single client)** — LAN lobby via fastboot/fastsaloon, More Players cap cycling 4/6/8/OFF, PLAYERS tab with local player, input recovery after native pause. True online friends co-op and the original 4-player crash trigger not tested (no second client/account). |
| Known untested | Online co-op/friends session, real 4-player lobby, post-mission cheat map-board button click path (cursor/hover present but buttons inert after forced `endgame`; pause-menu clicks worked normally). |
| Clean install | **Pass** — built v0.5.30 in a temp release dir (`tools/build-release.ps1`), then installed `release/build-full` via `install-outlaw-menu.ps1 -SourceDir ... -GameWin64 ... -SkipLaunch -NoPause` over a cleaned live folder (DevTest/config/logs/actions/diagnostics/crash dumps removed). Installer printed numbered steps 1 of 5–5 of 5, `Package: WithUE4SS (Recommended) - installs UE4SS + Outlaw Menu v0.5.30`, backup `Win64\OutlawMenu-Backups\20270101-082719`, `Verified Outlaw Menu v0.5.30`, `SUCCESS! Outlaw Menu v0.5.30 is installed.`, exit 0. Live `OutlawMenu` = 31 scripts + `enabled.txt` (`OutlawMenu v0.5.30`) + `licenses` only, `diff -rq` vs `build-full\ue4ss\Mods\OutlawMenu` empty. |
| Clean launch | **Pass** — launched via Steam: `session start v0.5.30 2027-01-01 08:27:33`, `journal: crash detection active (no crash_*.dmp found in ue4ss folder)`, `[Diagnostics] installed: tracking 22 module tick(s)`, `Outlaw Menu v0.5.30 loaded`, toast shown 08:27:34 and `startup toast hidden after 15 s` 08:27:49. `diagnostics-last.txt` at 16.2 s: FPS 75.0, `Errors since start: 0`, `Slow module ticks (>=50 ms): 0`, 22 tracked ticks; process responding; no `crash_*.dmp` and no `ERROR`/`CRASH` lines after session start. |
| Clean real input | **Pass** — clean title screen 2560×1440: real F8 open → real click COMBAT tab (966,323) → `action tab value=combat`; F8 close → `[MousePanel] hide done ... keepUi=true otherUi=true cursor=true menuUi=true lookIgnored=false err=nil`, `menu input release (menu-close): native UI open, leaving UI input`, `menu closed`. Screenshot `%TEMP%\ffw-v0530-clean-combat.png`. Title native UI keeps its cursor by design. |
| Publication | **Pass** — GitHub `main` pushed `f25e9615a691607766364997aa214726b262d3d4`; GitHub Release `v0.5.30` has both ZIPs + `SHA256SUMS.txt` with sizes/digests matching local files (ModOnly 13,204,351 B `64494c7e…`, WithUE4SS 21,944,802 B `90cd7347…`); `/releases/latest` = `v0.5.30`; Pages build `built` for `f25e961` and live site shows `Outlaw Menu v0.5.30` / `OutlawMenu-v0.5.30-WithUE4SS.zip`. Nexus Mods page 153: Version **0.5.30**, FILES **2** (`Outlaw Menu v0.5.30 - With UE4SS (Recommended)` 20.9MB, Main/Primary, file 397, downloadable; `Outlaw Menu v0.5.30 - ModOnly (For Existing UE4SS)` 12.6MB, Optional), description replaced with `DESCRIPTION.bbc` (3-step install + v0.5.30 LATEST UPDATES), both file descriptions updated to v0.5.30. Nexus virus scan: WithUE4SS available; ModOnly "Virus scanning is in progress" at last poll (Nexus-side). |

---

# Previous release — v0.5.29 test evidence

**Date:** 1 January 2027  
**Mod:** Outlaw Menu v0.5.29 (published 2027-01-01 — GitHub commit `859acf8bd0b81710aec0930f85a4f80ad46dcf9c`, Release `v0.5.29`; Nexus Mods page 153 v0.5.29)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** UI readability pass — global scaling for larger text/controls, header/footer cleanup, trimmed wording across all 14 tabs, larger PLAYERS buttons. No features, tabs, actions or button IDs changed; v0.5.28 behavior unchanged.

## Results summary (v0.5.29, 2027-01-01 06:00–06:08 local)

| Area | Result |
| --- | --- |
| Lua/Python syntax | **Pass** — `tools/check_lua.py OutlawMenu`: 31 scripts OK; `tools/check_lua.py tools`: `DevTest.lua` OK; `python -m py_compile tools/devctl.py` OK. |
| UI scaling | **Pass** — at 2560×1440 `uiScale = 1.35`, scene 1323×999 centered; body text ~17.5 px, section headers 20 px, title 35 px, tabs ~15 px. All 14 tabs captured in dev (`%TEMP%\ffw-v0529-{resources,progress,jokers,combat,aim,movement,character,world,mission,players,props,teleport,settings,about}.png` + contact sheet `ffw-v0529-sheet.png`); full-size COMBAT (`ffw-v0529-combat.png`), SETTINGS (`ffw-v0529-settings.png`) and PLAYERS (`ffw-v0529-players.png`, buttons/hints at 11 base px) checked for readability/overlaps — none found. |
| Scaled hit boxes | **Pass** — real mouse clicks on the scaled dev layout: COMBAT tab at (966,323) → `action tab value=combat`; `Enemies Ignore You` at (1497,576) → `action toggleCheat value=enemyIgnore` + `[Cheats] Enemies Ignore You ON`; F8 close → `[MousePanel] hide done sameMenu=true keepUi=false otherUi=false cursor=false menuUi=false lookIgnored=false err=nil`, `menu input release (menu-close): cursor false->false menuUi false->false lookIgnored false->false`, `menu closed`. |
| Installer UX | **Pass** — PowerShell parser OK; broken-package preflight exited 1 with `The Outlaw Menu package looks incomplete (missing: ...)` and `No game files were changed.` before touching the game. Batch launcher (`INSTALL-OUTLAW-MENU.bat -GameWin64 ... -SkipLaunch -NoPause`) from the temp release build showed numbered steps `1 of 5`–`5 of 5`, `Package: WithUE4SS (Recommended)`, kept `config.txt` and unrelated `TestOtherMod` UE4SS mod, backed up `20270101-061238`, printed `Verified Outlaw Menu v0.5.29` + `SUCCESS!` + `WHAT TO DO NEXT`, exit 0; ModOnly batch install exit 0 (backup `20270101-061241`); `DIAGNOSE-OUTLAW-MENU.bat -NoPause` exit 0 with `[OK]` checks and Desktop diagnostics + issue-report ZIP. BAT launchers no longer add a second pause; PowerShell owns the single close prompt. Interactive UAC/SmartScreen and double-click close prompt were not automated (batch file executed through PowerShell with args). |
| Clean install | **Pass** — final install run through the updated `INSTALL-OUTLAW-MENU.bat -GameWin64 ... -SkipLaunch -NoPause` from the temp `build-full`: numbered steps, `Package: WithUE4SS (Recommended) - installs UE4SS + Outlaw Menu v0.5.29`, `Backup saved to ...\OutlawMenu-Backups\20270101-061317`, `Verified Outlaw Menu v0.5.29`, `SUCCESS! Outlaw Menu v0.5.29 is installed.`, `WHAT TO DO NEXT`, exit 0. Live folder had `Scripts` (31 `.lua` scripts, no DevTest/test/config files), `enabled.txt` (`OutlawMenu v0.5.29`) and `licenses` only; `diff -rq` against the build's `ue4ss\Mods\OutlawMenu` was empty before launch. |
| Clean launch | **Pass** — `session start v0.5.29 2027-01-01 06:13:30`; `journal: crash detection active (no crash_*.dmp found in ue4ss folder)`; `[Diagnostics] installed: tracking 22 module tick(s)`; `Outlaw Menu v0.5.29 loaded`; `startup toast shown: Outlaw Menu v0.5.29 loaded (bottom-left, 15 s)` at 06:13:31 and `startup toast hidden after 15 s` at 06:13:46. `diagnostics-last.txt`: `Errors since start: 0`, `Slow module ticks (>=50 ms): 0`, 22 tracked tick functions, FPS 75.0, process alive/responding; no `crash_*.dmp`, no `ERROR`/`CRASH` lines after session start. |
| Clean real input | **Pass** — clean title screen at 2560×1440 after the final install: real F8 open → click COMBAT tab (966,323) → `action tab value=combat`; F8 close → `[MousePanel] hide done sameMenu=true keepUi=true otherUi=true cursor=true menuUi=true lookIgnored=false err=nil`, `menu input release (menu-close): native UI open, leaving UI input`, `menu closed`. Title native UI keeps its cursor by design. Earlier clean-build run also verified ABOUT tab click and Close-button click; screenshot `%TEMP%\ffw-v0529-clean-combat.png` shows the clean v0.5.29 menu. |
| Not live-tested | Viewports below 1920×1080 (`uiScale < 1.35`, floor 0.5) and extreme aspect ratios; co-op guest behavior unchanged from v0.5.28. |
| Publication | **Pass** — GitHub `main` pushed `859acf8bd0b81710aec0930f85a4f80ad46dcf9c`; GitHub Release `v0.5.29` created with both ZIPs + `SHA256SUMS.txt` (asset sizes and SHA-256 digests match local files: ModOnly 13,191,724 B `0f144a58…`, WithUE4SS 21,932,175 B `d326c812…`); `/releases/latest` = `v0.5.29`; GitHub Pages build `built` for `859acf8`; live site shows `Outlaw Menu v0.5.29`, 3-step install, `INSTALL-OUTLAW-MENU.bat`, `START-HERE.txt`. Nexus Mods page 153: Version **0.5.29**, FILES **2** (`Outlaw Menu v0.5.29 - With UE4SS (Recommended)` 20.9MB and `Outlaw Menu v0.5.29 - ModOnly (For Existing UE4SS)` 12.6MB), description leads with `INSTALL IN 3 EASY STEPS (START HERE)`, file descriptions updated (no old v0.5.23 text); ModOnly download available, WithUE4SS virus scan was still in progress at verification time (Nexus clears it automatically). |
| Local state | **Published** — v0.5.28 archives remain in `nexus-upload/archive-v0.5.28/`; live install is clean v0.5.29 left running at the title screen with the menu closed and no crash dump. |

### Key live log lines (2027-01-01 06:07 local, clean v0.5.29)

```
06:07:16 [OutlawMenu] session start v0.5.29 2027-01-01 06:07:16
06:07:17 [OutlawMenu] journal: crash detection active (no crash_*.dmp found in ue4ss folder)
06:07:17 [OutlawMenu] [Diagnostics] installed: tracking 22 module tick(s); crash snapshot -> diagnostics-last.txt
06:07:17 [OutlawMenu] Outlaw Menu v0.5.29 loaded: 14 tabs, mod options, ...
06:07:18 [OutlawMenu] startup toast shown: Outlaw Menu v0.5.29 loaded (bottom-left, 15 s)
06:07:33 [OutlawMenu] startup toast hidden after 15 s
06:07:51 [OutlawMenu] menu opened
06:07:52 [OutlawMenu] action tab value=combat
06:07:53 [OutlawMenu] action tab value=about
06:07:54 [OutlawMenu] [MousePanel] hide done sameMenu=true keepUi=true otherUi=true cursor=true menuUi=true lookIgnored=false err=nil
06:07:54 [OutlawMenu] menu input release (menu-close): native UI open, leaving UI input
06:07:54 [OutlawMenu] menu closed
06:07:57 [OutlawMenu] action close value=nil
06:07:57 [OutlawMenu] menu closed
```

### Scaled dev-build log lines (2027-01-01 06:03 local, 2560×1440)

```
06:03:55 [OutlawMenu] action tab value=combat
06:03:56 [OutlawMenu] action toggleCheat value=enemyIgnore
06:03:56 [OutlawMenu] [Cheats] Enemies Ignore You ON
06:03:57 [OutlawMenu] [MousePanel] hide done sameMenu=true keepUi=false otherUi=false cursor=false menuUi=false lookIgnored=false err=nil
06:03:57 [OutlawMenu] menu input release (menu-close): cursor false->false menuUi false->false lookIgnored false->false
06:03:57 [OutlawMenu] menu closed
```

---

## Previous release — v0.5.28 test evidence

**Date:** 1 January 2027  
**Mod:** Outlaw Menu v0.5.28 (local candidate; not yet pushed or uploaded)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** fixes after v0.5.27 user report — Enemies Ignore You vs special Cryptic bosses; menu close restores mouse-look/UI input.

## User report evidence (before fix, v0.5.27 clean build)

- No UE4SS `crash_*.dmp` and no game crash existed: process `FarFarWest-Win64-Shipping` stayed alive/responding; `UE4SS.log` had no `ERROR`/`CRASH` after session start. `actions.log` showed the user's `action toggleCheat value=enemyIgnore` ON/OFF activity; live reproduction in FarWest confirmed health dropping while special enemies attacked (`BP_Enemy_Cryptic_Saloon_B_C`/`Necromancer_B` + hazards).
- **Mouse stuck reproduced** on v0.5.27 in FarWest: real F8 open → real mouse click COMBAT `Enemies Ignore You` → real F8 close left OS cursor visible/free and camera look dead (`mouse_event` moved cursor 1514→1991, camera unchanged; screenshot `%TEMP%\ffw-test-closed2.png`).

## Results summary (v0.5.28, 2027-01-01 ~05:53–05:58 local)

| Area | Result |
| --- | --- |
| Lua/Python syntax | **Pass** — `tools/check_lua.py OutlawMenu`: 31 scripts OK; `tools/check_lua.py tools`: `DevTest.lua` OK. |
| Mouse close fix | **Pass** — `MousePanel.hide` now calls `SetFocusToGameViewport()` after `SetInputMode_GameOnly`; `main.lua` close/world-change calls `releaseGameplayInput()` and runs a 1.5 s watchdog. Real F8 → click toggle → F8 on v0.5.28 logged `[MousePanel] hide done sameMenu=true keepUi=false otherUi=false cursor=nil menuUi=nil lookIgnored=false err=nil`, `menu input release (menu-close): cursor false->false menuUi false->false lookIgnored false->false`, `menu closed`; mouse movement rotated the camera after close (`%TEMP%\ffw-look-after.png`, md5 differs). |
| Special boss repro (why v0.5.27 failed) | **Confirmed** — FarWest `BP_Enemy_Cryptic_Saloon_B_C` and `BP_Enemy_Cryptic_Necromancer_B_C` still hit with targets/types/radii cleared and player-target fields (`targetPlayer`, `TwistTarget`) cleared. Damage logs: Saloon_B 10.0 ×4 + 1.5 bursts; Necromancer_B 5.0/s + `BP_NecromancerRotatingWalls_C` 10.0 + `BP_NecromancerSmash_C` 5.0 + `BP_CrypticSaloon_Mine_B_C` 8.0. Clearing targets+`isFrozen` (`F_FreezeEnemy`) + `Freeze AI` (`CustomTimeDilation=0.0001`) + disabling spawned hazard ticks did not stop all sources; diagnostic `BP_Player_C:F_ServerDamages` hook logged hits but zeroing the float param did not prevent health loss (130→100→47.5→32.5). |
| Enemy Ignore fix | **Pass** — while ON, enemy actor ticks paused (`SetActorTickEnabled(false)`) and player held `invincible=true` (owned flag; God Mode preserved) in addition to target/type/radius/target-field clearing. FarWest Saloon_B boss at 120 units with God Mode OFF: ON → `invincible=true`, `IsActorTickEnabled=false`, `attackTargetTypes=[]`, radius/cached 0, cleared target fields; **health stayed 130/130 for 18 s**. OFF → restored `invincible=false`, `IsActorTickEnabled=true`, `attackTargetTypes=[6]`, radius/cached 2500, `targetPlayer`/`TwistTarget` restored and health dropped to 124.75 after 2 s (attacks resumed). |
| God Mode interaction | **Pass** — God Mode ON + Ignore ON → Ignore OFF kept `invincible=true` (God Mode intact); God Mode OFF then `invincible=false`. God Mode OFF while Ignore ON kept `invincible=true`; Ignore OFF then `invincible=false`. |
| Clean install + launch | **Pass** — installer from `release/build-full` (backup `Win64\OutlawMenu-Backups\20270101-055838`) logged `Verified Outlaw Menu v0.5.28` and `SUCCESS! Outlaw Menu v0.5.28 is installed.`; live folder had 31 Lua scripts + `enabled.txt` (`OutlawMenu v0.5.28`) + licenses only (no config/test/DevTest/diagnostics/debug-reports), and `diff -rq` against `release/build-full/ue4ss/Mods/OutlawMenu` was empty before launch. Clean launch logged `session start v0.5.28 2027-01-01 05:58:47`, `journal: crash detection active (no crash_*.dmp found)`, `[Diagnostics] installed: tracking 22 module tick(s)`, `Outlaw Menu v0.5.28 loaded`, `startup toast shown` 05:58:48 and `startup toast hidden after 15 s` 05:59:03; `diagnostics-last.txt` created (0 errors, 22 tracked); no crash dumps or OutlawMenu errors. Real-input clean title check: accepted title notice, F8 opened menu, clicked COMBAT tab, F8 closed → `[MousePanel] hide done sameMenu=true keepUi=true otherUi=true cursor=true menuUi=true lookIgnored=false err=nil`, `menu input release (menu-close): native UI open, leaving UI input`, `menu closed`; title-screen native UI legitimately keeps its cursor; mission gameplay restore was verified above in the dev build with the same scripts. |
| Not live-tested | Co-op guest (enemy AI/health host-controlled), long soak, non-1080p/other resolutions. Existing boss-spawned hazards may remain visible/harmless until expiry. |
| Local state | **Prepared, not published** — no GitHub push/release or Nexus upload; last published stays v0.5.23. v0.5.27 archived under `nexus-upload/archive-v0.5.27/`; live install reloaded from clean v0.5.28 build and left at the title screen with the menu closed. |

### Key live log lines (2027-01-01 05:56–05:57 local)

```
05:56:11 [Cheats] Enemies Ignore You ON
05:56:15 DIAG enemyprobe #1 BP_Enemy_Cryptic_Saloon_B_C ... dist=120 types=[] radius=0.0 cached=0.0
05:56:16 DIAG instinfo val invincible=true | playerHeal=130.0
05:56:33 DIAG instinfo val invincible=true | playerHeal=130.0
05:56:38 [Cheats] enemies ignore restored 34 actors
05:56:38 [Cheats] Enemies Ignore You OFF
05:56:39 DIAG instinfo val invincible=false | playerHeal=130.0
05:56:40 DIAG callfn BP_Enemy_Cryptic_Saloon_B_C.IsActorTickEnabled ... results=1 [true]
05:56:40 DIAG instinfo val targetPlayer=OBJ[BP_Player_C] ... attackTargetTypes=<array n=1> ... detectRadius=2500.0 ... TwistTarget=OBJ[BP_Player_C]
05:56:42 DIAG instinfo val invincible=false | playerHeal=124.75
05:57:01 action toggleCheat value=enemyIgnore / [Cheats] Enemies Ignore You ON
05:57:02 [MousePanel] hide done sameMenu=true keepUi=false otherUi=false ... lookIgnored=false err=nil
05:57:02 menu input release (menu-close): cursor false->false menuUi false->false lookIgnored false->false
05:57:02 menu closed
05:58:47 session start v0.5.28 2027-01-01 05:58:47
05:58:47 [Diagnostics] installed: tracking 22 module tick(s); crash snapshot -> diagnostics-last.txt
05:58:47 Outlaw Menu v0.5.28 loaded: 14 tabs, ...
05:58:48 startup toast shown: Outlaw Menu v0.5.28 loaded (bottom-left, 15 s)
05:59:03 startup toast hidden after 15 s
05:59:47 [MousePanel] show open controller=BP_PlayerController_C ... priorCursor=true priorUi=true ...
05:59:47 menu opened
05:59:55 [MousePanel] hide done sameMenu=true keepUi=true otherUi=true cursor=true menuUi=true lookIgnored=false err=nil
05:59:55 menu input release (menu-close): native UI open, leaving UI input
05:59:55 menu closed
```

---

# Outlaw Menu v0.5.27 — test evidence

**Date:** 1 January 2027  
**Mod:** Outlaw Menu v0.5.27 (local candidate; not yet pushed or uploaded)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** COMBAT toggle **Enemies Ignore You** (clear enemy target/target types, zero detection radii, restore originals).

## Results summary (v0.5.27, 2027-01-01 ~05:16–05:29 local)

| Area | Result |
| --- | --- |
| Lua/Python syntax | **Pass** — `tools/check_lua.py OutlawMenu`: 31 mod scripts OK; `tools/check_lua.py tools`: `DevTest.lua` OK; `python -m py_compile tools/devctl.py` OK. |
| Canyon toggle test | **Pass** — 19 enemies; ON cleared Vulture `attackTarget` (`OBJ[BP_Player_C]` → invalid userdata), set `detectRadius` 10000 → 0 and `detectRadiusCached` 65536 → 0; health 130 → 121 during toggle transition, then held at 121 while ON; OFF restored target/radii (10000/65536) and boss attacks resumed. |
| Woodlands damage-suppression test | **Pass** — with only radii/`attackTarget` cleared (first iteration, 41 enemies), health dropped 130 → 51 while every sampled `attackTarget` was empty; adding `attackTargetTypes` = `{}` gave `types=[]`, `radius=0.0`, `cached=0.0` and cleared targets for all 41 enemies, and health stayed **130/130 for 10 s with God Mode OFF**. OFF restored 41 actors (types `[6]`, radii 10000/65536 boss, 2500 adds, valid player target). |
| RESET ALL / restore | **Pass** — RESET ALL while ON restored 32 actors to valid targets/types/radii; no stuck immune enemies observed. |
| Spawn while ON | **Pass** — fresh Woodlands mission: toggled ON first, then `spawnBoss` + `teleportboss`; the newly spawned boss and adds were picked up by the 150 ms tick (sample list count 33; all `types=[]`, radius 0, target cleared) and health stayed 130/130 for ~8 s with God Mode OFF. |
| UI / interaction | **Pass** — COMBAT tab shows 13 toggles in 7 rows (2 columns) with `Enemies Ignore You: ON/OFF` directly after `Freeze Enemies`; ACTIONS buttons and the updated note do not overlap (`%TEMP%\ffw-v0527-combat.png`). MousePanel `trigger:cheat-enemyIgnore` logged `ok=true`, `[Cheats] Enemies Ignore You ON`, and state `activeTab=combat visible=true message=Enemies Ignore You: ON (5 enemies).` in the saloon (training targets). |
| Profile save/restore | **Pass** — `modsave` wrote `profileVersion=1` and `cheats.toggles.enemyIgnore=1`; after restart log showed `[Cheats] saved settings restored: 2 toggle(s) ON...` and `saved mod profile loaded: combat, ...`; lobby training target read back `attackTargetTypes=<array n=0> | detectRadius=0.0 | detectRadiusCached=0.0 | isFrozen=false` (restored ON and not frozen). |
| Clean install + launch | **Pass** — installer from `release/build-full` (backup `Win64\OutlawMenu-Backups\20270101-053016`) logged `Verified Outlaw Menu v0.5.27` and `SUCCESS! Outlaw Menu v0.5.27 is installed.`; live folder had 31 Lua scripts + `enabled.txt` (`OutlawMenu v0.5.27`) + licenses only (no config/test/DevTest/diagnostics/debug-reports), and `diff -rq` against `release/build-full/ue4ss/Mods/OutlawMenu` was empty before launch. Clean launch logged `session start v0.5.27 2027-01-01 05:30:29`, `journal: crash detection active (no crash_*.dmp found)`, `[Diagnostics] installed: tracking 22 module tick(s)`, `Outlaw Menu v0.5.27 loaded`, `startup toast shown` 05:30:30 and `startup toast hidden after 15 s` 05:30:45; `diagnostics-last.txt` created (6,876 B, 0 errors, 22 tracked, max frame 186.00 ms); no crash dumps or OutlawMenu errors. |
| Not live-tested | Co-op guest behavior (enemy AI is host-simulated; local writes expected to affect only local world), long soak, Cryptic Train boss with the final `attackTargetTypes` change (it was probed during the first iteration; same mechanism covers all `BP_Enemy_C` subclasses), non-1080p/other UI resolutions. |
| Local state | **Prepared, not published** — no GitHub push/release or Nexus upload; last published remains v0.5.23. v0.5.26 archived in `nexus-upload/archive-v0.5.26/`; v0.5.27 live files reloaded clean from the release build after dev testing; game left running on the clean title screen with docs/evidence updated and final archives rebuilt. |

### Key live log lines (2027-01-01 05:28–05:29 local)

```
05:28:47 session start v0.5.27 2027-01-01 05:28:47
05:28:48 Outlaw Menu v0.5.27 loaded: 14 tabs, mod options, ...
05:28:48 startup toast shown: Outlaw Menu v0.5.27 loaded (bottom-left, 15 s)
05:29:05 DIAG trigger id=cheat-enemyIgnore ok=true err=nil
05:29:05 [Cheats] Enemies Ignore You ON
05:29:06 STATE menu activeTab=combat visible=true ... message=Enemies Ignore You: ON (5 enemies).
05:29:07 DevTest modsave ok=true message=Mod settings saved to config.txt.
05:29:31 [Cheats] saved settings restored: 2 toggle(s) ON, 8 value(s) (applied in background)
05:29:31 saved mod profile loaded: combat, aim, self revive, world, drop loop, players, ...
05:29:44 DIAG instinfo val attackTargetTypes=<array n=0> | detectRadius=0.0 | detectRadiusCached=0.0 | isFrozen=false
05:30:29 session start v0.5.27 2027-01-01 05:30:29
05:30:30 journal: crash detection active (no crash_*.dmp found in ue4ss folder)
05:30:30 [Diagnostics] installed: tracking 22 module tick(s); crash snapshot -> diagnostics-last.txt
05:30:30 Outlaw Menu v0.5.27 loaded: 14 tabs, ...
05:30:30 startup toast shown: Outlaw Menu v0.5.27 loaded (bottom-left, 15 s)
05:30:45 startup toast hidden after 15 s
```

---

# Outlaw Menu v0.5.26 — test evidence

**Date:** 1 January 2027  
**Mod:** Outlaw Menu v0.5.26 (local candidate; not yet pushed or uploaded)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** public runtime diagnostics + crash breadcrumbs + diagnostics in debug reports/doctor; dev-only fast control bridge (`tools/DevTest.lua` + `tools/devctl.py`, not shipped).

## Results summary (v0.5.26, 2027-01-01 ~04:57–05:05 local)

| Area | Result |
| --- | --- |
| Lua/Python syntax | **Pass** — `tools/check_lua.py OutlawMenu`: 31 mod scripts OK; `tools/check_lua.py tools`: `DevTest.lua` OK; `python -m py_compile tools/devctl.py` OK. |
| Diagnostics runtime | **Pass (live, Woodlands mission)** — after ~52 s uptime: FPS 75.0, frame avg 13.33 ms / max 814 ms (loading spike), Lua memory 6796.5 KB, Errors 0, Slow ticks 0, **22 tracked functions**. Top costs: `World.tick` count 317 avg 0.757 ms max 11 ms; `Noclip.updateBoost` count 937 avg 0.227 ms max 14 ms; `Cheats.tick` count 317 avg 0.397 ms max 12 ms; `Cheats.fastTick`, `Aimbot.tick`, `Jetpack.update`, `AutoBhop.update`, etc. all 0 errors. Snapshot written to `diagnostics-last.txt` every 5 s. |
| Diagnostics coverage | **Pass** — wrappers installed for every module `tick` plus `AutoBhop.update`, `Cheats.fastTick`, `Noclip.updateBoost`, `Noclip.updateCombat`, `Jetpack.update`, `Players.attachTick`; `main.reportError` forwards to `noteError`; snapshot includes module states for all public modules incl. `Diagnostics`. |
| Crash breadcrumbs | **Pass (dummy crash dump)** — created a dummy newest `crash_2027_01_02_00_00_00.0000000.dmp` then restarted; startup logged `CRASH: previous session left a UE4SS crash dump: ...`, `CRASH: diagnostics snapshot before crash (last 40 lines):` and `CRASH: DIAG ...` lines from rotated `diagnostics-prev.txt`; dummy dump and `last-crash.txt` removed after test. |
| Debug & Issue Capture | **Pass** — report zip `OutlawMenu-Debug-20270101-050349.zip` included `diagnostics.txt` (6,820 B), `diagnostics-prev.txt` (6,885 B), `report.txt` with `[Diagnostics]`, actions logs, config, crash-dumps, UE4SS log; **no `_zip.ps1`** inside the folder/zip (helper moved to `%TEMP%`). |
| Doctor issue ZIP | **Pass** — `-Diagnose` built `OutlawMenu-Issue-Report-20270101-050351.zip` containing `OutlawMenu-Diagnostics.txt`, `UE4SS.log`, `actions*.log`, `config.txt`, `diagnostics-last.txt`, `diagnostics-prev.txt`, latest `OutlawMenu-Debug-*.zip`, `OutlawMenu-Install.log`, `HOW-TO-SHARE.txt`. |
| Dev fast loop — boot | **Pass** — `devctl.py boot` warm title→lobby **3.42 s** after command (3.63 s total); cold launch (Steam → bridge ready) **9.5 s**, `fastboot` reached lobby **11.45 s** later while title UI settled. Drives real UMG buttons (`F_ClickButton(button)` on Welcome accept → Create Session → Offline/LAN) inside the game with no foreground window/mouse-coordinate clicks. |
| Dev fast loop — saloon | **Pass** — `devctl.py saloon` from a Woodlands mission: `returnToLobby ok=true`, in lobby **1.31 s** after command. |
| Dev fast loop — mission | **Pass** — `devctl.py mission woodlands`: cold start (boot + fastmission) reached a mission **40.11 s** after fastmission (≈61 s total from cold launch); from saloon **39.85 s** (engine level load dominates; UI selection/start ~1 s). `fastmission` selects only visible contract widgets (skips collapsed/locked) and waits for the Wanted panel before pressing Start Mission. |
| Safety regression | **Pass** — no live crash dumps generated after the fixes. Earlier probing crashes were diagnosed and removed: no-arg `UI_Template_LargeButton_C.disp_Click:Broadcast()` crashed UE4SS (`crash_2027_01_01_04_45_05.4417291.dmp`, handler expects `(ID:int, Wildcard:FName)`; bridge now never does that); pressing Start Mission without selecting a contract caused a black transition (fixed by visible-contract selection). |
| Release build | **Pass** — `tools/build-release.ps1 -SkipDesktop`: full + modonly mod files match project source (**34 files** = 31 scripts + `enabled.txt` + 2 licenses), no DevTest/config/log/crash artifacts, docs match source including `docs/REFERENCE.md`, installer scripts match, WithUE4SS loader core 18 files match vendor. |
| Clean install + launch | **Pass** — installer from `release/build-full` (backup `Win64\OutlawMenu-Backups\20270101-050440`) logged `Verified Outlaw Menu v0.5.26` and `SUCCESS! Outlaw Menu v0.5.26 is installed.`; live folder has 31 Lua scripts + `enabled.txt` (`OutlawMenu v0.5.26`) + licenses only, no config/test/DevTest/debug-reports. Clean launch logged `session start v0.5.26 2027-01-01 05:04:52`, `journal: crash detection active (no crash_*.dmp found)`, `[Diagnostics] installed: tracking 22 module tick(s)`, `Outlaw Menu v0.5.26 loaded`, `startup toast shown` 05:04:53 and `startup toast hidden after 15 s` 05:05:08; `diagnostics-last.txt` created (6,876 B); no crash dumps or OutlawMenu errors. |
| Not live-tested | A genuine game/UE4SS crash dump after the new diagnostics instrumentation (dummy dump verified the report path); multi-hour diagnostics soak; more than one previous-session rotation; dev UMG fastboot on non-English UI/resolutions. |
| Local state | **Prepared, not published** — workspace + temp repo clone synced; no GitHub push/release or Nexus upload; last published remains v0.5.23. Live install left clean at the title screen; v0.5.25 files archived in `nexus-upload/archive-v0.5.25/`. |

### Key live log lines (2027-01-01 04:57–05:05 local)

```
04:57:27 [Diagnostics] installed: tracking 17 module tick(s); crash snapshot -> diagnostics-last.txt   (old build; 22 after extra wrappers)
04:59:54 DIAGSTATE ... avgFrameMs=30.65 errors=0 fps=32.6 ... maxFrameMs=893.0 memoryKB=3990 ...
05:02:17 CRASH: previous session left a UE4SS crash dump: crash_2027_01_02_00_00_00.0000000.dmp
05:02:17 CRASH: diagnostics snapshot before crash (last 40 lines):
05:02:17 CRASH: DIAG ... (previous snapshot lines)
05:03:09 diagnostics-last.txt: FPS 75.0, frame avg 13.33 ms / max 814 ms, Lua 6796.5 KB, Errors 0, 22 tracked
05:04:52 session start v0.5.26 2027-01-01 05:04:52
05:04:52 journal: crash detection active (no crash_*.dmp found in ue4ss folder)
05:04:52 [Diagnostics] installed: tracking 22 module tick(s); crash snapshot -> diagnostics-last.txt
05:04:52 Outlaw Menu v0.5.26 loaded: 14 tabs, ... debug capture, diagnostics ready.
05:04:53 startup toast shown: Outlaw Menu v0.5.26 loaded (bottom-left, 15 s)
05:05:08 startup toast hidden after 15 s
```

---

# Outlaw Menu v0.5.25 — test evidence

**Date:** 1 January 2027  
**Mod:** Outlaw Menu v0.5.25 (local candidate; not yet pushed or uploaded)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** nine imported Nexus mods integrated in existing tabs — Weapon Shop (43), Basically Free Titles (36), Increased Aim FOV (35), Auto Grabber (34), Speedometer (31), More Enemies (29), Unrestricted Jokers (24), Auto Bhop Dash (39), More Players (63-inspired) — plus in-game Debug & Issue Capture and the doctor issue ZIP, saved-profile/reset integration and UI layout.

## Results summary (v0.5.25, 2027-01-01 ~04:09–04:28 local)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — `tools/check_lua.py OutlawMenu`: 30 mod scripts OK; `tools/check_lua.py tools`: `DevTest.lua` OK. |
| Auto Bhop Dash | **Pass (live, saloon)** — toggled ON; held physical Left Shift 1.5 s → 8 dashes, `ticks=248, heldTicks=113, groundTicks=113`; frame-loop update works (no hook). |
| Speedometer | **Pass (live, mission)** — ON + mph + Speed/Max layout visible bottom-right in mission; `inGame=true` in mission, `inGame=false` in lobby/saloon and overlay hidden on the mission-select map; OFF disables display. |
| ADS FOV Boost | **Pass (live, mission)** — cycled 50% → 75% → 100% → OFF with a held weapon; OFF logged `[AimFov] restored 1 weapon(s)` and state `patched=0, reduction=0`. |
| Weapon Shop | **Pass (live)** — direct open in saloon (`opened (1)`) and in mission (`open=true, visible=true`); close logged `[WeaponShop] closed` and state `open=false`. |
| Auto Grabber | **Pass (live, Woodlands missions)** — chests ON: 53 chests grabbed via `controller+0`; chests OFF + radius 2000: 2 ammo boxes (`BP_AmmoBox_Spell_C`, `BP_AmmoBox_Utility_C`) and 2 gold ore (one spawned 150 cm ahead + one nearby) grabbed; categories counted separately; skipped already-open chests; mission-only. Default radius changed to 1000 after tests; menu shows `Radius: 1000`. |
| More Enemies | **Pass (live, saloon + mission)** — x2 in mission patched 66 objects / 203 arrays; x1 logged `restored 243 fields on 66 objects`, state returned `applied=false, patchedArrays=0, patchedObjects=0`; x2 re-applied cleanly. Saved x2 loaded in saloon patched 14 objects / 44 arrays and automatically grew to 66 objects / 203 arrays after mission blueprints streamed in (incremental rescan fix); no crash. |
| More Players | **Pass (live)** — cycled `MaxPlayers` 4 → 6 → 8 → OFF (vanilla 4) → 6; state `currentCap` matched each step; `companionDetected=false`. Actual 5+ player connection not tested. |
| Basically Free Titles | **Pass (live)** — ON applied to 40 rows; `titleSheriff` read back `goldPrice=0`, `canBeBoughtWithGold=true`, `hiddenIfNotOwned=false`, `requiredChallenge=STR:None`; OFF restored 160 fields with original `requiredChallenge=STR:challengeFinish50Con…`. |
| Unrestricted Jokers | **Pass (live)** — ON applied to 188 rows; `jokerCdrAcid` read back `canBeBought/canBeGambled/canBeRandomlyLooted/canBeLootedInSolo/canBeDroppedInGame=true`, `associatedChallenge=STR:None`; OFF restored 1316 fields with original `canBeDroppedInGame=false`, `associatedChallenge=STR:challengeLvl50Acid`. |
| Saved profile | **Pass (live)** — saved Speedometer ON (mph, Speed/Max), AutoBhop 0.30 s, AimFov 50%, AutoGrab ON radius 2000 (chests off, ammo/gold ore on), MoreEnemies x2, MorePlayers 6, Free Titles + Unrestricted Jokers ON; restart logged `saved mod profile loaded: ... speedometer, auto bhop dash, ads fov boost, auto grabber, more enemies, more players, title & joker tweaks` and every module restored the saved values. |
| Debug & Issue Capture | **Pass (live, mission)** — `CAPTURE DEBUG REPORT (.ZIP)` produced `OutlawMenu-Debug-20270101-042331.zip` (31,408 B) with report + module states, actions logs, config, install log, UE4SS log, README and crash-dump list. |
| Doctor issue ZIP | **Pass (live)** — `-Diagnose` produced `OutlawMenu-Issue-Report-20270101-041830.zip` (33,937 B) on Desktop containing `OutlawMenu-Diagnostics.txt`, `UE4SS.log`, `actions.log`, `actions-prev.log`, `config.txt`, `OutlawMenu-Install.log`, `HOW-TO-SHARE.txt`; no upload. |
| UI layout (clean install) | **Pass** — 2560x1440 screenshots show PROGRESS (SERVICES) with no overlap, JOKERS (UNRESTRICTED JOKERS), AIM & ESP (ADS FOV LOSS), MOVEMENT (JETPACK DELUXE + AUTO BHOP DASH), CHARACTER (SPEEDOMETER HUD), WORLD (AUTO GRABBER + MORE ENEMIES) and SETTINGS (MORE PLAYERS (HOST) + DEBUG & ISSUE CAPTURE), all readable and inside the menu. Screenshots `%TEMP%\ffw-final-progress.png`, `ffw-final-jokers.png`, `ffw-final-aim.png`, `ffw-final-move.png`, `ffw-final-char.png`, `ffw-final-world.png`, `ffw-final-settings.png`. |
| Release build | **Pass** — `tools/build-release.ps1 -SkipDesktop`: full + modonly mod files match project source (33 files each), no DevTest/config/log/crash/dump artifacts, docs match source incl. `docs/REFERENCE.md`, installer scripts match, WithUE4SS loader core 18 files match vendor; zips built with SHA-256 recorded in `nexus-upload/SHA256SUMS.txt`. |
| Clean install + launch | **Pass** — installer from `release/build-full` (backup `Win64\OutlawMenu-Backups\20270101-042643`) logged `Verified Outlaw Menu v0.5.25` and `SUCCESS! Outlaw Menu v0.5.25 is installed.`; live folder has 30 Lua scripts + `enabled.txt` (`OutlawMenu v0.5.25`) + licenses only, no config/test-command/DevTest/debug-reports. Clean launch logged `session start v0.5.25 2027-01-01 04:26:56`, `saved mod profile: none yet`, `Outlaw Menu v0.5.25 loaded`, `startup toast shown` at 04:26:56 and `startup toast hidden after 15 s` at 04:27:11; no crash dumps, no OutlawMenu errors. |
| Not tested | Real 5+ player lobby connection; native 5+ mission objective fixes/scaling (not included by design); full mission completion under MoreEnemies x2; non-default AutoBhop intervals other than 0.30 s profile restore; non-16:9 layouts; two-player No Friendly Fire (unchanged from v0.5.24). |
| Local state | **Prepared, not published** — workspace + temp repo clone synced; no GitHub push/release or Nexus upload performed; waiting for user approval. Live install left clean at the saloon, menu closed; v0.5.24 release zips archived in `nexus-upload/archive-v0.5.24/`. |

### Key live log lines (2027-01-01 04:09–04:27 local)

```
04:09:58 [AutoBhop] ON (0.20 s) hold Left Shift on the ground
04:10:01 NEWSTATE AutoBhop ... dashes=8 enabled=true groundTicks=113 heldTicks=113 interval=0.2 ... ticks=248
04:10:05 [DataTweaks] free titles applied to 40 rows
04:10:06 [DataTweaks] unrestricted jokers applied to 188 rows
04:10:10 [DataTweaks] free titles restored (160 fields)
04:10:11 [DataTweaks] unrestricted jokers restored (1316 fields)
04:12:05 NEWSTATE AutoGrab ... grabbedChests=3 ... lastVia=controller+0 radius=1150
04:13:57 [AimFov] reduction 50%        → 04:13:58 reduction 75% → 04:14:23 reduction 100%
04:14:25 [AimFov] restored 1 weapon(s) / OFF
04:14:32 [WeaponShop] opened (1)       → 04:14:35 [WeaponShop] closed
04:15:32 mod settings saved to config.txt
04:15:49 saved mod profile loaded: ..., speedometer, auto bhop dash, ads fov boost, auto grabber, more enemies, more players, title & joker tweaks
04:17:03 [AutoGrab] grabbed ammo (1 total) / (2 total)  [BP_AmmoBox_Spell_C, controller+0]
04:17:48 [AutoGrab] grabbed goldOre (3 total) / (4 total) [spawned BP_GoldOre_C, controller+0]
04:21:22 [MoreEnemies] multiplier x2 applied to 13 objects (40 arrays) from 15 candidates
04:21:25 [MoreEnemies] multiplier x2 applied to 14 objects (44 arrays) from 16 candidates
04:22:38 [MoreEnemies] multiplier x2 applied to 20 objects (65 arrays) from 24 candidates
04:22:43 [MoreEnemies] multiplier x2 applied to 66 objects (203 arrays) from 162 candidates
04:23:23 [MoreEnemies] restored 243 fields on 66 objects / OFF
04:23:26 [MoreEnemies] multiplier x2 applied to 66 objects (203 arrays) from 162 candidates
04:23:31 [DebugReport] report saved: ...\debug-reports\OutlawMenu-Debug-20270101-042331.zip
04:26:56 session start v0.5.25 2027-01-01 04:26:56
04:26:56 saved mod profile: none yet (press SAVE MOD SETTINGS in SETTINGS to save toggles and values)
04:26:56 Outlaw Menu v0.5.25 loaded: 14 tabs, ... weapon shop, speedometer, auto bhop, ads fov, auto grabber, more enemies, more players, unrestricted jokers, free titles, debug capture ready.
04:26:56 startup toast shown: Outlaw Menu v0.5.25 loaded (bottom-left, 15 s)
04:27:11 startup toast hidden after 15 s
```

### v0.5.25 limitations recorded honestly

- **More Players (Nexus 63):** Lua lobby-cap option only (`BP_Manager_Multiplayer_C.MaxPlayers` 4/6/8); Nexus 63's DLL/pak are not bundled (its permissions forbid re-upload) and its native 5+ mission-objective fixes / UI expansion / native scaling are not reproduced.
- **Auto Grabber:** mission-only; interacts with nearby loot chests, ammo boxes and gold ore; radius 200–2000 (default 1000), 2 interactions per 0.2 s; actual pickups depend on the game's interaction result.
- **ADS FOV Boost:** scales `BP_Item.weaponAimFocal` on the currently equipped weapon and remembers each item; cycle is OFF / -50% / -75% / -100% (the -25% step is not exposed in the menu cycle).
- **More Enemies:** host-side runtime edits to loaded event/horde blueprints (not a pak replacement); rescans every 2 s for newly loaded mission blueprints; running events are skipped; full mission completion under x2 was not run.
- **Speedometer:** shown only for non-lobby `BP_Player*` pawns (hidden in lobby/mission-select); passive CanvasView overlay; non-16:9 placement untested.
- **DataTweaks:** live DataTable row edits last for the session and restore on OFF; game updates can rename fields.

---

# Outlaw Menu v0.5.24 — test evidence

**Date:** 1 January 2027  
**Mod:** Outlaw Menu v0.5.24 (local candidate; not yet pushed or uploaded)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** imported mod features — Magic Bullet, No Friendly Fire, Exploding Hat, Jetpack Deluxe — UI layout and saved-profile integration.

## Results summary (v0.5.24 dev build)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 21 mod scripts + `tools/DevTest.lua` pass `tools/check_lua.py`. |
| COMBAT layout | **Pass** — 12 toggles fit 2 columns; `NO FRIENDLY FIRE: OFF` and `EXPLODING HAT: SMALL` present; actions/note readable; screenshot `%TEMP%\ffw-v0524-combat.png`. |
| AIM & ESP layout | **Pass** — `MAGIC BULLET: OFF` button at right-column row 7 with explanatory note; screenshot `%TEMP%\ffw-v0524-aim.png`. |
| MOVEMENT layout | **Pass** — new full-width `JETPACK DELUXE: OFF` panel + `Cruise Speed: 1500` −/+ controls fit under the existing panels; screenshot `%TEMP%\ffw-v0524-move.png`. |
| Magic Bullet | **Pass (live, saloon + spawned target)** — hooks registered: `F_StartBullet hook registered` and `F_TraceBullet hook registered at /Game/Items/BP_Item.BP_Item_C:F_TraceBullet`. Spawned `BP_Enemy_TrainingTarget_C` 4 m ahead, fired one shot with `MAGIC BULLET: ON`; log: `[Aimbot] Magic Bullet: hitscan shot redirected to Training Target (BP_Enemy_TrainingTarget_C)` and `[Aimbot] Magic Bullet: projectile redirected to Training Target (BP_Enemy_TrainingTarget_C)`. Test scene `%TEMP%\ffw-magic-test.png`. |
| Magic Bullet saved profile | **Pass** — `aim.magicBullet=1` saved; restart logged `Magic Bullet: F_StartBullet hook registered` + `Magic Bullet ON`; after entering the saloon, deferred `F_TraceBullet` hook registered (`Registered script hook ... BP_Item_C:F_TraceBullet`). |
| No Friendly Fire | **Partial (hooks only)** — toggling ON logged `[NoFriendlyFire] hooks active (host-side player damage guard)` and `ON (host-side; player damage is blocked and health restored)`; profile restore did the same at startup. Two-player actual damage prevention was **not** live-tested (no second player in the local test session). |
| Exploding Hat modes | **Pass** — `SMALL` called game `F_Explosion_Server('explosionFire1_noPuddles')` with `SMALL blast x18`; `NUKE` spawned BP_Nuke (`NUKE x1 at 2943 13276 343`) without crashing. `NotifyOnNewObject` registered for `/Game/Meshes/PhysicObjects/BP_PhysicObject.BP_PhysicObject_C`. |
| Exploding Hat watcher | **Pass after stability fix** — spawned `BP_PhysicObject_Hat_C` in front of the player with SMALL enabled; module armed it (`watching newly thrown hats near the player`) and detonated on fuse (`SMALL blast x18`), remaining responsive. An earlier dev test using 18 `ExecuteWithDelay` Lua callbacks crashed in `UE4SS.dll+0xc77550`; replaced with a tick-driven scheduled queue and reran the 18-explosion ripple twice with no crash. No live Battlecry throw was performed. |
| Jetpack Deluxe hook | **Pass (hook + movement math)** — `Character:LaunchCharacter hook active`; direct test `LaunchCharacter(X=200,Z=100)` with the forced test state produced `[Jetpack] movement active: currentSpd=0 gameSpd=200 ours=0` and `CharacterMovement.Velocity = 0,0,0` (no horizontal motion), proving the hook rewrote the launch velocity before original execution. `T_Fuel` methods verified: `GetPlaybackPosition` returns float; `SetPlaybackPosition(NewPosition, bFireEvents, bFireUpdate)`. Real equipped-jetpack flight/fuel/hover were **not** live-tested because the test save had no jetpack equipped. |
| Saved profile | **Pass** — config saved `aim.magicBullet=1`, `noFriendlyFire.enabled=1`, `explodingHat.mode=small`, `jetpack.enabled=1`, `jetpack.cruiseSpeed=1500`; restart logged `saved mod profile loaded: combat, aim, self revive, world, drop loop, players, no friendly fire, exploding hat, jetpack`; `NoFriendlyFire ON`, `Jetpack ON`, `ExplodingHat` watcher active, Magic Bullet hooks active. |
| Release build | **Pass** — `tools/build-release.ps1 -SkipDesktop`: full + modonly mod files match project source (24 files each), no helper/config/log/crash artifacts, docs match source incl. `docs/REFERENCE.md`, installer scripts match, WithUE4SS loader core 18 files match; final ZIP sizes and SHA-256 hashes are recorded in `nexus-upload/UPLOAD-CHECKLIST.md` and `HANDOFF.md`. |
| Clean install + launch | **Pass** — installer against the real Steam Win64 folder: backup `OutlawMenu-Backups\20270101-032635`, `Verified Outlaw Menu v0.5.24`, `SUCCESS! Outlaw Menu v0.5.24 is installed.`; live `OutlawMenu` = 21 scripts + `enabled.txt` (`OutlawMenu v0.5.24`) + licenses, no DevTest/config/test-command. Clean launch: `session start v0.5.24`, `journal: crash detection active (no crash_*.dmp found in ue4ss folder)`, hotkeys N/J/H defaults, `saved mod profile: none yet`, `menu input guard: 0.20 s click debounce, coalesced render`, `Outlaw Menu v0.5.24 loaded` with imported mod modules line, `startup toast shown: Outlaw Menu v0.5.24 loaded (bottom-left, 15 s)`, `startup toast hidden after 15 s`. Game left running clean at the title screen. |
| Not tested | Two-player No Friendly Fire damage prevention; actual Battlecry hat throw (spawned-hat watcher tested); actual equipped jetpack movement/fuel; Hover Pack infinite hover (intentionally not ported); non-16:9. |
| Local state | **Prepared, not published** — build ZIPs in `release/dist` and `nexus-upload`, docs synced to the temp repo clone if applicable; no GitHub push/release or Nexus upload performed; waiting for user approval. |

### Key live log lines (2027-01-01 03:16–03:21 local)

```
03:16:43 action aimToggle value=magicBullet
03:16:43 [Aimbot] Magic Bullet: F_StartBullet hook registered
03:16:43 [Aimbot] Magic Bullet: F_TraceBullet hook registered at /Game/Items/BP_Item.BP_Item_C:F_TraceBullet
03:17:51 [Aimbot] Magic Bullet: hitscan shot redirected to Training Target (BP_Enemy_TrainingTarget_C)
03:17:51 [Aimbot] Magic Bullet: projectile redirected to Training Target (BP_Enemy_TrainingTarget_C)
03:13:57 [ExplodingHat] explosions use game F_Explosion_Server ('explosionFire1_noPuddles')
03:13:57 [ExplodingHat] SMALL blast x18 at 70 13276 455
03:16:14 [ExplodingHat] SMALL blast x18 at 70 13276 455   (tick-queue build, stable)
03:09:56 [Jetpack] Character:LaunchCharacter hook active
03:09:56 [Jetpack] movement active: currentSpd=0 gameSpd=200 ours=0
03:21:17 [NoFriendlyFire] hooks active (host-side player damage guard)
03:21:17 [Jetpack] Character:LaunchCharacter hook active
03:21:17 saved mod profile loaded: combat, aim, self revive, world, drop loop, players, no friendly fire, exploding hat, jetpack
03:26:48 session start v0.5.24 2027-01-01 03:26:48
03:26:48 journal: crash detection active (no crash_*.dmp found in ue4ss folder)
03:26:49 Outlaw Menu v0.5.24 loaded: 14 tabs, mod options, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip, magic bullet, no friendly fire, exploding hats, jetpack deluxe ready.
03:26:49 startup toast shown: Outlaw Menu v0.5.24 loaded (bottom-left, 15 s)
03:27:04 startup toast hidden after 15 s
```

---

# Outlaw Menu v0.5.23 — test evidence

**Date:** 1 January 2027  
**Mod:** Outlaw Menu v0.5.23 (GitHub Release v0.5.23; Nexus Mods page 153)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** menu click-spam crash guard; rewritten one-click installer fixing `Illegal characters in path`; new read-only doctor tool.

## Results summary (v0.5.23 dev build + release-installed clean build)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 scripts pass `tools/check_lua.py`. |
| Click-spam guard | **Pass (live)** — v0.5.23 dev build in real game (2560×1440): opened menu F8 on main screen; sent 200 rapid real left-clicks across the tab bar at 8 ms spacing, then 120 rapid clicks on AIM & ESP → `ESP` button at 8 ms spacing. Game responsive throughout and after (PID 59460, `Responding=True`), no new `crash_*.dmp`, no `[OutlawMenu]` errors. Log: `menu input guard: 0.20 s click debounce, coalesced render`; sparse processed `action tab`/`action aimToggle value=esp`; throttled `menu click ignored: 0.20 s guard active (N ignored total)` (e.g. 1, 22, 43, 64, 86, 96 ignored). |
| Click redraw coalescing | **Pass** — menu actions still apply and the active tab/toggle updates on the next 33 ms tick (screenshots show tab highlight and ESP state changes); no synchronous full rebuild inside click callback. |
| Installer: path fix | **Pass** — reproduced old bug: trailing backslash in quoted `-SourceDir` during self-elevation ⇒ child saw path ending `"` ⇒ `Resolve-Path -LiteralPath` threw `Illegal characters in path`. New installer normalizes `-SourceDir` and launches elevated copy with `-EncodedCommand`; simulated encoded command preserved `C:\...\ffw installer test [weird] & Bob's space\Package Full` exactly (apostrophe, ampersand, brackets, spaces). |
| Installer: full install / batch / weird path | **Pass** — temp source + fake Win64 both under `ffw installer test [weird] & Bob's space`; direct PS1 run and batch (`INSTALL-OUTLAW-MENU.bat -GameWin64 ... -SkipLaunch -NoPause`) exited 0; installed UE4SS.dll, dwmapi.dll, OutlawMenu scripts; created backup; preserved existing `config.txt`; preserved unrelated `ue4ss\Mods\OtherMod`. |
| Installer: ModOnly refusal / success | **Pass** — without UE4SS exit 1 with clear WithUE4SS message and no files changed; with existing UE4SS exit 0, mod installed, no dwmapi.dll added. |
| Doctor | **Pass** — fake full install + `UE4SS.log` all checks OK exit 0; real clean install: `Game folder`, `Game executable: ++depot+ReleaseEngine_Dev-CL-5353`, `dwmapi.dll`, `UE4SS.dll`, settings, signatures, `Mod files: OutlawMenu v0.5.23 (18 Lua scripts)`, `enabled.txt = 'OutlawMenu v0.5.23'`, UE4SS log start + loaded lines all `[OK]`, exit 0, report saved to Desktop. Fixed doctor to accept the real UE4SS start line (`Mod 'OutlawMenu' has enabled.txt, starting mod.`). |
| Final ZIP end-to-end | **Pass** — extracted `OutlawMenu-v0.5.23-WithUE4SS.zip` into `ffw zip test [weird] & Bob's space\Extracted WithUE4SS`; archive contained `INSTALL-OUTLAW-MENU.bat`, `DIAGNOSE-OUTLAW-MENU.bat`, `install-outlaw-menu.ps1`, `README-FIRST.txt`, `OutlawMenu-Docs`, `dwmapi.dll`, `ue4ss`; extracted batch installed v0.5.23 into fake Win64 (exit 0, 18 scripts, dwmapi.dll, UE4SS.dll); doctor `[OK]` all file checks + expected `UE4SS.log not found` warning. |
| Final live installer run | **Pass** — ran `release\build-full\install-outlaw-menu.ps1 -SourceDir release\build-full -GameWin64 "C:\Program Files (x86)\Steam\steamapps\common\FarFarWest\FarFarWest\Binaries\Win64" -SkipLaunch -NoPause`: backup `OutlawMenu-Backups\20270101-021412`, `Verified Outlaw Menu v0.5.23`, `SUCCESS! Outlaw Menu v0.5.23 is installed.` |
| Clean v0.5.23 launch | **Pass** — live `OutlawMenu` = 18 scripts + enabled.txt (v0.5.23) + licenses, no DevTest/config/test-command; launched game: `session start v0.5.23`, `journal: crash detection active (no crash_*.dmp found in ue4ss folder)`, hotkeys N/J/H defaults, `menu input guard: 0.20 s click debounce, coalesced render`, `Outlaw Menu v0.5.23 loaded`, `startup toast shown: Outlaw Menu v0.5.23 loaded (bottom-left, 15 s)`, `startup toast hidden after 15 s`; doctor all OK; game running. |
| Release build | **Pass** — `tools/build-release.ps1`: all 9 PASS lines (full + modonly 21 mod files, docs + REFERENCE match, installer scripts match incl. new `DIAGNOSE-OUTLAW-MENU.bat`, loader core 18 files); final package hashes and sizes recorded in `nexus-upload/UPLOAD-CHECKLIST.md`. |
| Not tested | Real UAC prompt mouse click (requires interactive desktop approval; elevation mechanism unit-tested via encoded command); Unicode/emoji folder path (spaces, `&`, apostrophes, brackets tested); Windows PowerShell below 5.1; non-16:9; a malicious/broken third-party UE4SS install; legacy v0.5.22→v0.5.23 in-place update preserving a real user `config.txt` was tested only in temp fake game folders. |
| GitHub `main` | **Pushed** — commit `6ee74600ffef0fa4f781346dcef6345e50dc902b` (`Outlaw Menu v0.5.23: click-spam crash guard, rewritten installer and doctor`) to `jlaiii/far-far-west-outlaw-menu` `main`; push `952e6f6..6ee7460` exit 0. |
| GitHub Release `v0.5.23` | **Published** — release id `506268319`, tag `v0.5.23` at `6ee7460`, `make_latest=true`; API `/releases/latest` = `v0.5.23`; assets uploaded + HTTP 200: `OutlawMenu-v0.5.23-WithUE4SS.zip` 21,835,499 B `sha256:bce088f2…`, `OutlawMenu-v0.5.23-ModOnly.zip` 13,095,048 B `sha256:87a4107b…`, `SHA256SUMS.txt` 198 B `sha256:4ae76cf1…`. |
| GitHub Pages / README | **Verified** — Pages build `built` for `6ee7460`; live site HTTP 200 shows `Outlaw Menu v0.5.23`, v0.5.23 notes and `DIAGNOSE-OUTLAW-MENU.bat`; raw `main/README.md` shows Version 0.5.23. |
| Nexus Mods page 153 | **Updated** — logged-in Nexus UI (Firefox session cookies in headless Edge): Mod version `0.5.23`; new short/full description with v0.5.23 notes, Manual Download (not Vortex), install steps and doctor; Main `Outlaw Menu v0.5.23 - With UE4SS (Recommended)` (20.8 MB) and Optional `Outlaw Menu v0.5.23 - ModOnly (For Existing UE4SS)` (12.5 MB) uploaded via Update existing + Archive existing, changelogs added, both file descriptions updated to v0.5.23. Public page verified: Version 0.5.23, FILES 2, description contains v0.5.23 heading/Manual Download/doctor; ModOnly showed download buttons, WithUE4SS showed `Virus scanning is in progress` at last check (Nexus clears scans on its own). |

### Key live log lines (2027-01-01 02:10–02:14 local)

```
02:10:33 session start v0.5.23 2027-01-01 02:10:33
02:10:33 menu input guard: 0.20 s click debounce, coalesced render
02:10:33 Outlaw Menu v0.5.23 loaded. Insert or F8 opens the menu.
02:10:33 startup toast shown: Outlaw Menu v0.5.23 loaded (bottom-left, 15 s)
02:10:48 startup toast hidden after 15 s
02:11:26 menu click ignored: 0.20 s guard active (22 ignored total)
02:11:53 action aimToggle value=esp
02:11:58 action aimToggle value=esp
02:14:26 [clean install] menu input guard: 0.20 s click debounce, coalesced render
02:14:26 [clean install] Outlaw Menu v0.5.23 loaded: 14 tabs, mod options, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.
```

---

# Outlaw Menu v0.5.22 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.22 (source on GitHub `main`; GitHub Release v0.5.22)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** bottom-left 15-second startup loaded toast and current mod version in ABOUT.

## Results summary (v0.5.22 dev build)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 scripts + DevTest pass `tools/check_lua.py`; startup `Outlaw Menu v0.5.22 loaded`. |
| Startup toast | **Pass** — log `13:00:09.809 startup toast shown: Outlaw Menu v0.5.22 loaded (bottom-left, 15 s)`; screenshot `%TEMP%\ffw-v0522-toast.png` on the boot notice screen shows the bottom-left panel (`OUTLAW MENU v0.5.22 LOADED` / `Mod menu ready - press INSERT or F8 to open`) with dark panel + gold accent, no overlap with game prompts; passive overlay (HitTestInvisible). |
| Toast auto-hide | **Pass** — log `13:00:24.165 startup toast hidden after 15 s`; screenshot `%TEMP%\ffw-v0522-hidden.png` on main menu shows no toast remaining. |
| ABOUT version | **Pass** — opened menu on `tab:about`; screenshot `%TEMP%\ffw-v0522-about.png` shows `Version 0.5.22` under `OUTLAW MENU` with all text fitting the panel. |
| Not live-tested | Boot-to-saloon transition while toast is within its 15 s window; non-16:9 aspect ratios. |
| Clean install | **Pass** — live `OutlawMenu` folder cleaned to v0.5.22 (18 scripts, no `DevTest.lua`, `test-command.txt` or `config.txt`; script bytes match workspace). Restarted game at 13:02:26: `noclip hotkey: N (default)`, `teleport hotkey: J (default)`, `combat noclip hotkey: H (default)`, `saved mod profile: none yet ...`, `Outlaw Menu v0.5.22 loaded`, `13:02:26.667 startup toast shown: Outlaw Menu v0.5.22 loaded (bottom-left, 15 s)`. Game left running. |
| GitHub Release `v0.5.22` | **Published** — release id 502877934, tag `v0.5.22` at commit `37ae009` (`37ae009d4810a56d296ea78ce8e13c753caae717`), `make_latest=true`; API `/releases/latest` returns `v0.5.22`; assets: `OutlawMenu-v0.5.22-ModOnly.zip` (13,078,815 B, `sha256:6ac8d560…`), `OutlawMenu-v0.5.22-WithUE4SS.zip` (21,819,266 B, `sha256:d56211da…`), `SHA256SUMS.txt` (198 B) — all HTTP 200. Build checks PASS. Pages `built` for `37ae009`; live site shows `Outlaw Menu v0.5.22`, v0.5.22 toast note; live README Version 0.5.22. |
| Nexus Mods page 153 | **Updated to v0.5.22** (29 Dec 2026 13:10–13:11 local; logged-in Nexus UI via headless Chromium with Firefox session cookies): title `Outlaw Menu - All-in-One Mod Menu`, Version 0.5.22, new short + full description (`nexus-upload/DESCRIPTION.bbc`), Main `Outlaw Menu v0.5.22 - With UE4SS (Recommended)` + Optional `Outlaw Menu v0.5.22 - ModOnly (For Existing UE4SS)` uploaded via Update existing file + Archive existing file (v0.5.7 archived under Previous files), per-file changelogs + descriptions. Public page verified: Version 0.5.22, FILES 2, IMAGES 12, Last updated 1:11PM, both new files listed; both showed `Virus scanning is in progress` at last check (Nexus clears scans on its own). |

### Key live log lines (2026-12-29 13:00 local)

```
13:00:09.213 Outlaw Menu v0.5.22 loaded: 14 tabs, mod options, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.
13:00:09.809 startup toast shown: Outlaw Menu v0.5.22 loaded (bottom-left, 15 s)
13:00:24.165 startup toast hidden after 15 s
```

---

# Outlaw Menu v0.5.21 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.21 (source on GitHub `main`; GitHub Release v0.5.21)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** Saved mod profile (SAVE MOD SETTINGS), CLEAR ALL HOTKEYS, RESET ALL MOD OPTIONS persistence, PLAYERS toggle-state fix, mod-menu theming.

## Results summary (v0.5.21 dev build)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 mod scripts and `tools/DevTest.lua` pass `tools/check_lua.py`; clean launch `Outlaw Menu v0.5.21 loaded`. |
| Save profile + restart (solo) | **Pass** — toggled god/noRecoil, runSpeed 1.5, damage 1.5, ESP + FOV 25 + mode ALWAYS, Self Revive ON, weather rain/dusk, drop amount 5 @0.4s Gold+Souls, Auto Revive/Auto Heal, noclip speed 10; `modsave` wrote `config.txt` (`profileVersion=1` + all `cheats.*`/`aim.*`/`selfRevive.*`/`world.*`/`drop.*`/`players.*` lines). After game restart startup logged `saved mod profile loaded: combat, aim, self revive, world, drop loop, players`; in saloon `DIAG modprofile` showed all restored values/toggles, `selfRevive enabled=true`, `[World] applied weather=rain time=dusk`, `[SelfRevive] enabled (automatic revive)`; noclip speed 10 and first 3 hotkeys loaded. |
| Clear all hotkeys | **Pass** — real mouse click on `CLEAR ALL HOTKEYS` → log `all mod hotkeys unbound (noclip/teleport/combat)`, config `noclipKey=none`, `teleportKey=none`, `combatKey=none`, `DIAG modprofile hotkeys noclip=Unbound teleport=Unbound combat=Unbound`. |
| Rebind after clear | **Pass** — clicked Noclip key button, pressed N → `noclip hotkey set to N`; config `noclipKey=N`, other two still `none`. |
| Save/Reset clicks | **Pass** — real mouse click on `SAVE MOD SETTINGS` → `mod settings saved to config.txt`; `RESET ALL MOD OPTIONS` → `All mod options and movement values reset. Saved.`, all modules defaults, config cleared (`cheats.toggles.god=0`, `aim.esp=0`, values default) while `noclipKey=N` and `noclipSpeed=10` remained. |
| Team toggles across restart | **Pass (guest + friend Альфарий)** — saved KEEP FROZEN on Альфарий + FREEZE ALL + GIFT 20 EACH; restarted; friend joined → `freezeHold restored for Альфарий applied=true`, `freezeAll toggle ON frozen=1 failed=0`, `saved freezeAll toggle restored`, `giftAll start friends=1 each gold=20 souls=20 uranium=20`, `giftAll complete spawned=60 failed=0 elapsed=0.9s Альфарий g=20 s=20 u=20`, `saved giftAll toggle restored`. Toggled all OFF + reset afterward. |
| UI/layout | **Pass (2560×1440 screenshot `%TEMP%\ffw-v0521-settings2.png`)** — header `OUTLAW MENU` + `MOD MENU - FAR FAR WEST 0.4.0.2`; MOD HOTKEYS shows Unbound buttons; MENU KEYS line; SAVE & LOAD MOD PROFILE panel with SAVE MOD SETTINGS / CLEAR ALL HOTKEYS; CLIENT-SIDE / CO-OP MOD; RESET ALL MOD OPTIONS; footer `mod menu | ... | Save toggles and hotkeys in SETTINGS`. |
| PLAYERS state fix | **Pass** — `buildState`/`state` include `freezeAll`, `giftAll`, `giftCount`; `DIAG modprofile players ... freezeAll=true giftAll=true` observed while toggles were ON. |
| Not live-tested | Saved Drop Loop `active=1` auto-start in a new mission; saved Rainbow Trail ON restore; Aimbot hook toggles (autoCrit/bowHoming/ricochet) pending retry; host (non-guest) and >1 friend cases. |
| Clean install | **Pass** — live `OutlawMenu` folder cleaned to v0.5.21 (18 scripts, no `DevTest.lua`, `test-command.txt` or test `config.txt`; `actions.log` + `last-crash.txt` runtime files only; all script bytes match workspace). Restarted game at 12:55:28: `journal: no new UE4SS crash dump since previous launch (latest crash_2026_12_29_06_23_56.1059478.dmp)`, `noclip hotkey: N (default)`, `teleport hotkey: J (default)`, `combat noclip hotkey: H (default)`, `saved mod profile: none yet ...`, `Outlaw Menu v0.5.21 loaded`. Game left running (process 1). |
| GitHub Release `v0.5.21` | **Published** — release id 502869297, tag `v0.5.21` at commit `4ccac1d` (`4ccac1db26bd982bcb50d2d2c8018c708ca109f7`), `make_latest=true`; API `/releases/latest` returns `v0.5.21`; assets: `OutlawMenu-v0.5.21-ModOnly.zip` (13,076,010 B, `sha256:5c269bac…`), `OutlawMenu-v0.5.21-WithUE4SS.zip` (21,816,461 B, `sha256:38f9b13c…`), `SHA256SUMS.txt` (198 B) — all HTTP 200. Build checks PASS. Pages `built` for `4ccac1d`; live site shows `Outlaw Menu v0.5.21`, `MOD MENU`, `SAVE MOD SETTINGS`, `CLEAR ALL HOTKEYS`; live README Version 0.5.21. |

### Key live log lines (2026-12-29 12:46–12:53 local)

```
12:48:16 mod settings saved to config.txt
12:48:20 all mod hotkeys unbound (noclip/teleport/combat)
12:48:52 saved mod profile loaded: combat, aim, self revive, world, drop loop, players
12:48:52 [Cheats] saved settings restored: 3 toggle(s) ON, 8 value(s) (applied in background)
12:48:52 [Aimbot] saved settings restored: aim=false esp=true mode=ALWAYS priority=SMART fov=25 smooth=70
12:49:35 [SelfRevive] enabled (automatic revive)
12:49:35 [World] applied weather=rain time=dusk rain=true FogDensity=1.1000000238419 [world-change]
12:49:49 action saveSettings value=nil
12:49:55 action clearKeybinds value=nil
12:50:02 noclip hotkey set to N
12:52:40 [Players] freezeHold restored for Альфарий applied=true
12:52:42 [Players] saved freezeAll toggle restored
12:52:46 [Players] giftAll complete spawned=60 failed=0 elapsed=0.9s Альфарий g=20 s=20 u=20 failed=0
12:52:45 [Players] saved giftAll toggle restored
```

---

# Outlaw Menu v0.5.20 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.20 (source on GitHub `main`; GitHub Release v0.5.20)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** DropLoop 300-pickup safety cap and Self Revive runaway guard after the 06:23 UE4SS crash.

## Results summary (v0.5.20 dev build)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 scripts pass `tools/check_lua.py`; startup `Outlaw Menu v0.5.20 loaded`. |
| Crash report on next launch | **Pass** — `CRASH: previous session left a UE4SS crash dump: crash_2026_12_29_06_23_56.1059478.dmp` + last 25 `actions-prev.log` lines (ending with `tab movement`, 7× `cheatAdjust`) copied into `UE4SS.log`. |
| DropLoop cap | **Pass (L_Map_Desert)** — 3 items × 10, 0.30 s: drops at 59/119/179/239/299 pickups; `loop auto-stopped: 321 pickup actors in world (limit 300); collect some before restarting`; second `droptoggle` → `Too many pickups on the ground (321). Collect some before starting the loop.` Game stayed alive, no crash. Test pickups destroyed (`destroyclass` 99 each). |
| Self Revive guard | **Not live-tested** — code path added (`auto revive paused: same ghost still down after 3 attempts` / `5 revives in 3.0 s`); syntax-checked only. |
| Crash analysis | `crash_2026_12_29_06_23_56.1059478.dmp`: AV `0xc0000005` at `UE4SS.dll+0xc77550`, same Lua table fault as 05:12. Before it: `giftAll auto waiting: 506 pickup actors`; DropLoop spawned 810 pickups in 8 s; Self Revive fired #69–#85 every ~0.5 s on a ghost; Combat Noclip on `BP_PlayerGhost_C`; 7 Movement `cheatAdjust` clicks. |
| Not live-tested | Exact heavy combo; Self Revive ghost loop; host (non-guest) case. |
| GitHub Release `v0.5.20` | **Published** — release id 502360489, tag `v0.5.20` at commit `02a176f` (`02a176f94e8ded3e55a965df8210d0327bfde1d5`), `make_latest=true`; API `/releases/latest` returns `v0.5.20`; assets: `OutlawMenu-v0.5.20-ModOnly.zip` (13,065,185 B, `sha256:1fa8c1ee…`), `OutlawMenu-v0.5.20-WithUE4SS.zip` (21,805,636 B, `sha256:9d131aea…`), `SHA256SUMS.txt` (198 B) — all HTTP 200. Build checks PASS. Pages `built` for `02a176f`; live site shows `Outlaw Menu v0.5.20` + 300-pickup cap note; live README Version 0.5.20. Live `OutlawMenu` folder = clean v0.5.20 (18 scripts, no DevTest/test-command; `main.lua`/`DropLoop.lua`/`SelfRevive.lua`/`Players.lua`/`Cheats.lua` hashes match workspace; clean launch `Outlaw Menu v0.5.20 loaded`, `journal: no new UE4SS crash dump`). |

### Key live log lines (2026-12-29 06:25–06:30 local)

```
06:25:34 [OutlawMenu] CRASH: previous session left a UE4SS crash dump: crash_2026_12_29_06_23_56.1059478.dmp
06:25:34 [OutlawMenu] CRASH: action cheatAdjust value=table   (x7 in previous session tail)
06:29:30 [DropLoop] loop ON items=Gold, Souls, Uranium every=0.30s amount=10
06:29:30 [DropLoop] first drop spawned=30 failed=0 items=Gold, Souls, Uranium every=0.30s amount=10
06:29:33 [DropLoop] dropped 299 pickups so far (gold=119 souls=90 uranium=90 failedCalls=0 tracked=0 pulled=0)
06:29:34 [DropLoop] loop auto-stopped: 321 pickup actors in world (limit 300); collect some before restarting
06:29:40 [DropLoop] loop blocked: 321 pickup actors in world (limit 300)
06:29:40 DevTest droptoggle ok=false message=Too many pickups on the ground (321). Collect some before starting the loop.
```

---

# Outlaw Menu v0.5.19 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.19 (source on GitHub `main`; GitHub Release v0.5.19)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** Weapons & Spells Anywhere default ON (saloon gun/spells), KEEP FROZEN and FREEZE ALL toggles, GIFT 20 EACH auto-repeat toggle (10 → 20 each).

## Results summary (v0.5.19 dev build, co-op GUEST)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 `OutlawMenu/Scripts/*.lua` pass `tools/check_lua.py`; startup `Outlaw Menu v0.5.19 loaded`. |
| Weapons & Spells Anywhere (default ON) | **Pass (L_Lobby)** — default ON set `BP_Player_Lobby_C.canUseWeapons=true` and `AC_PlayerItems.isInShootingRange=true`; Q cast Voodoo Heal Area (`BP_Item_SpellCast_Voodoo_HealArea_C` actors 0→1, no shooting-range message); LMB equipped `BP_Item_Winchester_C`. Earlier manual-field test with identical fields showed a muzzle flash firing in the saloon. OFF → `canUseWeapons=false` + `BP_Item_Empty_C`; ON → true again. |
| KEEP FROZEN toggle | **Pass (L_Lobby, friend speidgames)** — `freezeHold ON ... applied=true`; `BP_Manager_Buffs_C.BuffList` Items `n=1` at ~3 s and ~8 s (past the 3 s buff; refresh works); OFF → `freezeHold OFF ... removed=true`, Items `n=0`. |
| FREEZE ALL toggle | **Pass (L_Lobby, friend speidgames)** — `freezeAll toggle ON frozen=1 failed=0 (reapplies every 2.4 s)`; Items `n=1` at ~8 s; OFF → `freezeAll toggle OFF removed=1`, Items `n=0`. |
| GIFT 20 EACH toggle | **Pass (L_Map_Desert, friends Kubaben + KunilingusMaximus)** — ON: `giftAll start friends=2 each gold=20 souls=20 uranium=20`; `complete spawned=120 failed=0 elapsed=0.9s ... g=20 s=20 u=20`; auto-repeat at +5 s: `start friends=1`, `complete spawned=60 ... g=20 s=20 u=20`; another repeat followed; OFF stopped new drops. One auto attempt during host lobby→mission transition logged `giftAll auto start failed: No friends could receive gifts.` (no crash; retry cooldown). |
| 300-pickup cap | Not reached in these short runs (logic unchanged from v0.5.17; auto-wait log at most every 8 s). |
| UI | **Pass** — 2560×1440 screenshots `%TEMP%\ffw-v0519-players.png` (KEEP FROZEN/FREEZE ALL/GIFT 20 EACH labels fit) and `%TEMP%\ffw-v0519-combat.png` (10 toggles incl. Weapons & Spells Anywhere: ON). |
| Not live-tested | 300-pickup cap refusal live; host (non-guest) saloon; friend-side visual confirmation of persistent freeze (verified through replicated BuffList). |
| GitHub Release `v0.5.19` | **Published** — release id 502345281, tag `v0.5.19` at commit `218e458` (`218e458c83adc7b3defc32d7df1fe340fd70dc2f`), `make_latest=true`; API `/releases/latest` returns `v0.5.19`; assets: `OutlawMenu-v0.5.19-ModOnly.zip` (13,061,875 B, `sha256:b175a6cb…`), `OutlawMenu-v0.5.19-WithUE4SS.zip` (21,802,326 B, `sha256:c8c57ea1…`), `SHA256SUMS.txt` (198 B) — all HTTP 200. Build checks PASS (21 files per zip, no helper/config/log/crash artifacts, docs + docs/REFERENCE.md match). Pages `built` for `218e458`; live site shows `Outlaw Menu v0.5.19` + Weapons & Spells Anywhere; live README Version 0.5.19. Live `OutlawMenu` folder = clean v0.5.19 (18 scripts, no DevTest/test-command; `main.lua`/`Cheats.lua`/`Players.lua`/`Util.lua`/`CanvasView.lua` hashes match workspace; startup `Outlaw Menu v0.5.19 loaded`, `journal: no new UE4SS crash dump`). |

### Key live log lines (2026-12-29 06:11–06:17 local)

```
06:10:54 DIAG v04combat[cmd] pawn=BP_Player_Lobby_C ... canUseWeapons=true ... item=BP_Item_Empty_C
06:11:25 DIAG actors[BP_Item_SpellCast] matched=0
06:11:29 DIAG actors[BP_Item_SpellCast] matched=1
06:12:40 [Players] freezeHold ON for speidgames applied=true
06:13:18 DIAG instinfo val Items=<array n=1>
06:13:20 [Players] freezeHold OFF for speidgames removed=true
06:13:23 DIAG instinfo val Items=<array n=0>
06:13:40 [Players] freezeAll toggle ON frozen=1 failed=0 (reapplies every 2.4 s)
06:13:48 DIAG instinfo val Items=<array n=1>
06:13:50 [Players] freezeAll toggle OFF removed=1
06:16:29 [Players] giftAll start friends=2 each gold=20 souls=20 uranium=20 batch=8/type/tick
06:16:30 [Players] giftAll complete spawned=120 failed=0 elapsed=0.9s Kubaben g=20 s=20 u=20 failed=0; KunilingusMaximus g=20 s=20 u=20 failed=0
06:16:34 [Players] giftAll start friends=1 each gold=20 souls=20 uranium=20 batch=8/type/tick
06:16:35 [Players] giftAll complete spawned=60 failed=0 elapsed=0.9s KunilingusMaximus g=20 s=20 u=20 failed=0
06:16:40 [Players] giftAll toggle OFF
```

---

# Outlaw Menu v0.5.18 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.18 (source on GitHub `main`; GitHub Release v0.5.18)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** Menu staying open / glitching when the host starts a mission (PlayerController-owned UMG host left attached across level change).

## Results summary (v0.5.18 dev build)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 `OutlawMenu/Scripts/*.lua` pass `tools/check_lua.py`. |
| Host starts mission with menu open | **Pass** — user reproduced as guest on test build; `UE4SS.log`: `05:37:56 [OutlawMenu] world/controller changed while menu open: menu closed`; screenshot `%TEMP%\ffw-v0518-transition.png` shows no stale menu overlay on the game HUD; no errors. |
| Reopen/close after discard | **Pass** — Insert/F8 opened a fresh PLAYERS menu and closed cleanly (screenshots `%TEMP%\ffw-v0518-open.png`, `%TEMP%\ffw-v0518-closed.png`). |
| Gift-all 5 s cooldown (same session) | **Pass** — `05:38:38` start/complete (30 pickups at Masimus); `05:38:42` click rejected (no start); `05:38:44` start/complete. |
| 300-pickup cap | **Not reached** in this short 1-friend session (code path executed cleanly in solo test v0.5.17; refusal not triggered live yet). |
| Root cause | `CanvasView.Renderer:hide(abandon=true)` skipped `SetVisibility(2)`/`RemoveFromParent` when the world/controller changed; the UMG host is owned by the persistent `PlayerController`, so it stayed on screen across lobby → mission travel while close hid only the new host. Fixed by always cleaning a valid host + `updateVisible` detecting `renderer:isCurrent()==false` and closing/discarding. |
| GitHub Release `v0.5.18` | **Published** — release id 502301246, tag `v0.5.18` at commit `fb887ef` (`fb887ef63a6cff84e3f7447545b873a0b6c6ca63`), `make_latest=true`; API `/releases/latest` returns `v0.5.18`; assets: `OutlawMenu-v0.5.18-ModOnly.zip` (13,055,929 B, `sha256:a674d313…`), `OutlawMenu-v0.5.18-WithUE4SS.zip` (21,796,380 B, `sha256:e37b7af3…`), `SHA256SUMS.txt` (198 B) — all HTTP 200. Build checks PASS. Pages `built` for `fb887ef`; live site shows `Outlaw Menu v0.5.18` + `v0.5.18` level-change note; live README Version 0.5.18. Live `OutlawMenu` folder = clean v0.5.18 (18 scripts, no DevTest/test-command; `main.lua`/`CanvasView.lua`/`MousePanel.lua`/`Players.lua`/`Util.lua` hashes match workspace; clean launch `Outlaw Menu v0.5.18 loaded`, `journal: no new UE4SS crash dump`). |

### Key log lines (2026-12-29 05:37–05:39 local)

```
05:36:55 [Lua] [OutlawMenu] Outlaw Menu v0.5.18 loaded: 14 tabs, ... players ...
05:37:56 [Lua] [OutlawMenu] world/controller changed while menu open: menu closed
05:38:38 [Lua] [OutlawMenu] [Players] giftAll complete spawned=30 failed=0 elapsed=0.4s Masimus g=10 s=10 u=10 failed=0
05:38:42 [Lua] [OutlawMenu] action playerTeam value=giftAll
05:38:44 [Lua] [OutlawMenu] [Players] giftAll start friends=1 each gold=10 souls=10 uranium=10 batch=8/type/tick
05:38:45 [Lua] [OutlawMenu] [Players] giftAll complete spawned=30 failed=0 elapsed=0.3s Masimus g=10 s=10 u=10 failed=0
```

---

# Outlaw Menu v0.5.17 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.17 (source on GitHub `main`; GitHub Release v0.5.17)  
**Game:** Far Far West 0.4.0.2 — CL 5353 — Steam build 27610343, UE 5.8.4  
**Scope:** Crash journal/report, action log fix, PLAYERS gift-all cooldown 5 s + 300-pickup world cap, idle-loop reductions.

## Results summary (v0.5.17 dev build)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 `OutlawMenu/Scripts/*.lua` pass `tools/check_lua.py`. |
| Startup / crash report | **Pass** — first launch: `session start v0.5.17`, `CRASH: previous session left a UE4SS crash dump: crash_2026_12_29_05_12_38.3569781.dmp`, `CRASH: no previous Outlaw Menu action journal was available`; `last-crash.txt` written. Second launch: `journal: no new UE4SS crash dump since previous launch (latest ...)`; previous `actions.log` rotated to `actions-prev.log`. |
| Journal content | **Pass** — `actions.log` captured action + module result lines (`action toggleCheat value=infiniteAmmo`, `action playerTeam value=autoHeal`, `[Players] autoHeal true/false`) and DevTest lines. |
| Crash-with-tail path | **Pass** — simulated newer `crash_2026_12_29_05_25_00.0000000.dmp` (copy, removed after test): startup logged `CRASH: last Outlaw Menu activity before crash (25 lines):` followed by the previous session's journal tail. |
| Action log format | **Pass** — `action playerAction value=freeze` (no more `value=table: 0x...`; menu clicks include `target=<key>`). |
| Gift cooldown + counter | **Pass** — `playerteam:giftAll` solo failed cleanly with `No friends could receive gifts.` (FindAllOf pickup counter ran without error); same command 2 s later returned `Please wait 2.9 s before using that again.` (5 s cooldown). |
| Not re-tested live | 300-pickup cap refusal with friends; attach/combat noclip/noclip boost/aim assist after idle-loop changes in a mission; gift-10 completion (unchanged since v0.5.16). |
| Crash analysis | `crash_2026_12_29_05_12_38.3569781.dmp`: `0xc0000005` at `UE4SS.dll+0xc77550` (Lua table lookup; garbage table pointer bytes `...tPlaye`); 1.4 s after `spawned joker jokerCdrAcid at Пиво`; session had 14 gift-all drops (~840 pickup actors), 2 boss spawns, gift pack, combat noclip on/off, autoHeal/autoRevive/selfRevive, infiniteAmmo/noSpellCd/rapidFire/infiniteDash. Earlier dumps at 03:54/04:21 also inside UE4SS Lua runtime. |
| GitHub Release `v0.5.17` | **Published** — release id 502283912, tag `v0.5.17` at commit `f5b65a0` (`f5b65a02ebecc729eb5cc94fa7240c94ef82f7e7`), title `Outlaw Menu v0.5.17`, `make_latest=true`; API `/releases/latest` returns `v0.5.17`; assets: `OutlawMenu-v0.5.17-ModOnly.zip` (13,053,199 B, `sha256:61f5808f…`), `OutlawMenu-v0.5.17-WithUE4SS.zip` (21,793,650 B, `sha256:67d8c3b4…`), `SHA256SUMS.txt` (198 B) — all HTTP 200. Build checks PASS (21 files per zip, no helper/config/log/crash artifacts, docs + docs/REFERENCE.md match). Pages `built` for `f5b65a0`; live site shows `Outlaw Menu v0.5.17` + `Stability v0.5.17`; live README Version 0.5.17. Live `OutlawMenu` folder = clean v0.5.17 (18 scripts, no DevTest/test-command/config; only runtime `actions.log` + `last-crash.txt`; `main.lua`/`Players.lua`/`Util.lua`/`Noclip.lua`/`DropLoop.lua`/`Aimbot.lua` SHA-256 match workspace). Clean launch `Outlaw Menu v0.5.17 loaded`, `journal: no new UE4SS crash dump since previous launch`. |

### Key live log lines (2026-12-29 05:20–05:23 local)

```
05:20:51 [Lua] [OutlawMenu] session start v0.5.17 2026-12-29 05:20:51
05:20:52 [Lua] [OutlawMenu] CRASH: previous session left a UE4SS crash dump: crash_2026_12_29_05_12_38.3569781.dmp
05:20:52 [Lua] [OutlawMenu] CRASH: no previous Outlaw Menu action journal was available
05:21:25 [Lua] [OutlawMenu] session start v0.5.17 2026-12-29 05:21:25
05:21:25 [Lua] [OutlawMenu] journal: no new UE4SS crash dump since previous launch (latest crash_2026_12_29_05_12_38.3569781.dmp)
05:21:25 [Lua] [OutlawMenu] Outlaw Menu v0.5.17 loaded: 14 tabs, ...
05:21:57 [Lua] [OutlawMenu] CRASH: previous session left a UE4SS crash dump: crash_2026_12_29_05_25_00.0000000.dmp
05:21:57 [Lua] [OutlawMenu] CRASH: last Outlaw Menu activity before crash (25 lines):
05:22:09 [Lua] [OutlawMenu] DevTest playerteam giftAll ok=false message=Please wait 2.9 s before using that again.
```

---

# Outlaw Menu v0.5.16 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.16 (source on GitHub `main`; GitHub Release v0.5.16)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Scope:** PLAYERS team gift changed from `GIFT 500 EACH ALL` to `GIFT 10 EACH ALL` (10 Gold + 10 Souls + 10 Uranium per friend). v0.5.15 auto-aim/auto-shoot/sentry features remain removed; code is clean v0.5.14 plus this change.

## Results summary (v0.5.16)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 `OutlawMenu/Scripts/*.lua` pass `tools/check_lua.py`. |
| Startup log | **Pass** — `Outlaw Menu v0.5.16 loaded: 14 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.` |
| Gift 10 each (as guest) | **Pass** — session with 3 players (local `41` guest; `Nev`, `PeterB`): `playerteam:giftAll` → `[Players] giftAll start friends=2 each gold=10 souls=10 uranium=10 batch=8/type/tick`; `[Players] giftAll complete spawned=60 failed=0 elapsed=0.6s Nev g=10 s=10 u=10 failed=0; PeterB g=10 s=10 u=10 failed=0`. Game stable, no `ERROR` lines. |
| Batching | **Pass** — 10 per type per friend at 8/type/tick finishes in 2 ticks (~0.6 s); 60 total spawn RPCs for 2 friends, all succeeded (`failed=0`). Re-click guard, progress line and RESET ALL cancel unchanged. |
| UI | **Pass** — 2560×1440 screenshot `%TEMP%\ffw-v0516-gift10.png`: `GIFT 10 EACH ALL` button fits the TEAM grid; `ATTACH TO PLAYER` / `DETACH` still present; bottom hint shows 10 Gold / 10 Souls / 10 Uranium per friend. |
| Removed v0.5.15 features | **Pass** — workspace/live scripts contain 0 `autoSmart` / `autoShoot` / `sentry` / `SENTRY TURRET` references; no sentry hotkey/config; Aimbot tick remains 50 ms. |
| GitHub Release `v0.5.16` | **Published** — release id 502257637, tag `v0.5.16` at commit `551f319`, name `Outlaw Menu v0.5.16`, `make_latest=true`; API `/releases/latest` returns `v0.5.16`; assets: `OutlawMenu-v0.5.16-ModOnly.zip` (13,047,644 B, `sha256:c4082533…`), `OutlawMenu-v0.5.16-WithUE4SS.zip` (21,788,095 B, `sha256:baec05ef…`), `SHA256SUMS.txt` (198 B) — all HTTP 200. Build checks PASS. Pages `built` for `551f319`; live site shows `Outlaw Menu v0.5.16` + `Gift 10 Each to All`; live README Version 0.5.16. Live `OutlawMenu` folder = clean v0.5.16 (18 scripts, no DevTest/test-command; `Players.lua`/`main.lua` SHA-256 match workspace; backup `%TEMP%\ffw-mod-clean-v0516`). |

### Key live log lines (2026-12-29 05:00–05:01 local)

```
05:00:18 [Lua] [OutlawMenu] Outlaw Menu v0.5.16 loaded: 14 tabs, ... players ...
05:01:06 [Lua] [OutlawMenu] DIAG players available=true ... count=3 others=2 isHost=false local=41 selected=PeterB ...
05:01:08 [Lua] [OutlawMenu] [Players] giftAll start friends=2 each gold=10 souls=10 uranium=10 batch=8/type/tick
05:01:08 [Lua] [OutlawMenu] DevTest playerteam giftAll ok=true message=Gift drop started at 2 friends: 10 Gold, 10 Souls and 10 Uranium each (batched).
05:01:08 [Lua] [OutlawMenu] [Players] giftAll complete spawned=60 failed=0 elapsed=0.6s Nev g=10 s=10 u=10 failed=0; PeterB g=10 s=10 u=10 failed=0
```

---

# Outlaw Menu v0.5.14 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.14 (source on GitHub `main`; GitHub Release v0.5.14)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Scope:** PLAYERS tab **ATTACH TO PLAYER / DETACH** — stand on the selected friend's head, follow them every frame, keep look/shoot working, detach restores walking.

## Results summary (v0.5.14)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 `OutlawMenu/Scripts/*.lua` pass `tools/check_lua.py`. |
| Startup log | **Pass** — `Outlaw Menu v0.5.14 loaded: 14 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.` |
| Attach (as guest) | **Pass** — `L_Map_Desert`, 3 players (local `41` guest, host + `Ryder4Dead` + one other): `playeract:attach` → `[Players] attach ON target=...Ryder4Dead pawn=... mode=5 headOffset=164.0`; distance `5861 -> 164 cm` (immediately on head). |
| Follow | **Pass** — `playeract:launch` moved Ryder4Dead to `(20982.5,-22696.0,1587.3)` (+280 cm); after 3.3 s `players` distance stayed `164 cm` (follower stayed on head). |
| Look & shoot | **Pass** — focused game, mouse move + left click held 350 ms → ammo `10/113 -> 6/75`; screenshot `%TEMP%\ffw-attach-3.png` shows the view aimed down at Ryder4Dead's hat directly below. No `ERROR` log lines. |
| Input / stability | **Pass** — held W 0.5 s while attached: distance stayed `164 cm`; game stable throughout (guest). |
| Friend visibility | **Pass (user-confirmed)** — user asked their friend, who confirmed they see the attached player on their head. |
| Detach | **Pass** — `playeract:detach` → `attach detach from Ryder4Dead (manual)`; distance `164 -> 522 cm`, normal walking/gravity restored. |
| UI | **Pass** — 2560×1440 screenshot `%TEMP%\ffw-v0514-attach.png`: `ATTACH TO PLAYER` and `DETACH` buttons fit in row 7 of the 3×8 grid; attach hint text fits below the grid. |
| Not live-tested | Target leaving/dying auto-detach, switching targets while attached, Noclip conflict paths, RESET ALL detach — static/code-path only. Long normal walking (follow verified via server launch + held W). |
| GitHub Release `v0.5.14` | **Published** — release id 502229713, tag `v0.5.14` at commit `58779e2`, name `Outlaw Menu v0.5.14`, `make_latest=true`; API `/releases/latest` returns `v0.5.14`; assets: `OutlawMenu-v0.5.14-ModOnly.zip` (13,046,589 B, `sha256:4422c66c…`), `OutlawMenu-v0.5.14-WithUE4SS.zip` (21,787,040 B, `sha256:d76b5959…`), `SHA256SUMS.txt` (198 B) — all HTTP 200. Build checks PASS. Pages `built` for `58779e2`; live site shows `Outlaw Menu v0.5.14` + `attach to player`; live README shows Version 0.5.14. Live `OutlawMenu` folder = clean v0.5.14 (18 scripts, no DevTest/test-command; `Players.lua`/`main.lua` SHA-256 match workspace). |

### Key live log lines (2026-12-29 04:35–04:37 local)

```
04:34:44 [Lua] [OutlawMenu] Outlaw Menu v0.5.14 loaded: 14 tabs, ... players ...
04:35:19 [Lua] [OutlawMenu] DIAG players ... count=3 others=2 isHost=false local=41 selected=Ryder4Dead ...
04:35:19 [Lua] [OutlawMenu] DIAG players list: #1[Ryder4Dead ... status=alive ... dist=5861 ...]
04:35:21 [Lua] [OutlawMenu] [Players] attach ON target=...Ryder4Dead pawn=... mode=5 headOffset=164.0
04:35:21 [Lua] [OutlawMenu] DevTest playeract attach ok=true message=Attached to Ryder4Dead's head. Close the menu to look around and shoot; click DETACH to stop.
04:35:27 [Lua] [OutlawMenu] DIAG players list: #1[Ryder4Dead ... dist=164 ...]
04:35:34 [Lua] [OutlawMenu] [Players] move launch Ryder4Dead via F_SetActorLocRot_Server at (20982.5,-22696.0,1587.3)
04:35:38 [Lua] [OutlawMenu] DIAG players list: #1[Ryder4Dead ... dist=164 ...]
04:36:06 [Lua] [OutlawMenu] DIAG players list: #1[Ryder4Dead ... dist=164 ...]   (after mouse look + shoot + held W)
04:36:11 [Lua] [OutlawMenu] [Players] attach detach from Ryder4Dead (manual)
04:36:11 [Lua] [OutlawMenu] DevTest playeract detach ok=true message=Detached from Ryder4Dead.
04:36:14 [Lua] [OutlawMenu] DIAG players list: #1[Ryder4Dead ... dist=522 ...]
```

---

# Outlaw Menu v0.5.13 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.13 (source on GitHub `main`; GitHub Release v0.5.13)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Scope:** PLAYERS team action `GIFT GOLD TO ALL` → `GIFT 500 EACH ALL`: 500 Gold + 500 Souls + 500 Uranium pickups at every friend, queued and spawned in batches from the players tick; button/hint/state updates; forward-reference fix.

## Results summary (v0.5.13)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 `OutlawMenu/Scripts/*.lua` pass `tools/check_lua.py` after the fix. |
| Startup log | **Pass** — `Outlaw Menu v0.5.13 loaded: 14 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.` |
| Gift 500 each (as guest) | **Pass** — `L_Map_Redwood`, 2 players (host `Ces1lly0`, local `41` guest): `playerteam:giftAll` → `[Players] giftAll start friends=1 each gold=500 souls=500 uranium=500 batch=8/type/tick`; `[Players] giftAll complete spawned=1500 failed=0 elapsed=19.3s Ces1lly0 g=500 s=500 u=500 failed=0`; game process stayed alive, no `ERROR` lines. Actor scan after completion: `BP_Pickable_Gold_C matched=537`, `BP_Pickable_Soul_C matched=51`, `BP_Pickable_Fuel_C matched=500`, `liveActors=3667`. |
| Batching / safety | **Pass** — 1500 spawn RPCs spread over ~63 ticks (19.3 s), ~24 RPCs/tick for 1 friend; no crash; all 1500 calls succeeded (`failed=0`). Clicking while active is rejected (`giftAllJob` guard); `resetAll` clears the job. |
| Bug found & fixed | **Pass** — first live attempt (`L_Map_Desert`, 3 friends) logged `giftAll pump failed: attempt to index a nil value` because `GIFT_ALL_TYPES` was declared below `giftAllRemaining` (Lua forward reference). Constants moved above the helper; re-syntax-checked and re-tested live. |
| UI | **Pass** — 2560×1440 screenshot `%TEMP%\ffw-v0513-gift.png`: `GIFT 500 EACH ALL` button fits in the TEAM grid; message bar shows `Gift drop started at 1 friend: 500 Gold, 500 Souls and 500 Uranium each (batched).`; PLAYERS hint lists the 500-each drop. |
| Not live-tested | **3-friend / 4500-pickup job in one click** (same per-target batching; 1-friend job live-verified). Host-side use not separately retested. |
| GitHub Release `v0.5.13` | **Published** — release id 502220010, tag `v0.5.13` at commit `27da1ea`, name `Outlaw Menu v0.5.13`, not draft/prerelease, `make_latest=true`; API `/releases/latest` returns `v0.5.13`; assets: `OutlawMenu-v0.5.13-ModOnly.zip` (13,040,453 B, `sha256:04602c4e…`), `OutlawMenu-v0.5.13-WithUE4SS.zip` (21,780,904 B, `sha256:b5f00331…`), `SHA256SUMS.txt` (198 B) — all HTTP 200. Build checks PASS (`build-release.ps1 -SkipDesktop`: 21 files, no DevTest/config/log/crash, docs + docs/REFERENCE.md match, loader core 18 files). Pages `built` for `27da1ea`; live site shows `Outlaw Menu v0.5.13` + `Gift 500 Each to All`; live README shows Version 0.5.13. Live `OutlawMenu` folder = clean v0.5.13 (18 scripts, no DevTest/test-command; `Players.lua`/`main.lua` SHA-256 match workspace). |

### Key live log lines (2026-12-29 04:25–04:28 local)

```
04:24:38 [Lua] [OutlawMenu] Outlaw Menu v0.5.13 loaded: 14 tabs, ... players ...
04:25:25 [Lua] [OutlawMenu] [Players] giftAll start friends=3 each gold=500 souls=500 uranium=500 batch=8/type/tick
04:25:25 [Lua] [OutlawMenu] [Players] giftAll pump failed: attempt to index a nil value
04:27:51 [Lua] [OutlawMenu] [Players] giftAll start friends=1 each gold=500 souls=500 uranium=500 batch=8/type/tick
04:27:51 [Lua] [OutlawMenu] DevTest playerteam giftAll ok=true message=Gift drop started at 1 friend: 500 Gold, 500 Souls and 500 Uranium each (batched).
04:28:10 [Lua] [OutlawMenu] [Players] giftAll complete spawned=1500 failed=0 elapsed=19.3s Ces1lly0 g=500 s=500 u=500 failed=0
04:28:22 [Lua] [OutlawMenu] DIAG actors[BP_Pickable_Gold_C] matched=537 liveActors=3666
04:28:26 [Lua] [OutlawMenu] DIAG actors[BP_Pickable_Soul_C] matched=51 liveActors=3667
04:28:28 [Lua] [OutlawMenu] DIAG actors[BP_Pickable_Fuel_C] matched=500 liveActors=3667
```

---

# Outlaw Menu v0.5.12 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.12 (source on GitHub `main`; GitHub Release v0.5.12)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Scope:** PLAYERS tab expansion — player buffs (Freeze / Low Gravity / Speed Boost / Voodoo / Shroom / Clear Buffs), Big Bonk, Spin 180, Drop Uranium, Gift Pack, Spawn Boss on Player, Explosion FX, team Freeze All / Gift Gold All / Clear Buffs All; 3-column action grid; origin location guard; removed dead/risky actions.

## Results summary (v0.5.12)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 `OutlawMenu/Scripts/*.lua` + `tools/DevTest.lua` pass `tools/check_lua.py`. |
| Startup log | **Pass** — `Outlaw Menu v0.5.12 loaded: 14 tabs, ... mission controls, players, teleport, ...`; no module errors. |
| Buffs (as guest) | **Pass** — `buff frozen/lowGravity/speedBoost/voodoo/shroom applied to <name> via F_AddBuff_Server (pawn:ok)`; `BP_Manager_Buffs_C.BuffList.Items` (`instinfo:BP_Manager_Buffs_C|BuffList`) went `n=0 -> n=1` immediately after `freeze` and `n=2` with two active buffs (buff list is replicated from host); `clear buffs <name> removed=5 errors=none`. Player-applicable CDO buffs confirmed: PlayerFrozen 3s, LowGravityField 3.5s, Speed_VeryFast_Lasting 1s (Speed 1024), Voodoo 10s, Shroom 1s (all `canBeAppliedToPlayer=true`). |
| New pranks/gifts | **Pass** — `gift pack at Masimus: gold=2 souls=2 uranium=2` (lobby, ×5 from user clicks) and `gift pack at Cucumis: gold=2 souls=2 uranium=2, Joker "ACID MASTERY"` (mission); `dropped 3 Uranium at Cucumis`; `explosion FX explosionIce2_BreakFreeze_Large at Cucumis/Masimus`; `boss spawner activated on Cucumis via location:ok` (`L_Map_Desert`, live `BP_BossSpawner_C`); `spin Cucumis yaw=335`; `bonk ... -10 hp` (Masimus/Cucumis/Vant_vortex). |
| Team controls | **Pass** — FREEZE ALL applied to 3 friends (`L_Map_Desert`: 3× `buff frozen applied ... (pawn:ok)`); GIFT GOLD TO ALL / BRING ALL TO ME / CLEAR BUFFS ALL wired and logged; BRING ALL moved `Masimus` to `(418.8, 10725.8, 174.0)` and `Mifidron` to `(505.9, 10703.2, 174.0)` in `L_Lobby`; `clear buffs`/`auto-heal` verified in earlier v0.5.11 session (auto-heal healed xBLACKxFEETx +7 repeatedly at 04:15). |
| UI layout | **Pass** — 2560×1440 screenshot of PLAYERS tab in a 3-player saloon: 14-tab bar fits (font 10), left player rows + 8 TEAM buttons, right selected player + 22 buttons in 3×8 grid, bottom message bar (`Gift pack dropped at Masimus ...`). |
| Negative findings / removals | `F_AddImpulse_Server` ("PUSH") produced no pawn movement; 9999-damage "KNOCK OUT" only removed ~25 HP (per-hit damage cap; auto-heal +25) — both removed. `LAUNCH ALL` read two pawns as `(0,0,0)` and sent them to `(0,0,280)` (they recovered; `players` briefly showed status=none) — removed; `locationOf()` now rejects `(0,0,*)` and coordinates >1e6. |
| Live sessions | **Pass (guest)** — 04:14–04:16 `L_Map_Desert` host xBLACKxFEETx (4 players: Cucumis, Vicora, xBLACKxFEETx, 41); 04:18–04:20 `L_Lobby` host Mifidron (3 players: Masimus, Mifidron, 41). Host-side use not separately live-tested (Server RPCs on local PlayerState). |
| GitHub Release `v0.5.12` | **Published** — release id 502211414, tag `v0.5.12` at commit `c12fd44`, name `Outlaw Menu v0.5.12`, not draft/prerelease, `make_latest=true`; API `/releases/latest` returns `v0.5.12`; assets: `OutlawMenu-v0.5.12-ModOnly.zip` (13,036,356 B, digest `sha256:c1d3da3e…`), `OutlawMenu-v0.5.12-WithUE4SS.zip` (21,776,807 B, digest `sha256:fdef496a…`), `SHA256SUMS.txt` (198 B) — all download HTTP 200. Build checks all PASS (`tools/build-release.ps1 -SkipDesktop`: 21 files, no DevTest/config/log/crash, docs + docs/REFERENCE.md match, installers match, loader core 18 files; first compress attempt hit a transient file lock on a staging screenshot, retry passed). Pages build `built` for `c12fd44`; live site shows 14-tab / PLAYERS buffs / `Outlaw Menu v0.5.12`; live README shows Version 0.5.12 and expanded PLAYERS row. |
| Cleanup | **Pass** — live `OutlawMenu` = clean v0.5.12 (18 scripts, no `DevTest.lua`/`test-command.txt`/`config.txt`; SHA-256 of `Players.lua`, `main.lua`, `Teleport.lua` matches workspace; clean v0.5.11 backup at `%TEMP%\ffw-mod-clean-v0511`); saves backed up to `%TEMP%\ffw-save-pre-v0512` and left as played; game process closed after testing. |

### Key live log lines (2026-12-29 04:14–04:21 local)

```
04:14:38 [Lua] [OutlawMenu] [Players] buff frozen applied to Cucumis via F_AddBuff_Server (pawn:ok)
04:14:41 [Lua] [OutlawMenu] DIAG instinfo val Items=<array n=0>
04:15:35 [Lua] [OutlawMenu] [Players] buff frozen applied to Cucumis via F_AddBuff_Server (pawn:ok)
04:15:35 [Lua] [OutlawMenu] DIAG instinfo val Items=<array n=1>
04:14:50 [Lua] [OutlawMenu] [Players] clear buffs Cucumis removed=5 errors=none
04:15:41 [Lua] [OutlawMenu] [Players] explosion FX explosionIce2_BreakFreeze_Large at Cucumis
04:15:52 [Lua] [OutlawMenu] [Players] boss spawner activated on Cucumis via location:ok
04:15:59 [Lua] [OutlawMenu] [Players] bonk Cucumis -9999 hp via F_DamageActor_Server
04:15:59 [Lua] [OutlawMenu] [Players] heal Cucumis +25 via F_HealPlayer_Server
04:16:10 [Lua] [OutlawMenu] [Players] buff frozen applied to Cucumis via F_AddBuff_Server (pawn:ok)
04:16:10 [Lua] [OutlawMenu] [Players] buff frozen applied to Vicora via F_AddBuff_Server (pawn:ok)
04:16:10 [Lua] [OutlawMenu] [Players] buff frozen applied to xBLACKxFEETx via F_AddBuff_Server (pawn:ok)
04:16:18 [Lua] [OutlawMenu] [Players] move launchAll Cucumis via F_SetActorLocRot_Server at (0.0,0.0,280.0)
04:19:14 [Lua] [OutlawMenu] [Players] explosion FX explosionIce2_BreakFreeze_Large at Masimus
04:19:22 [Lua] [OutlawMenu] [Players] buff shroom applied to Masimus via F_AddBuff_Server (pawn:ok)
04:19:26 [Lua] [OutlawMenu] [Players] buff voodoo applied to Masimus via F_AddBuff_Server (pawn:ok)
04:19:33 [Lua] [OutlawMenu] [Players] dropped 3 Uranium at Masimus
04:19:33 [Lua] [OutlawMenu] [Players] gift pack at Masimus: gold=2 souls=2 uranium=2
04:20:22 [Lua] [OutlawMenu] [Players] move bringAll Masimus via F_SetActorLocRot_Server at (418.8,10725.8,174.0)
04:20:22 [Lua] [OutlawMenu] [Players] move bringAll Mifidron via F_SetActorLocRot_Server at (505.9,10703.2,174.0)
04:20:25 [Lua] [OutlawMenu] [Players] buff frozen applied to Masimus via F_AddBuff_Server (pawn:ok)
04:20:26 [Lua] [OutlawMenu] [Players] clear buffs Masimus removed=5 errors=none
```

---

# Outlaw Menu v0.5.11 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.11 (source on GitHub `main`; GitHub Release v0.5.11)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Scope:** new 14th **PLAYERS** tab — co-op player list + player actions (teleport to, bring, heal, revive, drop gold/souls/Joker, spawn prop, launch, bonk) + team controls (Auto Revive, Auto Heal, Revive All, Heal All, Bring All), rate-limited, via Server RPCs on own PlayerState.

## Results summary (v0.5.11)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 18 `OutlawMenu/Scripts/*.lua` + `tools/DevTest.lua` pass `tools/check_lua.py`. |
| Startup log | **Pass** — `Outlaw Menu v0.5.11 loaded: 14 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.`; no module errors. |
| Player list (co-op guest) | **Pass** — `playersprobe`/`players` in L_Lobby, L_Map_Canyon, L_Map_FarWest: 2–3 players with names `41`, `In the middle of smt`, `Clover`, `NinjaJson`, `Vant_vortex`; `GetPlayerName()` returns FString userdata -> real name; `GetPawn()` maps PS to `BP_Player_C`/`BP_Player_Lobby_C`; `PlayerArray` count 2–3. |
| BRING PLAYER TO ME | **Pass (guest)** — `move bring In the middle of smt via F_SetActorLocRot_Server at (-49.5,13275.6,352.7)`; target pawn location later at (-50,13276,745) after LAUNCH; local distance 426 → 140 cm; visible on guest copy. |
| LAUNCH PLAYER UP | **Pass then issue** — moved host upward (`Z 352.7 → 692.7 → 994.7 → 1272.1 → 1555.0`); six clicks in 3 s crashed the game (`crash_2026_12_29_03_54_47`) -> added 2 s cooldown and lowered to +280 cm. |
| TELEPORT TO PLAYER | **Pass (guest)** — `[Teleport] teleport player Clover -> (-26604.0,35983.5,2082.6)`; `players` distance 48780 → 208 cm; position stuck afterwards. |
| DROP GOLD / DROP SOULS | **Pass (guest)** — `[Players] dropped 3 Gold at ...` / `dropped 3 Souls at Clover`; live `BP_Pickable_Gold_C` / `BP_Pickable_Soul_C` actors found in `L_Map_Canyon` via `instinfo`. |
| SPAWN PROP ON PLAYER | **Pass (guest)** — `[Players] spawned Chair on Clover`; live `BP_PhysicObject_Chair_C` found in the mission. |
| DROP SELECTED JOKER | **Pass (guest)** — `[Players] spawned joker jokerCdrAcid at Vant_vortex`; message `Dropped "ACID MASTERY" at Vant_vortex.` |
| BONK (PRANK -10 HP) | **Pass (guest)** — `bonk Vant_vortex -10 hp via F_DamageActor_Server`; host health 130 → 114.67 (first test) and downed after ~13 bonks in the auto-revive test. DamageType `BP_DamageType_Melee_C`. |
| HEAL TO FULL | **Pass (guest)** — `heal Vant_vortex +20 via F_HealPlayer_Server` (114.67 → 128.08), `heal Vant_vortex +76` (44 → 120.4 → 130 regen). |
| AUTO HEAL | **Pass (guest)** — `playerteam:autoHeal` ON; bonk 130 → 120; `heal Vant_vortex +10 via F_HealPlayer_Server` / `auto-heal sent to Vant_vortex`; `players` 130.0/130.0, `heals=2`; toggled OFF. |
| AUTO REVIVE / REVIVE PLAYER | **Pass (guest)** — `playerteam:autoRevive` ON; host downed (`status=down hp=0.0/130.0 revivable=true`) at 04:04:58.79 → `revive attempt Vant_vortex (auto) via ps:ok,ghost:ok` 04:04:58.93 → `revive confirmed Vant_vortex (auto) revives=1` 04:04:59.24 (`status=alive hp=44.0/130.0`). Auto toggled OFF after. Engine warning only for unowned target-PS call (`No owning connection for actor BP_PlayerState_C_...: Function F_RevivePlayer will not be processed`), removed from final code. |
| HEAL ALL / REVIVE ALL / BRING ALL | **Not separately live-tested** — HEAL ALL returned `No friends need healing right now.` when the host was already at 130/130 (same code path as HEAL which passed); REVIVE ALL uses the same `attemptRevive` as AUTO REVIVE; BRING ALL uses the same `moveActor` as BRING. |
| Cooldowns/rate limits | **Applied** — every player action has a cooldown (see `Players.lua`); rapid LAUNCH crash fixed by 2 s launch cooldown + +280 cm height; no crash during subsequent heal/auto-revive/bonk tests. |
| Host-side PLAYERS use | **Not live-tested** — all live co-op tests were as guest (`isHost=false` in `playersprobe`); the same functions are Server RPCs on the local PS and should run locally on the host (offline same path). |
| GitHub Release `v0.5.11` | **Published** — release id 502194442, tag `v0.5.11` at commit `ad4aff4`, name `Outlaw Menu v0.5.11`, not draft/prerelease, `make_latest=true`; API `/releases/latest` returns `v0.5.11`; assets: `OutlawMenu-v0.5.11-ModOnly.zip` (13,027,571 B, digest `sha256:b6e66a43…`), `OutlawMenu-v0.5.11-WithUE4SS.zip` (21,768,022 B, digest `sha256:d5177ef3…`), `SHA256SUMS.txt` (198 B) — all download HTTP 200. Build checks all PASS (`tools/build-release.ps1 -SkipDesktop`: 21 files, no DevTest/config/log/crash, docs + docs/REFERENCE.md match, installers match, loader core 18 files). Pages build `built` for `ad4aff4`; live site shows 14-tab / PLAYERS / `Outlaw Menu v0.5.11`. |
| Cleanup | **Pass** — live `OutlawMenu` folder replaced with clean v0.5.11 (18 scripts, no `DevTest.lua`, `test-command.txt` or `config.txt`; SHA-256 of `Players.lua`, `main.lua`, `Teleport.lua` matches workspace; backup of the previous clean v0.5.7 install at `%TEMP%\ffw-mod-live-clean-v057-0346`); saves backed up to `%TEMP%\ffw-save-pre-v0511b` and left as played (not restored); the user's running game was left open. |

### Key live log lines (2026-12-29 03:52–04:06 local)

```
03:52:26 [Lua] [OutlawMenu] Outlaw Menu v0.5.11 loaded: 14 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.
03:54:19 [Lua] [OutlawMenu] [Players] move bring In the middle of smt via F_SetActorLocRot_Server at (-49.5,13275.6,352.7)
03:54:35 [Lua] [OutlawMenu] [Players] dropped 3 Gold at In the middle of smt
03:54:42 [Lua] [OutlawMenu] [Teleport] teleport player In the middle of smt -> (375.0, 13210.6, 347.7)
03:57:58 [Lua] [OutlawMenu] [Players] dropped 3 Gold at Clover
03:58:58 [Lua] [OutlawMenu] [Players] teleport to Clover ok
03:59:07 [Lua] [OutlawMenu] [Players] spawned Chair on Clover
03:59:10 [Lua] [OutlawMenu] [Players] dropped 3 Souls at Clover
04:03:36 [Lua] [OutlawMenu] [Players] bonk Vant_vortex -10 hp via F_DamageActor_Server
04:03:40 [Lua] [OutlawMenu] [Players] heal Vant_vortex +20 via F_HealPlayer_Server
04:03:52 [Lua] [OutlawMenu] [Players] heal Vant_vortex +10 via F_HealPlayer_Server
04:03:52 [Lua] [OutlawMenu] [Players] auto-heal sent to Vant_vortex
04:04:58 [Lua] [OutlawMenu] [Players] revive attempt Vant_vortex (auto) via ps:ok,ghost:ok
04:04:59 [Lua] [OutlawMenu] [Players] revive confirmed Vant_vortex (auto) revives=1
04:05:11 [Lua] [OutlawMenu] [Players] heal Vant_vortex +76 via F_HealPlayer_Server
04:05:32 [Lua] [OutlawMenu] [Players] spawned joker jokerCdrAcid at Vant_vortex
```

---

# Outlaw Menu website simplification — test evidence

**Date:** 29 December 2026  
**Scope:** docs-only — GitHub Pages site (`docs/index.html` rewritten as one self-contained static page with inline CSS and no JavaScript; `styles.css`, `script.js` and unused WebP copies deleted). Mod source unchanged (v0.5.10).

| Area | Result |
| --- | --- |
| Page weight | **Pass** — `index.html` 7,521 bytes; 0 scripts, 0 stylesheet links, no external fonts; 4 image requests: `tab-resources.webp` 68,474 B, `thumbs/tab-combat.webp` 8,756 B, `thumbs/tab-mission.webp` 9,550 B, `thumbs/mission-esp.webp` 10,030 B (~104 KB total on first view; previously 250+ KB CSS/JS/HTML + 6 gallery images). |
| CSS effects | **Pass** — 28 inline rules, 0 references to animation/transition/@keyframes/box-shadow/gradient/filter/backdrop; `scroll-behavior: auto`; system font stack (Segoe UI). |
| Rendering | **Pass** — headless Chromium: desktop 1365×768 DOMContentLoaded 15.8 ms, body height 2112 px, no horizontal overflow; mobile 390×844 overflow 0 px; 4 sections (Tabs / Screenshots / Install / About), 13 tab rows, all 4 images load, friends-only note present, links correct (Download / GitHub / Nexus Mods / Reference / README). |
| Deleted assets | `docs/styles.css`, `docs/script.js`, `site-img/{tab-about,tab-combat,tab-mission,tab-jokers}.webp`, `site-img/thumbs/{tab-about,tab-jokers,tab-resources}.webp`. Kept `tab-resources.webp`, `mission-esp.webp`, `menu-aimbot.webp`, `thumbs/{tab-combat,tab-mission,mission-esp}.webp`. |

---

# Outlaw Menu v0.5.10 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.10 (source update on GitHub `main`, not packaged as a release)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Scope:** co-op with friends as host or guest (Drop Loop host gate removed, God Mode guest gate removed + Self Revive safety revive while God Mode is ON, single friends-only note in SETTINGS/ABOUT), simplified README + `docs/REFERENCE.md`, docs and website co-op wording.

## Results summary (v0.5.10)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 17 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py` after the final edits. |
| Startup log | **Pass** — `Outlaw Menu v0.5.10 loaded. Insert or F8 opens the menu.` then `Outlaw Menu v0.5.10 loaded: 13 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`; no `[OutlawMenu] ERROR` lines. |
| Saloon state (offline) | **Pass** — `STATE cheats available=true ... toggles{god:off,...}`; `STATE selfrevive ... enabled=false auto=true godSafety=false revives=0 inMission=false`; `dropstate ... inMission=false isHost=true friendsOnly=true ... reason=Enter a mission first`. `cheat:god` -> `ok=true message=God Mode: ON.`; `STATE cheats` shows `god:on`; `STATE selfrevive ... enabled=false auto=true godSafety=true`. |
| God Mode safety revive (Woodlands mission, God Mode ON, Self Revive toggle OFF) | **Pass** — `STATE selfrevive ... enabled=false auto=true godSafety=true revives=0 inMission=true`; `callfn:BP_Player_C:F_RequestDeath_Client` -> 40 ms later `[SelfRevive] auto revived #1; health restored; protection=false`; `STATE selfrevive ... godSafety=true revives=1 inMission=true protectionRemaining=0.56`. |
| Drop Loop in mission (offline host, v0.5.10 ungated code path) | **Pass** — `droptoggle` -> `ok=true message=Item drop loop: ON - Gold, every 0.30 s, 1 per drop.`; `[DropLoop] loop ON items=Gold every=0.30s amount=1`; `first drop spawned=1 failed=0`; `dropstate active=true inMission=true isHost=true friendsOnly=true ... dropped=10 gold=10 ... failed=0 tracked=3 pulled=8`; `droptoggle` OFF -> `loop OFF total=16 gold=16 ... pulled=12` / `ok=true message=Item drop loop: OFF (16 pickups dropped).`; final `dropstate active=false inMission=true isHost=true friendsOnly=true ... dropped=16 gold=16 ... failed=0 tracked=0 pulled=15`. No host/guest block path remains. |
| Self Revive toggle (God Mode OFF) | **Pass** — `cheat:god` -> OFF; `selfrevive` -> `ok=true message=Self Revive: ON...`; `STATE selfrevive ... enabled=true auto=true godSafety=false revives=1 inMission=true`; forced death -> `[SelfRevive] auto revived #2; health restored; protection=true`; `revives=2`; `[SelfRevive] 3s protection ended`; `resetcheats` -> `ok=true`; final `STATE cheats ... god:off` and `STATE selfrevive ... enabled=false auto=true godSafety=false revives=0`. |
| Co-op guest behaviour | **Not live-tested (single client)** — code paths verified statically: no `isHostPlayer` gate in `DropLoop.missionReady`/`toggleLoop` or `Cheats.toggleAvailability`/`applyGod`/`tick`; `SelfRevive.tick` runs while God Mode is ON (`Cheats.isGodModeOn`); `DropLoop.state()` returns `friendsOnly=true, isHost=<bool>`. Prior user co-op log evidence (2026-12-29 session, old prompt build): `BP_PlayerGhost_C:F_Revive_Server` revives worked repeatedly as a guest and `BP_PlayerState_C:F_SpawnActor_Server` spawned pickups as a guest before the game removed the guest from a random matchmade lobby ("The ban hammer has spoken!"). The friends-only rule is now a single small SETTINGS/ABOUT note. |
| GitHub Release `v0.5.10` | **Published** — release id 502163352, tag `v0.5.10` at commit `0cd10b5`, name `Outlaw Menu v0.5.10`, not draft/prerelease, `make_latest=true`; API `/releases/latest` returns `v0.5.10`; 3 assets uploaded: `OutlawMenu-v0.5.10-ModOnly.zip` (13,007,678 B, GitHub digest `sha256:7cbca172…`), `OutlawMenu-v0.5.10-WithUE4SS.zip` (21,748,129 B, digest `sha256:0eaf9dc3…`), `SHA256SUMS.txt` (198 B) — all download HTTP 200; releases page lists `v0.5.10` first. Nexus Mods remains v0.5.7 (not uploaded). |
| Release archives (v0.5.10) | **Pass** — `tools/build-release.ps1 -SkipDesktop`: full/modonly mod files match source (20 files, 17 scripts, no DevTest/config/log/crash), docs + `docs/REFERENCE.md` match source, installers match, WithUE4SS loader core matches vendor (18 files); `OutlawMenu-v0.5.10-ModOnly.zip` 13,007,678 B SHA-256 `7CBCA172330422AE3E73495EA38EB7E19DD1C547580433890973D49FE2094E6B`, `OutlawMenu-v0.5.10-WithUE4SS.zip` 21,748,129 B SHA-256 `0EAF9DC3609E58A3593D5E7B2CA917FC56283B4C762035089171E917ED637F75`; both pass `zipfile.testzip()` (None), 20 mod entries / 17 scripts, `enabled.txt` and `OutlawMenu-Docs/docs/REFERENCE.md` present, ModOnly has no UE4SS.dll/dwmapi.dll. `release/README-FIRST.txt` updated to v0.5.10. |
| Docs / website | **Applied** — README rewritten from ~70 KB to ~6 KB; detailed tabs/how-it-works/limitations/troubleshooting moved to `docs/REFERENCE.md` (~63 KB); `AGENTS.md`, `docs/DEVELOPING.md`, `docs/TESTING.md`, `docs/index.html` updated to co-op wording (no "host-only / own hosted session only" wording left in active docs). |
| Clean up / restore | **Pass** — live `OutlawMenu` restored from `%TEMP%\ffw-mod-clean-v057-c` (20 files, 17 scripts, no `DevTest.lua`, `test-command.txt` or `config.txt`); saves restored from `%TEMP%\ffw-save-pre-v0510` (`.save` sha256 `e47a7121c132933e6e4ebe84671583d58026dee3569084aad2e31fc0ad3a6c86`, `.bak` `ce9dbc86d82e073dc70b891f56d614ebce1f02f4ccde44264bde9bb644550ae1`); game closed. |

### Details from the live dev log (2026-12-29 03:26–03:36 local)

```
03:26:37 [Lua] [OutlawMenu] Outlaw Menu v0.5.10 loaded. Insert or F8 opens the menu.
03:26:37 [Lua] [OutlawMenu] Outlaw Menu v0.5.10 loaded: 13 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.
03:28:57 [Lua] [OutlawMenu] DevTest auto-opened the menu in BP_Player_Lobby_C ...
03:29:32 [Lua] [OutlawMenu] STATE cheats available=true reason= toggles{god:off,...}
03:29:32 [Lua] [OutlawMenu] STATE selfrevive available=true reason= enabled=false auto=true godSafety=false revives=0 inMission=false protectionRemaining=0.00 lastError=
03:29:34 [Lua] [OutlawMenu] DevTest dropstate active=false inMission=false isHost=true friendsOnly=true interval=0.30 amount=1 dropped=0 gold=0 souls=0 uranium=0 failed=0 tracked=0 pulled=0 reason=Enter a mission first (pickups only drop during a mission). items[gold=true,souls=false,uranium=false]
03:29:59 [Lua] [OutlawMenu] DevTest cheat god ok=true message=God Mode: ON.
03:30:01 [Lua] [OutlawMenu] STATE cheats available=true reason= toggles{god:on,...}
03:30:01 [Lua] [OutlawMenu] STATE selfrevive available=true reason= enabled=false auto=true godSafety=true revives=0 inMission=false protectionRemaining=0.00 lastError=
03:35:53 [Lua] [OutlawMenu] DIAG v06snap[mission] ... ctrlPawn=BP_Player_C /Game/Levels/L_Map_Woodlands...
03:35:54 [Lua] [OutlawMenu] STATE selfrevive available=true reason= enabled=false auto=true godSafety=true revives=0 inMission=true protectionRemaining=0.00 lastError=
03:36:00 [Lua] [OutlawMenu] DIAG callfn BP_Player_C.F_RequestDeath_Client ok=true args=0 results=0 []
03:36:00 [Lua] [OutlawMenu] [SelfRevive] auto revived #1; health restored; protection=false
03:36:03 [Lua] [OutlawMenu] STATE selfrevive available=true reason= enabled=false auto=true godSafety=true revives=1 inMission=true protectionRemaining=0.56 lastError=
03:36:05 [Lua] [OutlawMenu] [DropLoop] loop ON items=Gold every=0.30s amount=1
03:36:05 [Lua] [OutlawMenu] DevTest droptoggle ok=true message=Item drop loop: ON - Gold, every 0.30 s, 1 per drop.
03:36:05 [Lua] [OutlawMenu] [DropLoop] first drop spawned=1 failed=0 items=Gold every=0.30s amount=1
03:36:08 [Lua] [OutlawMenu] DevTest dropstate active=true inMission=true isHost=true friendsOnly=true interval=0.30 amount=1 dropped=10 gold=10 souls=0 uranium=0 failed=0 tracked=3 pulled=8 reason= items[gold=true,souls=false,uranium=false]
03:36:10 [Lua] [OutlawMenu] [DropLoop] loop OFF total=16 gold=16 souls=0 uranium=0 pulled=12
03:36:10 [Lua] [OutlawMenu] DevTest droptoggle ok=true message=Item drop loop: OFF (16 pickups dropped).
03:36:12 [Lua] [OutlawMenu] DevTest dropstate active=false inMission=true isHost=true friendsOnly=true interval=0.30 amount=1 dropped=16 gold=16 souls=0 uranium=0 failed=0 tracked=0 pulled=15 reason= items[gold=true,souls=false,uranium=false]
03:36:18 [Lua] [OutlawMenu] DevTest cheat god ok=true message=God Mode: OFF.
03:36:19 [Lua] [OutlawMenu] DevTest selfrevive ok=true message=Self Revive: ON. You are revived automatically when you would die (3 seconds protection).
03:36:21 [Lua] [OutlawMenu] STATE selfrevive available=true reason= enabled=true auto=true godSafety=false revives=1 inMission=true protectionRemaining=0.00 lastError=
03:36:23 [Lua] [OutlawMenu] DIAG callfn BP_Player_C.F_RequestDeath_Client ok=true args=0 results=0 []
03:36:23 [Lua] [OutlawMenu] [SelfRevive] auto revived #2; health restored; protection=true
03:36:26 [Lua] [OutlawMenu] STATE selfrevive available=true reason= enabled=true auto=true godSafety=false revives=2 inMission=true protectionRemaining=0.16 lastError=
03:36:26 [Lua] [OutlawMenu] [SelfRevive] 3s protection ended
03:36:29 [Lua] [OutlawMenu] DevTest resetcheats ok=true message=All cheats and movement values reset.
03:36:30 [Lua] [OutlawMenu] STATE selfrevive available=true reason= enabled=false auto=true godSafety=false revives=0 inMission=true protectionRemaining=0.00 lastError=
```

---

# Outlaw Menu v0.5.9 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.9 (source update on GitHub `main`, not packaged as a release)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Scope:** new 13th **ABOUT** tab (mod summary, GitHub + website links, author jlaiii, made-with-AI note, disclaimer) and the GitHub Pages website in `docs/` (plus repo About/homepage links).

## Results summary (v0.5.9)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 17 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py` after the final edits. |
| ABOUT tab render (offline saloon, dev build, 2560×1440) | **Pass** — startup log `Outlaw Menu v0.5.9 loaded: 13 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`; `tab:about` → `action tab value=about` / `DevTest tab activeTab=about`; `STATE menu activeTab=about visible=true captureKey=false message= messageIsError=false moduleLoadErrors=none ...`. 13 tab buttons fit the tab bar (font 11) with ABOUT highlighted; all five panels (OUTLAW MENU summary, MADE WITH AI, LINKS, PROJECT, FAN PROJECT / DISCLAIMER) are readable with no overlap or clipping. Screenshot `docs/screenshots/tab-about.jpg` (2560×1440 JPEG q85, 213,590 bytes; repo copy `screenshots/tab-about.jpg`). |
| ABOUT tab content | **Pass** — shows `github.com/jlaiii/far-far-west-outlaw-menu`, `jlaiii.github.io/far-far-west-outlaw-menu`, `jlaiii - github.com/jlaiii`, "DeepSeek" / "OMP", "Everything here - the mod code, docs and this menu - was built with AI", and the fan-project disclaimer. |
| Startup log / tab count | **Pass** — `Outlaw Menu v0.5.9 loaded. Insert or F8 opens the menu.` then `Outlaw Menu v0.5.9 loaded: 13 tabs, ...`; no `[OutlawMenu] ERROR` lines. |
| GitHub Pages site (local preview, headless Chromium) | **Pass** — desktop 1365×768 and mobile 390×844: title `Outlaw Menu — Far Far West mod menu`, 13 feature cards, 6 gallery shots, sections (hero, features, showcase, install, about, footer) render; mobile `document.documentElement.scrollWidth == window.innerWidth == 390`; nav/section highlighting, reveal animations, counters and gallery rotation work; 0 console errors. Files: `docs/index.html`, `styles.css`, `script.js`, `site-img/*.webp`, `site-img/thumbs/*.webp`, `.nojekyll`. |
| Site performance pass 1 (user: "very laggy slow sluggish") | **Applied** — images WebP 1400×788 (32–88 KB) + 420×236 thumbs (4–10 KB), gallery on-demand `data-src`; total site images 2.5 MB → 435 KB (~70% fewer decoded pixels per image); removed `backdrop-filter` blurs, blurred animated orbs, spinning conic gradient, h1 shimmer repaint, fixed masked grid bg. |
| Site performance pass 2 (user: "still very like unoptimized") | **Applied** — static-first: zero continuous CSS animations and zero JS timers (removed scrolling marquee → static tab strip, particles, floating frame/cards, pulse ring, button sheen, AI-card glow pulse, auto-rotating gallery); manual gallery via thumbnails/click with on-demand `data-src`; only one-shot reveals/counters + hover/pointer interactions remain; README embedded screenshots switched to WebP derivates (`docs/site-img/tab-resources.webp` 68 KB, `menu-aimbot.webp` 63 KB, `mission-esp.webp` 91 KB) instead of 413–562 KB JPGs; CSS/JS `?v=2` cache-bust. Re-verified locally + live: renders desktop/mobile, thumbnails advance the gallery, 0 console errors, 0 horizontal overflow. |
| Clean up / restore | **Pass** — live `OutlawMenu` restored from `%TEMP%\ffw-mod-clean-v057-b` (20 files, 17 scripts, no `DevTest.lua`, `test-command.txt` or `config.txt`); game closed. No save files were written in this round (menu opened and tab switched only). |

### Details from the live dev log (2026-12-29 02:50–02:56 local)

```
02:50:38 [Lua] [OutlawMenu] Outlaw Menu v0.5.9 loaded. Insert or F8 opens the menu.
02:50:38 [Lua] [OutlawMenu] Outlaw Menu v0.5.9 loaded: 13 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.
02:52:56 [Lua] [OutlawMenu] DevTest auto-opened the menu in BP_Player_Lobby_C /Game/Levels/L_Lobby.L_Lobby:PersistentLevel.BP_Player_Lobby_C_2147479819
02:53:54 [Lua] [OutlawMenu] action tab value=about
02:53:54 [Lua] [OutlawMenu] DevTest tab activeTab=about
02:53:56 [Lua] [OutlawMenu] STATE menu activeTab=about visible=true captureKey=false message= messageIsError=false moduleLoadErrors=none
```

---

# Outlaw Menu v0.5.8 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.8 (source fix on GitHub `main`, not packaged as a release)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Scope:** (1) Mission Item Drop Loop (`DropLoop.lua`) offline / own hosted session only (`BP_PlayerState_C.isHost == false` blocks it); (2) God Mode offline / own hosted session only (guest "regens my health but I can still be killed" half-application removed); (3) Self Revive converted to an automatic toggle (no YES/NO prompt, no Y/N keys, no solo time freeze).

## Incident analysis (user report: "game crashed while dropping items", 2026-12-29 ~01:16)

| Item | Finding |
| --- | --- |
| What happened | **Not a crash.** The game removed the player from an online multiplayer session: `FarFarWest-backup-2026.12.29-07.16.40.log` (session 01:12:13–01:16:40) shows `[MP_Join]` at 07.13.48 with `ConnectString=[EOS:0002fe98e92649dfb7d7a8e40cb3f753]` and `LoadMap: EOS:.../Game/Levels/L_Map_FarWest` — the local player was a **client** of a remote host. At `07.16.22:019` the log has `LogFFWNet: net client kick_received: ST_UI_Menu_KickReason The ban hammer has spoken!`, then `UEngine::BroadcastNetworkFailure: FailureType = ConnectionLost` and maps to `L_OpeningCredits?closed` → `L_Disconnected`. |
| Not a crash | The same log ends normally: `All Windows Closed` → `RequestExit(0, UGameEngine::Tick.ViewportClosed)` at 07.16.39 → `Log file closed, 12/29/26 01:16:40`. No `Fatal error`/assert line, no `crash_*.dmp` in Win64, no `Saved\Crashes` folder, and the Windows Application event log has no Application Error / WER event for the game in the last 2 hours. |
| Why the mod is involved | The v0.5.7 drop loop spawns pickups with `BP_PlayerState_C.F_SpawnActor_Server` (a Server RPC). As a guest, those requests go to the other player's host (the game log already shows `No owning connection for actor ... will not be processed` for other RPCs in that session). The host/game removed the guest. The mod is documented as offline games or your own hosted session only. |
| Why the old UE4SS log is gone | The player relaunched at 01:17:12; UE4SS overwrites `ue4ss\UE4SS.log` on every start, so the 01:12 session's Lua log was replaced (the relaunched session loaded v0.5.7 cleanly: `Outlaw Menu v0.5.7 loaded...`, no DevTest, no `[OutlawMenu] ERROR`). |
| Second online session | The relaunch at 01:17:14 joined another matchmade lobby as a client (`ConnectString=[EOS:0002f38103fd49f1a27bfd57bd7815ee]`, `LoadMap: EOS:.../L_Map_Area41` at 07.17.58) and disconnected at 07.20.27 (`EOS_Lobby_NotOwner`, `lobbies/session_not_found` — the lobby was gone; no `kick_received` line). |
| Fix | `DropLoop.lua` host check (`isHostPlayer`, used by `missionReady` which `toggleLoop`, `dropOnce`, `tick` and `state` all go through); guest sessions show `Item drops are offline / own hosted session only - you are a guest in someone else's online session.`, the DROP LOOP button is disabled and no spawn RPC is sent. Details in CHANGELOG 0.5.8. |

## Incident analysis (user reports: God Mode "regents my heath but i can still be killed", Self Revive "should be a toggle not a window popup", 2026-12-29 ~01:31–01:41)

| Item | Finding |
| --- | --- |
| Where the reports came in | Queued user messages in the 2026-12-29 Claude session (`44e4ffb2…`): 01:31:10 `"god mod is not working right it regents my heath but i can still be killed"`, 01:41:36 `"Self Revive should be a toggle not a window popup and it should rev if self auto if its on when i tested this and i pressed yes in the window popup it would not work"`. |
| Session context | `%TEMP%\ffw-user-session-0117-UE4SS.log` (the user's 01:17–01:35 session, clean v0.5.7): God Mode toggled ON at 01:19:31 (`[Cheats] God Mode ON`), then `[Cheats] god: Player state is not ready.` at 01:20:16 / 01:23:45 / 01:25:50 / 01:28:15 / 01:28:41. Self Revive toggled ON at 01:29:54 in a co-op session (`solo=false`), then repeated `lethal hit intercepted; prompt shown (solo=false frozen=false)` / `revived; health restored; protection=false` pairs (01:29:54–01:31+) — the player kept dying and pressing Y to revive. |
| Why God Mode still let the player die | The same session's game log shows the local player was a **guest** in matchmade EOS lobbies (`[MP_Join] Client shadow session on STEAM`, `ConnectString=[EOS:...]`, e.g. join at 01:17:58 `L_Map_Area41`). God Mode wrote local `invincible = true` and topped `playerHeal` up every tick (the visible "health regen"), but the host applies damage, so a lethal hit still swapped the player to `BP_PlayerGhost_C`. |
| Why Self Revive was changed | The v0.5.0–v0.5.7 YES/NO overlay required keyboard Y/N (which could collide with game binds) and the user wanted the toggle to auto-revive. The old log shows `F_Revive_Server` itself worked (revives happened) — the friction was the prompt/keys. v0.5.8 removes the prompt and revives automatically while the COMBAT toggle is ON. |
| No config/provider issue | The 2026-12-29 retrying in Claude Code was a separate DeepSeek `/anthropic` 500/504 issue (see `~/.claude/projects/…ffw-menu-mod/44e4ffb2….jsonl` `system/api_error` records and `~/AppData/Local/Claude-3p/logs/cli-diagnostics.jsonl` `cli_api_retry`); nothing in the mod or these fixes depends on it. |

## Results summary (v0.5.8)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 17 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py` (after the final edits). |
| God Mode – toggle & fields (offline saloon + Woodlands, `isHost=true`) | **Pass** — `cheat:god` → `DevTest cheat god ok=true message=God Mode: ON.`, `instinfo:BP_PlayerState_C` `invincible=true`, `playerHeal=130/130`; OFF → `invincible=false`, `DevTest cheat god ok=true message=God Mode: OFF.` |
| God Mode – real enemy damage (offline Woodlands) | **Pass** — `cheatmenu:spawnBoss` activated `BP_BossSpawner_Cryptic_C_1`; with God Mode ON (02:19:47–02:20:34, 47 s) the player stayed `BP_Player_C` with `playerHeal=130.00`, `invincible=true` in every snapshot (`realGod0/5/10/15/20`); immediately after `resetcheats` (God Mode off) the same enemies killed the player within ~13 s (`ctrlPawn=BP_Leaderboard_C`, `playerHeal=0.00`, `invincible=false` at 02:20:48). |
| God Mode – forced-death RPC caveat | **Observed** — `callfn:BP_Player_C:F_RequestDeath_Client` still swapped to `BP_PlayerGhost_C` with `ps.invincible=true` (raw field, and also with `callfn:BP_PlayerState_C:F_SetGodmode:true`); it is the game's forced-death RPC, not the normal damage path. |
| God Mode – guest gating | **Code path; not live-reproducible solo** — offline session is `isHost=true`, so the button is enabled. The guest test is the same `isHostPlayer` (`BP_PlayerState_C.isHost`; fallback `PlayerController.NetConnection`) used by DropLoop v0.5.8; the disabled COMBAT button prints the reason under the note (`God Mode is offline / own hosted session only ...`). |
| Self Revive – automatic revive (offline Woodlands) | **Pass** — `selfrevive` → `DevTest selfrevive ok=true message=Self Revive: ON. You are revived automatically when you would die (3 seconds protection).`, `STATE selfrevive available=true enabled=true auto=true revives=0 inMission=true`; `callfn:BP_Player_C:F_RequestDeath_Client` at 02:18:25 → `[SelfRevive] auto revived #1; health restored; protection=true` 40 ms later; new `BP_Player_C`, `playerHeal=130.00`, `ps.invincible=true`; `[SelfRevive] 3s protection ended` at 3.0 s → `invincible=false`; mission continued. |
| Self Revive – real enemy death | **Pass** — with a boss and enemies attacking, `[SelfRevive] auto revived #2; health restored; protection=true` at 02:19:16 and protection ended 3.0 s later (state `revives=2`). |
| Self Revive – reset / cleanup | **Pass** — `resetcheats` → `DevTest resetcheats ok=true message=All cheats and movement values reset.`; state `god:off ... selfrevive enabled=false revives=0`. |
| Drop Loop host guard (existing v0.5.8 edit) | **Offline state verified** — `v06snap` reports `ps.isHost=true` in the offline mission; the guest block (`isHost=false`) was not re-run live in this round (needs a real matchmade guest session; code is the identical `isHostPlayer` check). |
| Clean up / restore | **Pass** — live `OutlawMenu` restored from the pre-test backup (20 files, 17 scripts incl. `DropLoop.lua`, no `DevTest.lua`, `test-command.txt` or `config.txt`); saves restored from `%TEMP%\ffw-save-pre-v058` with matching SHA-256 (`.save` `309e9bb3…`, `.save.bak` `0c7204bd…`); game closed. |

### Details from the live dev log (`ue4ss\UE4SS.log`, 2026-12-29 01:54–02:21 local)

```
01:54:08 [Lua] [OutlawMenu] Outlaw Menu v0.5.8 loaded: 12 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.
01:56:27 [Lua] [OutlawMenu] DevTest auto-opened the menu in BP_Player_Lobby_C ... L_Lobby ...
01:57:05 STATE cheats available=true reason= toggles{god:off,...} values{runSpeed:1.0,...}
01:57:05 STATE selfrevive available=true reason= enabled=false auto=true revives=0 inMission=false protectionRemaining=0.00 lastError=
01:57:07 DIAG instinfo val invincible=false | isHost=true | playerHeal=130.0 | playerMaxHeal=130.0
01:57:12 [Cheats] God Mode ON
01:57:12 DevTest cheat god ok=true message=God Mode: ON.
01:57:14 DIAG instinfo val invincible=true | isHost=true | playerHeal=130.0 | playerMaxHeal=130.0
01:57:16 DevTest cheat god ok=true message=God Mode: OFF.      -> invincible=false
02:10:38 DIAG callfn BP_PlayerGhost_C.F_Revive_Server ok=true (ghost timeout had passed; leaderboard)
02:12:38 DIAG callfn BP_PlayerState_C.F_SetGodmode ok=true args=1
02:12:40 DIAG instinfo val invincible=true | playerHeal=130.0
02:12:42 DIAG callfn BP_Player_C.F_RequestDeath_Client ok=true
02:12:45 DIAG v06snap[...] ctrlPawn=BP_PlayerGhost_C ... ps.invincible=true     (forced RPC bypasses invincible)
02:16:41 [CheatMenu] boss spawner activated: BP_BossSpawner_Cryptic_C_1
02:18:21 [SelfRevive] enabled (automatic revive)
02:18:25 DIAG callfn BP_Player_C.F_RequestDeath_Client ok=true
02:18:25 [SelfRevive] auto revived #1; health restored; protection=true
02:18:27 DIAG v06snap[srAfter1] ctrlPawn=BP_Player_C_2147443244 ... ps.playerHeal=130.00 ps.invincible=true
02:18:28 [SelfRevive] 3s protection ended
02:18:32 DIAG v06snap[sr4s] ctrlPawn=BP_Player_C_2147443244 ... ps.invincible=false
02:19:16 [SelfRevive] auto revived #2; health restored; protection=true       (real enemy kill)
02:19:19 [SelfRevive] 3s protection ended
02:19:32 DIAG v06snap[now] ... ps.playerHeal=121.39 ps.invincible=false        (enemies actively hitting)
02:19:47 DevTest cheat god ok=true message=God Mode: ON.
02:19:49 DIAG v06snap[realGod0]  ctrlPawn=BP_Player_C ... ps.playerHeal=130.00
02:19:56 DIAG v06snap[realGod5]  ctrlPawn=BP_Player_C ... ps.playerHeal=130.00
02:20:03 DIAG v06snap[realGod10] ctrlPawn=BP_Player_C ... ps.playerHeal=130.00
02:20:10 DIAG v06snap[realGod15] ctrlPawn=BP_Player_C ... ps.playerHeal=130.00
02:20:17 DIAG v06snap[realGod20] ctrlPawn=BP_Player_C ... ps.playerHeal=130.00
02:20:34 DevTest resetcheats ok=true message=All cheats and movement values reset.
02:20:36 STATE cheats ... god:off ... ; STATE selfrevive ... enabled=false auto=true revives=0
02:20:48 DIAG v06snap[afterReset] ctrlPawn=BP_Leaderboard_C ... ps.playerHeal=0.00 ps.invincible=false
```

_Notes on what was not tested live: the God Mode / Drop Loop guest block requires joining an online session as a client (single offline client available in this round); the Self Revive automatic build was not re-run in a live co-op session (the 2026-12-29 user log proved the same `F_Revive_Server` call works as a client with the old prompt build)._

# Outlaw Menu v0.5.7 — test evidence

**Date:** 29 December 2026  
**Mod:** Outlaw Menu v0.5.7 (published release; Mission Item Drop Loop)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Test sessions:** Offline/LAN saloon (`L_Lobby`) + Woodlands / Canyon (Easy) missions, local player, Steam launch, DevTest helper (local-only) for dev runs; clean release package for the final smoke.  
**Scope:** New MISSION tab bottom panel **Mission Item Drop Loop** (`DropLoop.lua`): drops real Gold / Souls / Uranium pickup actors around the player at a chosen interval and count, collected by the game's own pickup logic; refreshed MISSION tab screenshot.

## Results summary (v0.5.7)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 17 `OutlawMenu/Scripts/*.lua` (incl. new `DropLoop.lua`) and `tools/DevTest.lua` passed `tools/check_lua.py`. |
| Pickup identification | **Pass** — mission HUD top-right icons confirmed as Gold (`pickedUpGolds`), Souls (`pickedUpSouls`), Uranium (`pickedUpUranium`, green bar; built-in Add 10 Uranium → 0 → 10). Real pickup classes found with `findclass`/`prop` probes: `BP_Pickable_Gold_C` (`/Game/GPE/Assets/BP_Pickable_Gold`), `BP_Pickable_Soul_C` (`/Game/GPE/Assets/BP_Pickable_Soul`), `BP_Pickable_Fuel_C` (`/Game/GPE/Assets/BP_Pickable_Fuel` — the Uranium pickup; `F_AddPickedKwart` gives Gold, not Uranium). |
| Spawn probe | **Pass** — `spawnpropserver` of each class near the player raised its HUD counter by 1 (`pickedUpGolds`/`pickedUpSouls`/`pickedUpUranium`); collected actors stay listed at (0,0,0). OverlapBox half-extents 32 cm on all three; auto-pickup magnet reach ≈ 185 cm (uncollected Gold actors sat 188–450 cm from the player). |
| Geometry probe | **Pass (design change)** — (1) 60 cm ring / +20 Z, no assist: 63 Gold dropped → 46 collected (17 scattered 188–450 cm) — rejected. (2) 105 cm ring / −50 Z, no assist: 27 dropped → 16 collected — rejected. Final design: 105 cm ring, −50 Z, track new actors via `FindAllOf` diff and set any >110 cm from the player back to the player's feet (`K2_SetActorLocation`) while tracked (≤3 s), letting the game's own pickup collect them. |
| Gold only loop | **Pass** — 0.30 s / 1 per drop: 67 dropped → `pickedUpGolds=67`; tracked 0; 0 failed calls. |
| All three items, amount 5 | **Pass** — 0.30 s / 5 per drop (50 pickups/s): 682 dropped (Gold 272, Souls 205, Uranium 205) → `pickedUpGolds=272`, `pickedUpSouls=205`, `pickedUpUranium=205`; HUD top-right showed 272 / 205 / 205; tracked 0. |
| All three items, fastest interval | **Pass** — 0.10 s / 1 per drop: 910 dropped (348 / 281 / 281) → counters 348 / 281 / 281; tracked 0. |
| Mission-only / auto-stop | **Pass** — saloon: panel shows `Enter a mission first (pickups only drop during a mission).`, DROP LOOP disabled; `dropstate` inMission=false. `cheatmenu:returnToLobby` while active → `[DropLoop] loop auto-stopped: Enter a mission first ... (dropped=1009)`; state active=false tracked=0. |
| Controls | **Pass** — real foreground clicks: GOLD/SOULS/URANIUM toggles, interval 0.30 → 0.35 → 0.30, amount presets 5 → 1, DROP LOOP ON/OFF, with correct messages. `resetcheats` → interval 0.30, amount 1, items[gold=true,souls=false,uranium=false]. |
| Screenshot | **Pass** — clean build (no DevTest) v0.5.7: Insert opened the menu, foreground click MISSION tab logged `action tab value=mission`; captured and converted `docs\screenshots\tab-mission.jpg` (449,060 bytes, 2560×1440). Other 11 tab screenshots unchanged (version-free header). |
| Build | **Pass** — `tools\build-release.ps1` all 7 PASS lines; final hashes in `release\dist\SHA256SUMS.txt` and HANDOFF v0.5.7 release identity. |
| Clean install / clean launch | **Pass** — final package clean-installed (backup taken automatically) and clean-launched; details in HANDOFF v0.5.7 release state. |
| Save/state safety | **Pass** — saves backed up to `%TEMP%\ffw-save-pre-drop-20261228-235344\` (`.save` SHA-256 `cb108872b1e58089a21cf259d4a005bdbcf504b9a38c417fccefa7e1e60ed800`, `.save.bak` `291c78691beb4c922d252a7e0d9dc722c1b70d9722bdf1c3fbaf3a0fcb597d77`) and restored hash-verified after testing; game stopped; live OutlawMenu clean (20 files incl. `DropLoop.lua`, no DevTest/config/test-command/log/crash dumps). |

### Details from live dev log

```
[00:10:46] action dropLoopToggle value=nil
[00:10:46] [DropLoop] loop ON items=Gold every=0.30s amount=1
[00:10:46] [DropLoop] first drop spawned=1 failed=0 items=Gold every=0.30s amount=1
... (60 cm ring without assist: dropped=63 gold=63 vs pickedUpGolds=46 -> geometry revised)
[00:17:15] (105 cm ring without assist: dropped=27 vs pickedUpGolds=16 -> assist added)
[00:22:01] [DropLoop] loop ON items=Gold every=0.30s amount=1
[00:22:01] [DropLoop] first drop spawned=1 failed=0 items=Gold every=0.30s amount=1
[00:22:15] [DropLoop] dropped 50 pickups so far (gold=50 souls=0 uranium=0 failedCalls=0 tracked=4 pulled=61)
[00:22:20] action dropLoopToggle value=nil
[00:22:20] [DropLoop] loop OFF total=67 gold=67 souls=0 uranium=0 pulled=79
[00:22:24] dropstate active=false ... dropped=67 gold=67 souls=0 uranium=0 failed=0 tracked=0 pulled=81 ...   pickedUpGolds=67
[00:22:44] dropstate ... items[gold=true,souls=true,uranium=true] (amount set to 5 via preset)
[00:22:52] dropstate active=true ... interval=0.30 amount=5 dropped=427 gold=187 souls=120 uranium=120 tracked=37 pulled=343
[00:23:01] dropstate active=false ... dropped=682 gold=272 souls=205 uranium=205 tracked=0 pulled=567   pickedUpGolds=272 pickedUpSouls=205 pickedUpUranium=205
[00:23:28] dropstate active=false interval=0.10 amount=1 dropped=682 ... (interval min reached; 5th - click stayed 0.10)
[00:23:36] dropstate active=true ... dropped=877 gold=337 souls=270 uranium=270 tracked=27 pulled=717
[00:23:42] dropstate active=false interval=0.10 amount=1 dropped=910 gold=348 souls=281 uranium=281 failed=0 tracked=0 pulled=755   pickedUpGolds=348 pickedUpSouls=281 pickedUpUranium=281
[00:23:59] action cheatMenu value=returnToLobby
[00:23:59] [DropLoop] dropped 1009 pickups so far (gold=381 souls=314 uranium=314 failedCalls=0 tracked=23 pulled=827)
[00:23:59] [DropLoop] loop auto-stopped: Enter a mission first (pickups only drop during a mission). (dropped=1009)
[00:24:18] dropstate active=false inMission=false ... dropped=1009 gold=381 souls=314 uranium=314 tracked=0
[00:24:24] resetcheats -> [Cheats] all cheats reset ... dropstate interval=0.30 amount=1 items[gold=true,souls=false,uranium=false]
```

### Remaining limitations (v0.5.7)

- Drop loop live-tested in Woodlands and Canyon (solo Offline/LAN) with the final geometry; verified rates up to 50 pickups/s (amount 5 × all three at 0.30 s) and 30 pickups/s (amount 1 × all three at 0.10 s). The maximum amount 10 × all three at 0.10 s (300/s) was not stress-tested.
- Pickups count toward the in-mission Gold/Souls/Uranium HUD counters and are settled by the game's normal mission-end flow. The loop is client-side/local (offline or own hosted session).
- Intermediate unfixed builds were tested during development (ring 60 and ring 105 cm without assist); the final package contains only the assisted design above.
- All v0.5.6 and earlier limitations remain.

---

# Outlaw Menu v0.5.6 — test evidence

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.5.6 (presentation / screenshots release; no gameplay changes from v0.5.5)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Test session:** Offline/LAN saloon (`L_Lobby`), local player, Steam launch, clean release install (no DevTest helper).  
**Scope:** Menu header no longer shows the mod version (`FAR FAR WEST 0.4.0.2` only); SETTINGS footer no longer shows a version; COMBAT note reordered; all 12 tab screenshots re-captured fresh; Nexus + GitHub presentation.

## Results summary (v0.5.6)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 16 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py`. |
| Build | **Pass** — `tools\build-release.ps1` all 7 PASS lines (first build `F4C69B8C…` / `B94A942E…`; final hashes in HANDOFF / `SHA256SUMS.txt`). |
| Clean install | **Pass** — `Verified Outlaw Menu v0.5.6` (19 files, backup `Win64\OutlawMenu-Backups\20261228-231824`), `diff -rq` identical to `release\build-full\ue4ss\Mods\OutlawMenu`; no config/DevTest/test-command/log. |
| Clean launch log | **Pass** — `Outlaw Menu v0.5.6 loaded. Insert or F8 opens the menu.` / `Outlaw Menu v0.5.6 loaded: 12 tabs, ...`; 0 DevTest lines, 0 `[OutlawMenu] ERROR`, 0 action failures (`%TEMP%\ffw-r13-clean-UE4SS.log`). |
| Version-free UI | **Pass** — F8 header shows `OUTLAW MENU` + `FAR FAR WEST 0.4.0.2` (no `| v0.5.x`); SETTINGS footer reads `Outlaw Menu | Resources, Progress, ... Settings` (no version). The version is still logged at startup. |
| COMBAT note | **Pass** — reads `Rapid Fire: fire delay 0.07 s - tap or hold shoot. Infinite Ammo: magazine and reserve stay full. No Spell Cooldown keeps cooldowns at 0. Self Revive: lethal hits show YES/NO (Y = revive, N = die).` |
| Fresh screenshots | **Pass** — all 12 tabs clicked with real foreground clicks (`action tab value=resources … settings` logged) and captured at 2560×1440: `docs\screenshots\tab-resources.jpg` … `tab-settings.jpg` (12 distinct captures, ~396–427 KB each, JPEG q85). No mod version appears in any tab screenshot. |
| Crash note (first capture attempt) | **Observed once** — during the first capture run the game crashed natively (Fatal Error dialog; crash dump `ue4ss\crash_2026_12_28_23_19_56.2725068.dmp`, archived to `%TEMP%\ffw-r13-crash-231956.dmp`, removed from the live folder) right after switching to the PROGRESS tab; the mod log showed only `action tab value=progress` and no `[OutlawMenu] ERROR`. After relaunching (clean v0.5.6 install, slower tab clicks, 1.4 s pauses) all 12 tabs rendered and captured normally with no further crash. Reproduced status: **not reproduced**; cause unknown (no Outlaw Menu error; v0.5.6 changed only header/footer/note strings). |
| Save/state safety | **Pass** — saves backed up to `%TEMP%\ffw-save-pre-shots-20261228-231823\` (`.save` `cb108872…`, `.save.bak` `291c7869…`) and restored hash-verified; game stopped; live `OutlawMenu` 19 files, no config/DevTest/test-command/log/crash dumps. |

### Remaining limitations (v0.5.6)

- No gameplay changes from v0.5.5; all v0.5.5 and earlier limitations remain.
- The one-off native crash during the first tab-capture run (see table) was not reproduced; keep an eye on PROGRESS-tab switching in normal play.

---

# Outlaw Menu v0.5.5 — test evidence

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.5.5 (local iteration build; Infinite Ammo toggle)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Test sessions:** Offline/LAN saloon (`L_Lobby`) and a Woodlands (Easy) mission (`L_Map_Woodlands`), local player, Steam launch, DevTest helper (local-only, excluded from releases).  
**Scope:** New COMBAT toggle **Infinite Ammo** (`Cheats.lua` `infiniteAmmo`: pins both weapon slots' magazine/reserve ammo to their max in `S_PlayerRuntimeStats.datasWepA/B` on the ~16 ms fast tick and calls `F_RefillAllAmmo_OwningClient` on the 150 ms tick); COMBAT tab reflowed for 9 toggles; DevTest `ammostate`; `state` lists `infiniteAmmo`; refreshed COMBAT tab screenshot.

## Results summary (v0.5.5)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 16 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py`. |
| Saloon availability | **Pass** — `STATE cheats ... toggles{god:off,infiniteDash:off,noReload:off,infiniteAmmo:off,noRecoil:off,rapidFire:off,...}`; `ammostate on=false fields=true | datasWepA=mag 0/0 total 0/0 | datasWepB=mag 0/0 total 0/0`; `cheat:infiniteAmmo` → `Infinite Ammo: ON (magazine and reserve stay full; no reload needed).`, OFF → `Infinite Ammo: OFF.`; placeholder values untouched (0/0). |
| Baseline (mission, toggle off) | **Pass** — 1.2 s LMB hold: `datasWepA=mag 7/10 total 113/113` (down from 10/10; normal drain). |
| Infinite Ammo ON | **Pass** — immediately after ON: `on=true ... datasWepA=mag 10/10 total 113/113` (refilled 7 → 10); after another 1.2 s hold: `mag 10/10 total 113/113`. |
| Rapid Fire + Infinite Ammo | **Pass** — 1.6 s LMB hold (~22 shots at 0.07 s; without pinning this empties the 10-round magazine and triggers reloads): mid-hold `ammostate on=true ... mag 10/10 total 113/113`; after hold `mag 10/10 total 113/113`, `v04combat`: `isReloading=false isPressingShoot=false datasWepA=mag=10/10 total=113/113`; HUD screen showed 10/113 after the spray. |
| OFF / normal drain restored | **Pass** — both toggles OFF: 1.2 s hold → `mag 7/10 total 113/113` (normal ammo use resumes). |
| No Reload regression | **Pass** — `cheat:noReload` ON from `7/10` → next `ammostate` `mag 10/10 total 113/113` (existing toggle unchanged). |
| Reset | **Pass** — `resetcheats` → `[Cheats] all cheats reset`; `state` all toggles off; `ammostate on=false ... 10/10 113/113`. |
| Errors | **Pass** — 0 `[OutlawMenu] ERROR`, 0 action failures, 0 stack traces in the dev log (`%TEMP%\ffw-r11-dev-UE4SS.log`). |
| COMBAT UI layout | **Pass** — 9 toggles rendered without overlap: row 1 God Mode / Infinite Dash, row 2 No Reload / Infinite Ammo, row 3 No Recoil / Rapid Fire, row 4 No Spell CD / Freeze AI, row 5 Self Revive; ACTIONS 2×2 grid and updated note line below; visually checked via dev screenshot `%TEMP%\ffw-r11-combat-dev.png`. |
| Save/state safety | **Pass** — saves backed up to `%TEMP%\ffw-save-pre-infinite-20261228-230733\` (`.save` SHA-256 `cb108872…`, `.save.bak` `291c7869…`) and restored hash-verified after testing; `DevTest.lua`/`config.txt`/`test-command.txt` removed from live. |

### Details from live dev log

```
[23:08:55] DevTest ammostate on=false fields=true | datasWepA=mag 0/0 total 0/0 | datasWepB=mag 0/0 total 0/0
[23:08:56] [Cheats] Infinite Ammo ON -> Infinite Ammo: ON (magazine and reserve stay full; no reload needed).
[23:08:58] [Cheats] Infinite Ammo OFF
[23:10:15] (baseline 1.2 s hold) ammostate on=false | datasWepA=mag 7/10 total 113/113
[23:10:16] [Cheats] Infinite Ammo ON
[23:10:17] ammostate on=true | datasWepA=mag 10/10 total 113/113
[23:10:27] (after 1.2 s hold) ammostate on=true | datasWepA=mag 10/10 total 113/113
[23:10:31] (mid Rapid Fire + Infinite Ammo 1.6 s hold) ammostate on=true | datasWepA=mag 10/10 total 113/113
[23:10:33] v04combat: isReloading=false isPressingShoot=false datasWepA=mag=10/10 total=113/113
[23:10:35] (after hold) ammostate on=true | datasWepA=mag 10/10 total 113/113
[23:10:43] (both OFF) ammostate on=false | datasWepA=mag 10/10 total 113/113
[23:10:48] (both OFF after 1.2 s hold) ammostate on=false | datasWepA=mag 7/10 total 113/113
[23:10:49] [Cheats] No Reload ON
[23:10:50] ammostate on=false | datasWepA=mag 10/10 total 113/113
[23:10:51] [Cheats] all cheats reset
```

### Clean release build + smoke (v0.5.5)

- **Build:** `tools\build-release.ps1` → all 7 PASS lines (full/modonly 19 mod files each, no helper/config/log/crash artifacts, installer scripts match release source, UE4SS loader core 18 files match); desktop folder `Far Far West - Outlaw Menu v0.5.5`; zips `OutlawMenu-v0.5.5-ModOnly.zip` and `OutlawMenu-v0.5.5-WithUE4SS.zip` (first build hashes `996BE0EF…` / `767921C1…`; final hashes after this evidence/screenshot update are in HANDOFF release identity and `release\dist\SHA256SUMS.txt`).
- **Clean install:** `release\install-outlaw-menu.ps1 -SourceDir release\build-full -GameWin64 Win64 -SkipLaunch` → backup `Win64\OutlawMenu-Backups\20261228-231205`, `Verified Outlaw Menu v0.5.5`, `SUCCESS! Outlaw Menu is installed.`, `Default keys: Noclip N, Combat Noclip toggle H, Teleport-to-Look J`. Live `OutlawMenu` = **19 files**, `diff -rq` identical to `release\build-full\ue4ss\Mods\OutlawMenu`; no `DevTest.lua`, `config.txt`, `test-command.txt`, logs or crash dumps.
- **Clean launch (no DevTest):** Steam → EULA notice → CREATE SESSION → OFFLINE/LAN → saloon. Log (`%TEMP%\ffw-r12-clean-UE4SS.log`): `combat noclip driver: per-frame engine tick loop`, `Outlaw Menu v0.5.5 loaded. Insert or F8 opens the menu.`, `Outlaw Menu v0.5.5 loaded: 12 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`; **0 DevTest lines, 0 `[OutlawMenu] ERROR` lines, 0 action failures**. Saloon HUD showed the original save values (LEVEL 50, 0 XP TICKETS, 9,999,999 SOULS, 9,999,999 GOLD, 116 JINGLE BELLS).
- **Clean in-game UI:** foreground **F8** opened the menu with header `OUTLAW MENU  FAR FAR WEST 0.4.0.2 | v0.5.5`; clicked **COMBAT** tab: 9 toggles rendered in a clean 2-column grid (`God Mode: OFF`, `Infinite Dash: OFF`, `No Reload: OFF`, `Infinite Ammo: OFF`, `No Recoil: OFF`, `Rapid Fire: OFF`, `No Spell CD: OFF`, `Freeze AI: OFF`, `Self Revive: OFF`) plus the 2×2 action grid and updated note line, no overlap; capture saved as `docs\screenshots\tab-combat.jpg` (2560×1440, JPEG q85, 414,583 bytes). Second **F8** closed the menu.
- **Cleanup:** game stopped (no `FarFarWest-Win64-Shipping` process); saves restored from `%TEMP%\ffw-save-pre-infinite-20261228-230733\` and hash-verified: `.save` SHA-256 `cb108872b1e58089a21cf259d4a005bdbcf504b9a38c417fccefa7e1e60ed800`, `.save.bak` `291c78691beb4c922d252a7e0d9dc722c1b70d9722bdf1c3fbaf3a0fcb597d77`; live `UE4SS.log` archived and removed; live `OutlawMenu` 19 files clean.

### How it works / fields used

- `S_PlayerRuntimeStats` has two `S_ItemDatas` blocks: `datasWepA_24_C099A0F04138D662182F8D9C94DCA8C6`, `datasWepB_25_EE50A5DA4381738DA8C10CB8353016D9`, each with `currentMagazineAmmos_10_…`, `maxMagazineAmmos_8_…`, `currentTotalAmmos_17_…`, `maxTotalAmmos_18_…` (names verified in probe section 1/5 and by `ammostate`).
- Every ~16 ms `fastPinInfiniteAmmo` writes `current = max` for both pairs when `max > 0` and `current < max` (nested-struct write with read-back); every 150 ms `applyInfiniteAmmo` additionally calls `BP_PlayerState_C.F_RefillAllAmmo_OwningClient()` (0-arg, verified). Nothing is saved/restored because refilling is non-destructive.

### Remaining limitations (v0.5.5)

- Live-verified on the mission Winchester only; other weapon types share the same two ammo slots but were not individually tested.
- Does not remove the manual reload key or change fire rate; reloads are simply never needed.
- Live-tested in Woodlands (Easy) offline only; all earlier limitations remain.

---

# Outlaw Menu v0.5.4 — test evidence

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.5.4 (local iteration build; Rapid Fire toggle + Jump Height x30)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Test sessions:** Offline/LAN saloon (`L_Lobby`) and Woodlands (Easy) missions (`L_Map_Woodlands`, two launches), local player, Steam launch, DevTest helper (local-only, excluded from releases).  
**Scope:** Rapid Fire toggle in COMBAT (`Cheats.lua` `rapidFire`: caps the equipped weapon's `fireRate` at 0.07 s, saves/restores the original per item, never touches the saloon placeholder, auto-applies on mission weapon arrival); Jump Height range extended to x0.5–x30 (0.25× steps to x3, then 1× steps); COMBAT tab now has 8 toggles; DevTest `rapidstate` diagnostic; refreshed COMBAT tab screenshot.

## Results summary (v0.5.4)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 16 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py` (checked after every edit). |
| Toggle availability | **Pass** — `state` lists `rapidFire:off` among the toggles; saloon enable reports `Rapid Fire: ON (applies to your weapon in a mission).`; lobby placeholder `itemEmpty` stayed `fireRate=0.15 original=nil`. |
| Rapid Fire values | **Pass** — ON in mission: `rapidstate on=true item=itemWinchester fireRate=0.070000000298023 original=0.5`; OFF: `on=false fireRate=0.5 original=nil`; `resetcheats`: `Rapid Fire: OFF`, `fireRate=0.5`, `all cheats reset`. |
| Fire rate (350 ms LMB holds) | **Pass** — baseline (rapid OFF, `fireRate=0.5`): **1 shot** (`mag 10/10 → 9/10`); Rapid Fire ON (`fireRate=0.07`): **5 shots** (`mag 9/10 → 4/10`) = ~14 shots/sec. Repeat in second mission: `10/10 → 5/10` (5 shots). |
| Magazine / reload | **Pass** — a 600 ms hold emptied the remaining magazine (`isReloading=true` right after), reload completed normally (`mag=10/10`, reserve `113 → 103`). Ammo is consumed normally (no ammo bypass). |
| Quick taps | **Pass** — two 40 ms LMB clicks (~250 ms apart, inside the 0.5 s baseline cooldown) fired **2 shots** (`mag 10/10 → 8/10`) with Rapid Fire ON. |
| No Reload + Rapid Fire | **Pass** — 500 ms hold kept `mag=10/10 total=113/113` after No Reload refilled (`No Reload ON`, `Rapid Fire ON`) → continuous spray. |
| Saloon → mission auto-apply | **Pass** — enabled in the saloon (`itemEmpty` untouched, `original=nil`), entered Woodlands, arrival auto-applied: `rapidstate on=true item=itemWinchester fireRate=0.07 original=0.5 canUseWeapons=true`; 350 ms hold fired 5 shots. |
| Design check (direct call) | **Pass (deliberately unused)** — calling the weapon's 0-param `F_Child_Shoot` from Lua bypassed the 0.07 s delay: combined with the native loop a 350 ms hold fired 8 shots (~23/s) and a 600 ms hold fired ~10; therefore the direct-call trigger was removed and only the `fireRate` cap remains. |
| Jump Height x30 | **Pass** — saloon `cheatadj:jump` progression: 1.25 → 1.5 → 1.75 → 2 → 2.25 → 2.5 → 2.75 → 3 (0.25 steps), then 4 → 5 → … → 30 (1× steps); down-step boundary 4 → 3 → 2.75 verified; `instinfo` readbacks: `JumpZVelocity=840.0` (start) → `JumpZVelocity=25200.0` (x30) → `JumpZVelocity=840.0` after `cheatreset:jump` (`Jump height reset.`). |
| Errors | **Pass** — final dev run (second launch, 22:58–23:01): 0 `[OutlawMenu] ERROR`, 0 action failures, 0 stack traces. Note: in the first dev launch one UE4SS-level message `[Lua::call_function] lua_pcall returned LUA_ERRRUN => [process_lua_function] A function requiring userdata as param #1 was called without userdata at param #1` (not prefixed `[OutlawMenu]`) was logged at 22:51:07 during a map-screen mission transition; no Outlaw Menu `RegisterHook` was installed in that session (stats60 and legacy MousePanel hooks inactive) and the message did not recur in the later mission entries. Recorded here for transparency. |
| Save/state safety | **Pass** — saves backed up to `%TEMP%\ffw-save-pre-rapid-20261228-224331\` (the user's own session state before testing; `.save` SHA-256 `cb108872…`, `.save.bak` `291c7869…`) and restored hash-verified after testing; `config.txt`/DevTest/test-command removed. |

### Details from live dev log

```
[22:46:15] rapidstate on=false item=itemWinchester fireRate=0.5 original=nil ... canUseWeapons=true
[22:52:05] Rapid Fire ON
[22:52:06] rapidstate on=true item=itemWinchester fireRate=0.070000000298023 original=0.5
[22:52:29] Rapid Fire OFF -> rapidstate on=false fireRate=0.5 original=nil
[22:54:02] Rapid Fire ON (saloon, itemEmpty fireRate=0.15 original=nil)
[23:01:00] rapidstate on=true item=itemWinchester fireRate=0.070000000298023 original=0.5 ... canUseWeapons=true
[23:01:09] (350 ms hold) mag 10/10 -> 5/10
[23:01:12] Rapid Fire OFF -> rapidstate on=false fireRate=0.5 original=nil
[23:01:14] all cheats reset
```

### Clean release build + smoke (v0.5.4)

- **Build:** `tools\build-release.ps1` → all 7 PASS lines (full/modonly 19 mod files each, no helper/config/log/crash artifacts, installer scripts match release source, UE4SS loader core 18 files match); desktop folder `Far Far West - Outlaw Menu v0.5.4`; zips `OutlawMenu-v0.5.4-ModOnly.zip` and `OutlawMenu-v0.5.4-WithUE4SS.zip` (first build hashes `3BCE734C…` / `CCB56810…`; final hashes after this evidence/screenshot update are in HANDOFF release identity and `release\dist\SHA256SUMS.txt`).
- **Clean install:** `release\install-outlaw-menu.ps1 -SourceDir release\build-full -GameWin64 Win64 -SkipLaunch` → backup `Win64\OutlawMenu-Backups\20261228-230238`, `Verified Outlaw Menu v0.5.4`, `SUCCESS! Outlaw Menu is installed.`, `Default keys: Noclip N, Combat Noclip toggle H, Teleport-to-Look J`. Live `OutlawMenu` = **19 files**, `diff -rq` identical to `release\build-full\ue4ss\Mods\OutlawMenu`; no `DevTest.lua`, `config.txt`, `test-command.txt`, logs or crash dumps.
- **Clean launch (no DevTest):** Steam → EULA notice → CREATE SESSION → OFFLINE/LAN → saloon. Log (`%TEMP%\ffw-r10-clean-UE4SS.log`): `combat noclip driver: per-frame engine tick loop`, `Outlaw Menu v0.5.4 loaded. Insert or F8 opens the menu.`, `Outlaw Menu v0.5.4 loaded: 12 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`; **0 DevTest lines, 0 `[OutlawMenu] ERROR` lines, 0 action failures**. Saloon HUD showed the original save values (LEVEL 50, 0 XP TICKETS, 9,999,999 SOULS, 9,999,999 GOLD, 116 JINGLE BELLS).
- **Clean in-game UI:** foreground **F8** opened the menu with header `OUTLAW MENU  FAR FAR WEST 0.4.0.2 | v0.5.4`; clicked **COMBAT** tab: 8 toggles rendered in a clean 2-column grid (`God Mode: OFF`, `Infinite Dash: OFF`, `No Reload: OFF`, `No Recoil: OFF`, `Rapid Fire: OFF`, `No Spell CD: OFF`, `Freeze AI: OFF`, `Self Revive: OFF`) plus the 2×2 action grid (Kill All Enemies, Heal to Full, Refill Ammo, Reset Spell Cooldowns) and the updated note line, no overlap; capture saved as `docs\screenshots\tab-combat.jpg` (2560×1440, JPEG q85, 414,525 bytes). Second **F8** closed the menu.
- **Cleanup:** game stopped (no `FarFarWest-Win64-Shipping` process); saves restored from `%TEMP%\ffw-save-pre-rapid-20261228-224331\` (the user's own session state before testing) and hash-verified: `.save` SHA-256 `cb108872b1e58089a21cf259d4a005bdbcf504b9a38c417fccefa7e1e60ed800`, `.save.bak` `291c78691beb4c922d252a7e0d9dc722c1b70d9722bdf1c3fbaf3a0fcb597d77`; live `UE4SS.log` archived and removed; live `OutlawMenu` 19 files clean.

### Fast-firing mechanics found in the live probe

- `BP_Item_C` exposes `fireRate` (shot interval, seconds), `isPressingShoot`, `isReloading`, `applyDoOnceDelayOnShoot`, `bufferShoot`, `lastShotConsumedAmmo`, `canBeAffectedByPlayerFireRate`; no reflected cooldown-timer property exists (the pacing lives in the Blueprint's internal delay). The live Winchester instance: `fireRate=0.5`, `canUseWeapons=true`.
- `F_Child_Shoot` has 0 parameters; `F_Shoot` takes `visualOnly: Bool`; `F_HasAmmo` returns `Bool`; `F_ConsumeAmmos(Amount: Int, ...)`.
- The game's own hold-to-shoot loop reads `fireRate` live: with `fireRate=0.07`, a 350 ms hold fired 5 shots (t ≈ 0, 0.07, 0.14, 0.21, 0.28) and taps fired immediately; calling `F_Child_Shoot` directly fired outside that pacing (no internal gate) and was removed.

### Remaining limitations (v0.5.4)

- Rapid Fire verified live on the mission Winchester only; shotgun, bow, melee and other weapon types were not individually tested.
- Jump Height at very high multipliers launches far above/outside the map and the fall can kill you; reset returns to x1.
- Live-tested in Woodlands (Easy) offline only; all earlier limitations (co-op Self Revive untested live, honest-unavailable features, etc.) remain.

---

# Outlaw Menu v0.5.3 — test evidence

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.5.3 (local iteration build; Combat Noclip frame-synchronized flight)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8 (`HookEngineTick = 1`, `DefaultExecuteInGameThreadMethod = EngineTick`)  
**Test session:** Offline/LAN saloon (`L_Lobby`), local player, Steam launch, DevTest helper (local-only, excluded from releases), ~75 FPS (`GetWorldDeltaSeconds` ≈ 13.2 ms).  
**Scope:** Combat Noclip flight driver changed from a 16 ms wall-clock timer to a per-rendered-frame engine-tick loop with the engine's real frame delta; no control, direction, speed, smoothing-constant, collision or UI changes.

## Results summary (v0.5.3)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 16 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py` before and after the final diagnostic tweak. |
| Driver startup | **Pass** — log: `combat noclip driver: per-frame engine tick loop`; `STATE noclip ... combatDriver=frame ...`. |
| Enable log | **Pass** — `[Noclip] combat noclip ON pawn=BP_Player_Lobby_C ... mode=5 collision=0/true walk=605.0 fly=3025.0 braking=2048.0 cameraFlight=1 frameLoop=1`. |
| Frame cadence | **Pass** — `combatcadence:2000`: `elapsed=2.01s updates=151 rate=75.3/s avgframe=13.23ms maxframe=15.57ms expectedfps=75.6 ratio=1.00 driver=frame`; repeat: `elapsed=1.50s updates=114 rate=75.9/s avgframe=13.15ms expectedfps=76.0 ratio=1.00`; menu closed: `elapsed=1.51s updates=113 rate=75.0/s maxframe=19.23ms expectedfps=75.5 ratio=0.99`. One flight update per rendered frame (the old 16 ms timer ran at most every 16 ms ≈ 62.5/s and skipped frames at this FPS). |
| Frame delta source | **Pass** — `combatstate ... driver=frame dt=engine updates=94 avgdt=13.17ms maxdt=16.31ms` (dt from `UGameplayStatics.GetWorldDeltaSeconds`; `os.clock()` is only the fallback). |
| Flight accuracy | **Pass** — test-forward ON 22:21:58.520 → OFF 22:22:02.198 (3.678 s) at 3025 cm/s: loc `(-189.5, 13275.6, 342.7)` → `(10926.2, 13275.6, 342.6)` = **+11,115.7 cm X**, Y unchanged, Z −0.1 cm; mid-flight velocity `(3025.0, 0.0, 0.0)`; after release `vx=vy=vz=0` and position stationary. |
| Boost / presets | **Pass** — `Combat boost (R) ON: 3025.00 -> 6050.00` → `speed=6050.0`; `noclipspeed:8` → `speed=9680.0`; boost OFF → `restored 4840.00`; `noclipspeed:5` → `speed=3025.0`. |
| Teleport while flying | **Pass** — `[Teleport] look trace hit (13658.8, 13275.6, 424.6) ... -> (13648.9, 13283.6, 339.6)`; stayed `MovementMode=5` and kept flying. |
| Disable / restore | **Pass** — `[Noclip] combat noclip off updates=3411 avgFrame=13.19ms maxFrame=18.14ms driver=frame`; `MovementMode=1`, `MaxFlySpeed=600.0`, `BrakingDecelerationFlying=0.0`, `GravityScale=1.25`, `IsMovingOnGround=true`, capsule collision 3 and actor collision restored; `combatstate active=false vx=vy=vz=0`. |
| Repeatability | **Pass** — second enable/cadence/disable cycle in the same session (`updates=280 avgFrame=13.18ms`), then a fresh relaunch after the `dtSource`/DevTest tweak: `driver=frame dt=engine`, ratio 1.00, `updates=621 avgFrame=13.18ms maxFrame=16.81ms driver=frame`. |
| Errors | **Pass** — 0 `[OutlawMenu] ERROR`, action failures or stack traces in the dev log (`%TEMP%\ffw-smooth-dev-UE4SS.log`). |
| Save/state safety | **Pass** — saves restored from `%TEMP%\ffw-save-pre-smooth-20261228-221955\` after each run (`.save` SHA-256 `291c7869…`, `.save.bak` `3ee242e3…`); `config.txt` written by the `noclipspeed` test was removed with DevTest/test-command. |

### Details from live dev log

```
[22:20:07] combat noclip driver: per-frame engine tick loop
[22:21:40] action toggleNoclipCombat / [Noclip] combat noclip ON pawn=BP_Player_Lobby_C ... mode=5 collision=0/true walk=605.0 fly=3025.0 braking=2048.0 cameraFlight=1 frameLoop=1
[22:21:46] DevTest combatcadence elapsed=2.01s updates=151 rate=75.3/s avgframe=13.23ms maxframe=15.57ms expectedfps=75.6 ratio=1.00 driver=frame
[22:22:00] DevTest combatstate active=true speed=3025.0 pitch=-0.0 yaw=0.0 vx=3025.0 vy=0.0 vz=-0.0 fwd=1 strafe=0 vert=0 driver=frame updates=1489 avgdt=13.20ms maxdt=18.14ms
[22:22:02] DevTest combat testForceForward OFF
[22:22:03] DIAG v04move[cmd] loc=(10926.2,13275.6,342.6) MovementMode=5 MaxFlySpeed=0.0 GravityScale=0.0 IsFlying=true
[22:22:25] [Noclip] combat noclip off updates=3411 avgFrame=13.19ms maxFrame=18.14ms driver=frame
[22:22:26] DIAG v04move[cmd] loc=(23525.5,13283.0,880.0) MovementMode=1 MaxFlySpeed=600.0 MaxWalkSpeed=605.0 BrakingDecelerationFlying=0.0 GravityScale=1.25 IsMovingOnGround=true
[22:24:43] DevTest combatstate active=true speed=3025.0 ... driver=frame dt=engine updates=94 avgdt=13.17ms maxdt=16.31ms
[22:24:45] DevTest combatcadence elapsed=1.50s updates=114 rate=75.9/s avgframe=13.15ms maxframe=16.31ms expectedfps=76.0 ratio=1.00 driver=frame
```

### Clean release build + smoke (v0.5.3)

- **Build:** `tools\build-release.ps1` → all 7 PASS lines (`full mod files match project source (19 files)`, `no helper/config/log/crash artifacts in full`, `full installer scripts match release source`, `modonly mod files match project source (19 files)`, `no helper/config/log/crash artifacts in modonly`, `modonly installer scripts match release source`, `WithUE4SS loader core matches vendor UE4SS core (18 files)`); desktop folder `Far Far West - Outlaw Menu v0.5.3`; zips `OutlawMenu-v0.5.3-ModOnly.zip` and `OutlawMenu-v0.5.3-WithUE4SS.zip`.
- **Clean install:** dev artifacts removed from live (`Scripts\DevTest.lua`, `test-command.txt`, `config.txt`, `UE4SS.log`); `release\install-outlaw-menu.ps1 -SourceDir release\build-full -GameWin64 Win64 -SkipLaunch` → backup `Win64\OutlawMenu-Backups\20261228-222613`, `Verified Outlaw Menu v0.5.3`, `SUCCESS! Outlaw Menu is installed.`, `Default keys: Noclip N, Combat Noclip toggle H, Teleport-to-Look J`. Live `OutlawMenu` = **19 files**, `diff -rq` identical to `release\build-full\ue4ss\Mods\OutlawMenu`; no `DevTest.lua`, `config.txt`, `test-command.txt`, logs or crash dumps.
- **Clean launch (no DevTest):** Steam → EULA notice → CREATE SESSION → OFFLINE/LAN → saloon. Log (`%TEMP%\ffw-smooth-clean-UE4SS.log`): `noclip hotkey: N (default)`, `teleport hotkey: J (default)`, `combat noclip hotkey: H (default)`, `combat noclip driver: per-frame engine tick loop`, `Outlaw Menu v0.5.3 loaded. Insert or F8 opens the menu.`, `Outlaw Menu v0.5.3 loaded: 12 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`; **0 DevTest lines, 0 `[OutlawMenu] ERROR` lines, 0 action failures, 0 tracebacks**. Saloon HUD showed the original save values (`LEVEL 50`, `0 XP TICKETS`, `9,999,999 SOULS`, `9,999,999 GOLD`, `116 JINGLE BELLS`).
- **Clean in-game smoke:** foreground **F8** opened the menu with header `OUTLAW MENU  FAR FAR WEST 0.4.0.2 | v0.5.3`, all 12 tabs and original values (Gold/Souls 9,999,999, Blueprints 3, Quest Tokens 4, XP Tickets 0, Fishcoins 0, Jingle Bells 116); a second **F8** closed it. Live Combat Noclip flight was exercised in the DevTest run above (same scripts; only `VERSION` differs in the clean build).
- **Cleanup:** game stopped (no `FarFarWest-Win64-Shipping` process); saves restored from `%TEMP%\ffw-save-pre-smooth-20261228-221955\` and hash-verified: `.save` SHA-256 `291c78691beb4c922d252a7e0d9dc722c1b70d9722bdf1c3fbaf3a0fcb597d77`, `.save.bak` `3ee242e3ac645e0090d4bfc35ae5dcc423c268ebecafee00b3dc9b929f6774bf`; live `UE4SS.log` archived and removed; live `OutlawMenu` 19 files clean.

### Root cause (why v0.5.1/v0.5.2 felt jerky)

`main.lua` drove `Noclip.updateCombat` with `LoopInGameThreadWithDelay(16, ...)`. On this UE4SS the delayed-action callback runs on the engine-tick hook at most once per frame, only when ≥16 ms of wall-clock time has passed since the last call. At ~75 FPS (13.2 ms/frame) the callback therefore ran only every 2nd frame (at 144 FPS every 3rd), while `dt` accumulated the skipped time — so each update teleported the character 40–65 cm in one frame and then left it still for one or two frames. The fix registers `LoopInGameThreadAfterFrames(1, ...)` so the update runs every frame, and uses the engine frame delta so each frame's step matches frame time.

### Remaining limitations (v0.5.3)

- Live-tested in the Offline/LAN saloon only (same as v0.5.1); Combat Noclip in a mission was not re-run this round (only the driver cadence/dt changed; weapon/spell behavior is unchanged from v0.5.0/v0.5.1).
- If an install's UE4SS lacks the engine-tick hook, the module logs `per-frame combat noclip loop unavailable ...; using 16 ms loop` and the old 16 ms cadence (`frameLoop=0`) is used.
- Flight is local character translation (offline games or your own hosted session).
- Tab screenshots remain the v0.5.2 captures (no UI changed; header shows v0.5.2).
- All v0.5.2/v0.5.1/v0.5.0 limitations remain (co-op Self Revive untested live; unavailable Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing; End Game LOSE/Reset Save File/Open Shader Map omitted; Woodlands-only mission testing; English only).

---

# Outlaw Menu v0.5.2 — test evidence

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.5.2 (Combat Noclip toggle hotkey + rebind in SETTINGS)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Test session:** Offline/LAN saloon (`L_Lobby`), local player, Steam launch, DevTest helper (local-only, excluded from releases).  
**Scope:** Combat Noclip toggle hotkey (default **H**, rebindable in **SETTINGS → NOCLIP & COMBAT HOTKEYS**, saved as `combatKey=` in `config.txt`). Movement keys remain fixed W/S/A/D, Space/Left Ctrl, R; no movement-key rebinding is included.

## Results summary (v0.5.2)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 16 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py`. |
| Startup defaults | **Pass** — log: `noclip hotkey: N (default)`, `teleport hotkey: J (default)`, `combat noclip hotkey: H (default)`, `Outlaw Menu v0.5.2 loaded: 12 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`; no module/action errors. |
| Settings UI | **Pass** — SETTINGS → **NOCLIP & COMBAT HOTKEYS** shows `Noclip key: N (click to change)` and `Combat Noclip toggle key: H (click to change)`; MOVEMENT Combat Noclip copy shows `Toggle hotkey: H (change it on SETTINGS).` |
| Rebind flow | **Pass** — clicked Settings Combat Noclip key button (state `captureKey=true captureTarget=combat`, footer `Press the key you want for Combat Noclip toggle, or click to cancel.`), pressed **G**; label updated to `Combat Noclip toggle key: G`, message `Combat Noclip toggle key set to G. Saved.`, `config.txt` wrote `noclipKey=N`, `noclipSpeed=5.0`, `teleportKey=J`, `combatKey=G`. |
| Hotkey conflict | **Pass** — while rebinding Combat Noclip, pressing **N** was rejected: `That key is already used for Noclip. Pick another.`, `messageIsError=true`, key stayed G. |
| In-game toggle | **Pass** — foreground **G** with menu closed toggled Combat Noclip ON (`combatActive=true`, footer `Combat Noclip on at 5x. Hold W to fly where you look...`); **H** no longer toggled; **G** again toggled OFF (`combat noclip off`, `Combat noclip off. Back to your character.`). |
| Persistence | **Pass** — relaunched with `combatKey=G` in config; log: `noclip hotkey: N (from config.txt)`, `teleport hotkey: J (from config.txt)`, `combat noclip hotkey: G (from config.txt)`. Reset to H afterward; default H then toggled ON/OFF live. |
| Movement unchanged | **Pass** — `Noclip.lua` movement keys/boost/updateCombat are unchanged from v0.5.1 (W/S/A/D look flight, Space/Left Ctrl vertical, R boost); only main.lua hotkey handling + Settings UI were changed. |
| Regression | **Pass** — no Lua/module/action errors in dev log; teleport/noclip hotkey registration unchanged; free-camera Noclip and Combat Noclip toggle share the existing `handleAction` paths. |
| Clean release build + smoke | **Pass** — 7 build PASS lines; clean install verified `Outlaw Menu v0.5.2` (19 live files, no config/DevTest); clean launch log 0 DevTest/0 `[OutlawMenu] ERROR`; F8 menu header v0.5.2 with all 12 tabs captured; foreground **H** toggled Combat Noclip ON (`cameraFlight=1`) and OFF; saves restored; game closed. |

### Details from live dev log

```
[21:46:04] noclip hotkey: N (default)
[21:46:04] teleport hotkey: J (default)
[21:46:04] combat noclip hotkey: H (default)
[21:46:04] Outlaw Menu v0.5.2 loaded: 12 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.
[21:46:41] action rebindCombat value=nil
[21:46:42] STATE menu ... captureKey=false message=Combat Noclip toggle key set to G. Saved. ...
[21:46:50] STATE menu ... captureKey=true message=That key is already used for Noclip. Pick another. messageIsError=true
[21:46:50] STATE noclip ... combatActive=true combatKey=G ...
[21:46:58] action toggleNoclipCombat / [Noclip] combat noclip off
[21:47:14] noclip hotkey: N (from config.txt)
[21:47:14] teleport hotkey: J (from config.txt)
[21:47:14] combat noclip hotkey: G (from config.txt)
```

### Clean release installer + smoke (v0.5.2)

- **Build:** `tools\build-release.ps1` → all 7 PASS lines (full/modonly each 19 mod files, no helper/config/log/crash artifacts, installer scripts match release source, UE4SS loader core 18 files match); `Built Outlaw Menu v0.5.2`; desktop folder `Far Far West - Outlaw Menu v0.5.2`.
- **Clean install:** `release\install-outlaw-menu.ps1 -SourceDir release\build-full -GameWin64 Win64 -SkipLaunch` → backup `Win64\OutlawMenu-Backups\20261228-214906`, `Verified Outlaw Menu v0.5.2`, `SUCCESS! Outlaw Menu is installed.`; live `OutlawMenu` **19 files** (16 scripts + enabled.txt + 2 licenses), no `DevTest.lua`/`config.txt`/`test-command.txt`.
- **Clean launch (no DevTest):** Steam/EULA → CREATE SESSION → OFFLINE/LAN → saloon; log: `noclip hotkey: N (default)`, `teleport hotkey: J (default)`, `combat noclip hotkey: H (default)`, `Outlaw Menu v0.5.2 loaded. Insert or F8 opens the menu.`, `Outlaw Menu v0.5.2 loaded: 12 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`; **0 DevTest lines, 0 `[OutlawMenu] ERROR` lines** in the clean log (`%TEMP%\ffw-kb-clean-UE4SS.log`).
- **Clean in-game smoke:** F8 opened the menu with header `FAR FAR WEST 0.4.0.2 | v0.5.2`; all 12 tabs clicked and captured live at 2560×1440 (`%TEMP%\ffw-kb-tab-*.png` → `docs\screenshots\tab-*.jpg`, 12 `action tab` log lines). SETTINGS screenshot shows `NOCLIP & COMBAT HOTKEYS` with `Noclip key: N (click to change)` and `Combat Noclip toggle key: H (click to change)`; MOVEMENT shows `Toggle hotkey: H (change it on SETTINGS).`
- **Hotkey smoke:** F8 closed menu; foreground **H** logged `action toggleNoclipCombat value=nil` + `[Noclip] combat noclip ON ... mode=5 collision=0/true walk=605.0 fly=3025.0 braking=2048.0 cameraFlight=1`; foreground **H** again logged `[Noclip] combat noclip off`.
- **Cleanup:** game stopped (no FarFarWest processes); live `OutlawMenu` 19 files, no config/test-command/DevTest; saves restored to pre-test copy `%TEMP%\ffw-save-pre-kb-20261228-213948\` → `.save` SHA-256 `291c78691beb4c922d252a7e0d9dc722c1b70d9722bdf1c3fbaf3a0fcb597d77`, `.save.bak` `3ee242e3ac645e0090d4bfc35ae5dcc423c268ebecafee00b3dc9b929f6774bf` (game closed, clean install left in place).
- **Final packaged build:** after docs/screenshots/TEST-EVIDENCE updates, `tools\build-release.ps1` again produced all 7 PASS lines. The final package was clean-installed with `-SkipLaunch` (verified `Outlaw Menu v0.5.2`, `SUCCESS!`; latest backup under `Win64\OutlawMenu-Backups\`; installer notes `Default keys: Noclip N, Combat Noclip toggle H, Teleport-to-Look J`), and the live `OutlawMenu` folder is byte-identical to `release\build-full\ue4ss\Mods\OutlawMenu` (19 files, no config/test-command/DevTest). Scripts and screenshots were unchanged since the clean smoke; game remains closed.

### Remaining limitations (v0.5.2)

- Hotkey works only while the game window is active; it is ignored while waiting for a key rebind. Self Revive Y/N prompt takes priority over hotkeys while open.
- Combat Noclip flight is local character translation (offline/own hosted session); live-tested in the Offline/LAN saloon. Mission weapon/spell behavior is unchanged from v0.5.0/v0.5.1.
- All v0.5.1/v0.5.0 limitations remain (co-op Self Revive untested live; Y/N keyboard only; unavailable Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing; End Game LOSE/Reset Save File/Open Shader Map omitted; Woodlands-only mission testing; English only).

---

# Outlaw Menu v0.5.1 — test evidence

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.5.1 (Combat Noclip camera-look 3D flight fix)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Test session:** Offline/LAN saloon (`L_Lobby`), local player, Steam launch, DevTest helper (local-only, excluded from releases).  
**Scope:** Combat Noclip smooth camera-direction flight (W/S follow full pitch+yaw look direction, A/D strafe, Space/Ctrl explicit vertical, smoothed acceleration/deceleration, presets/boost, teleport reset, disable restore); MOVEMENT tab copy; docs/version bump.

## Results summary (v0.5.1)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 16 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py`; final recheck after cleanup also passed. |
| Combat Noclip enable | **Pass** — `[Noclip] combat noclip ON ... mode=5 collision=0/true walk=605.0 fly=3025.0 braking=2048.0 cameraFlight=1`; `v04movestate`: `MovementMode=5`, `MaxFlySpeed=0.0`, `BrakingDecelerationFlying=2048.0`, `GravityScale=0.0`, `IsFlying=true`, capsule `0`, actor collision off. `combatstate active=true speed=3025.0`. |
| Pitch-up flight | **Pass** — camera pitch +45°/yaw 0°, forward: velocity `(2139.0, 0, 2139.0)` = `3025 × cos/sin45°`; position `(6026.4, 13275.6, 342.7) → (10422.0, 13275.6, 4738.2)` = `+4395.6 X, +4395.5 Z` (equal horizontal/vertical components; goes where you look). |
| Pitch-down flight | **Pass** — camera pitch −45°/yaw 0°, forward: velocity `(2139.0, 0, −2139.0)`; position `(10422.0, 13275.6, 4738.2) → (13905.6, 13275.6, 1254.6)` = `+3483.6 X, −3483.6 Z`. |
| Foreground **W** (real key, menu closed) | **Pass** — camera pitch 30°/yaw 90°, foreground W held 900 ms: position `(13905.6, 14559.0, 1250.9) → (13905.6, 16918.3, 2613.1)` = `+2359.3 Y, +1362.2 Z`, distance **2724 cm** ≈ `3025 × 0.9 s = 2722.5 cm`, direction `(0, cos30°, sin30°)`; X unchanged; velocity decayed to 0 and position stayed fixed on later samples. |
| Foreground **D / A** strafe | **Pass** — yaw 0°/pitch 0°: D held 700 ms moved Y `16914.4 → 19076.6` (+2162 cm), A held 700 ms moved Y back `19076.6 → 16996.2` (−2080 cm), X unchanged; test flags also matched (`strafe=1, vy=3025, vx=0, vz=0`). |
| Explicit **Space** vertical + jump suppression | **Pass** — foreground Space held 550 ms while flying: `Z 635.7 → 2327.2` (+1691.5 cm, ≈ 3025 cm/s), `MovementMode=5` after; one benign `combat noclip restored flight mode (3 -> 5)` on the game jump path with zero fall. |
| Boost / speed presets | **Pass** — `forceShift` 5× → `speed=6050.0`; `noclipspeed:8` while boosted → `9680.0`, boost OFF → `4840.0`, preset 5× → `3025.0`; logged `[Noclip] Combat boost (R) ON/OFF` and `combat noclip speed changed`; no `MaxFlySpeed` writes needed (camera-flight speed changes live). |
| Teleport while flying | **Pass** — `teleportlook` hit wall at `(23013.7, 16996.2, 2409.2)`, moved there, stayed `combatActive=true`, `MovementMode=5`; `combatstate` velocity `(0,0,0)` after teleport (smoothed velocity reset). |
| Disable / restore | **Pass** — OFF: `[Noclip] combat noclip off`, `combatstate active=false speed=0.0 vx/vy/vz=0`; `v04movestate`: `MaxFlySpeed=600.0`, `BrakingDecelerationFlying=0.0`, `GravityScale=1.25`, `capsuleCollisionEnabled=3`, `ActorEnableCollision=true`; landed to `MovementMode=1`. `JumpZVelocity`/`JumpMaxCount` restore code is unchanged from v0.5.0 (840/1 verified then); normal jump was not separately re-tested in this round. |
| UI copy | **Pass** — MOVEMENT tab description updated to W flies along where you look including up and down; enable message updated; no Lua errors in dev test log. |
| Regression | **Pass** — free-camera Noclip still spawns/removes with no-zoom camera; teleport works; menu/DevTest no errors; v0.5.0 Self Revive code untouched. |
| Clean release build + smoke | **Pass** — final build produced all 7 PASS lines; installer temp tests full/modonly/config/backup/no-UE4SS; final build clean-installed live 19 files; clean launch log `Outlaw Menu v0.5.1 loaded...`, 0 DevTest lines, 0 Outlaw Menu ERROR lines; F8 menu header `FAR FAR WEST 0.4.0.2 | v0.5.1`; all 12 tabs clicked/captured from clean build; MOVEMENT TAB Combat Noclip ON logged `cameraFlight=1`, foreground W flew forward out through the saloon wall (collision off), OFF logged `combat noclip off`; no config/test-command/DevTest; saves restored to pre-test copy; game closed. |

### Details from live log

```
[21:02:17] [Noclip] combat noclip ON pawn=BP_Player_Lobby_C ... mode=5 collision=0/true walk=605.0 fly=3025.0 braking=2048.0 cameraFlight=1
[21:02:48] combatstate ... pitch=45.0 yaw=0.0 vx=2139.0 vy=0.0 vz=2139.0 fwd=1
[21:02:49] loc=(8610.7,13275.6,2926.9) -> [21:02:51] loc=(10422.0,13275.6,4738.2)
[21:02:54] combatstate ... pitch=-45.0 yaw=0.0 vx=2139.0 vy=0.0 vz=-2139.0 fwd=1
[21:02:55] loc=(12957.0,13275.6,2203.2) -> [21:02:57] loc=(13905.6,13275.6,1254.6)
[21:03:19] combatstate ... pitch=30.0 yaw=90.0 vx/vy/vz=0
[foreground W 900 ms, menu closed]
[21:03:23] loc=(13905.6,16918.3,2613.1)  (start at 13905.6,14559.0,1250.9; foreground W 900 ms)
[21:03:41] action toggleNoclipCombat / [Noclip] combat noclip off
[21:03:41] v04move: MovementMode=3 MaxFlySpeed=600.0 BrakingDecelerationFlying=0.0 GravityScale=1.25 capsuleCollisionEnabled=3 ActorEnableCollision=true
[21:03:42] combatstate active=false speed=0.0 vx=0.0 vy=0.0 vz=0.0
```

## Clean release installer + smoke (v0.5.1)

- **Syntax:** `check_lua.py OutlawMenu/Scripts` all 16 OK (final recheck after cleanup included); `tools/DevTest.lua` OK.
- **Installer temp tests (fake Win64):**
  - `build-full` clean → exit 0, `Verified Outlaw Menu v0.5.1`, 19 files, `SUCCESS!`, no backup on fresh install.
  - `build-full` over existing install with `config.txt` marker → exit 0, backup `OutlawMenu-Backups\20261228-210950`, config preserved (`smoke5-marker=42`), 20 files.
  - `build-modonly` over existing UE4SS → exit 0, backup `...-2`, config preserved, 20 files.
  - `build-modonly` with no UE4SS (`ffw-smoke5-noinstall`) → `INSTALL FAILED: UE4SS is not installed... Use the WithUE4SS package instead.` and no partial install.
- **Live clean install:** `install-outlaw-menu.ps1 -SourceDir release\build-full -GameWin64 Win64 -SkipLaunch` → `Verified Outlaw Menu v0.5.1`, `SUCCESS!`, backup `Win64\OutlawMenu-Backups\20261228-211016`; live `OutlawMenu` 19 files plus preserved `config.txt` from the dev run (removed after install); no `test-command.txt`/`DevTest.lua`.
- **Clean launch:** Steam → EULA → CREATE SESSION → OFFLINE/LAN → saloon. Log: `noclip speed preset: 5x (default)`, `noclip hotkey: N (default)`, `teleport hotkey: J (default)`, `menu key bound: Insert`, `menu key bound: F8`, `mouse click routing bound`, `Outlaw Menu v0.5.1 loaded. Insert or F8 opens the menu.`, `Outlaw Menu v0.5.1 loaded: 12 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`; **0 DevTest lines, 0 `[OutlawMenu] ERROR` lines**. (An initial clean-run attempt accidentally opened the game's Esc pause while the Outlaw menu was open; that run logged a CanvasView render error and was discarded/relaunched without touching the game pause. The final clean run above has zero errors.)
- **In-game smoke (clean release, no DevTest):**
  - F8 opened header `FAR FAR WEST 0.4.0.2 | v0.5.1` over the saloon. All 12 tabs clicked with foreground clicks at 2560×1440 and captured (`%TEMP%\ffw-r7-tab-*.png`); `action tab` logged for resources, progress, jokers, combat, aimbot, movement, character, world, mission, props, teleport, settings; screenshots inspected (MOVEMENT shows new “W flies along where you look, including up and down” copy) and converted to `docs/screenshots/tab-*.jpg`, synced to `nexus-upload\screenshots`.
  - MOVEMENT → click COMBAT NOCLIP: `action toggleNoclipCombat`, `[Noclip] combat noclip ON ... mode=5 collision=0/true walk=605.0 fly=3025.0 braking=2048.0 cameraFlight=1`.
  - Closed menu (F8); foreground W held 1000 ms → screenshot before/after shows the character flew forward from inside the saloon through the wall to the outside cliffs (collision off, camera-look flight active); no errors.
  - Reopened F8 → MOVEMENT → click COMBAT NOCLIP: `[Noclip] combat noclip off`, footer `Combat noclip off. Back to your character.`, screenshot clean.
- **Cleanup:** game stopped (no FarFarWest processes); clean smoke log archived `%TEMP%\ffw-smoke6-UE4SS.log` and removed from live; live `OutlawMenu` 19 files, no config/test-command/DevTest/dmp; saves restored from pre-test copy `%TEMP%\ffw-save-current-20261228-210050\` → `.save` SHA-256 `3ee242e3ac645e0090d4bfc35ae5dcc423c268ebecafee00b3dc9b929f6774bf`, `.save.bak` `aaeb55f525d663c34da77bb52609dff355cc62dabdf342cc21c429c7a1e69324` (pre-test state; original baseline backup `ca96ea12…` remains in `%TEMP%\ffw-save-backup-20261228-145720\`). Installer backup `20261228-211016` retained.

### Bugs found/fixed during v0.5.1 test

- None in the camera-flight implementation. The v0.5.0 native-Flying limitation (yaw-only W, pitch ignored) was the reported bug and is fixed by the camera-look translator. A cleanup of the velocity magnitude expression (`parenthesized squares`) was syntax-checked; behavior unchanged.
- Note (not a v0.5.1 regression, observed in the discarded first clean-smoke attempt): opening the game's own Esc pause menu while Outlaw Menu is open, then closing pause, can leave pooled CanvasView text widgets invalid (`CanvasView.lua:222 attempt to call a TrivialObject value (method 'SetText')`). A fresh launch without opening the game pause rendered all tabs with zero errors. Not changed in this fix; avoid opening the game pause while the mod menu is open if it occurs.

### Remaining limitations (v0.5.1)

- Combat Noclip was live-tested in the Offline/LAN saloon only in this round; the Woodlands mission weapon/spell setup is unchanged from v0.5.0 and its prior mission tests remain below, but the new camera-flight translator was not re-run in a mission in this round.
- Flight is local character translation (as with other cheats) — use offline games or your own hosted session.
- Space/Left Ctrl vertical speed equals the selected preset speed (fast at 8×–15×); use lower presets for fine vertical movement.
- All v0.5.0 limitations remain (co-op Self Revive untested live; Y/N keyboard only; unavailable Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing; End Game LOSE/Reset Save File/Open Shader Map omitted; Woodlands-only mission testing; offline/own session only; English only).

---

# Outlaw Menu v0.5.0 — test evidence (preserved)

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.5.0 (12-tab menu + Self Revive from Nexus mod 151)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Test sessions:** Offline/LAN saloon (`L_Lobby`) and randomized Woodlands (Easy) missions, local player, Steam launch.  
**Sources:** `research/v06-selfrevive-probe.md`, `research/test-round-6.md`, plus preserved v0.4.0–v0.1.0 evidence below.  
**Local-only helper:** `tools/DevTest.lua` (excluded from every release archive).

**Scope:** Self Revive toggle in COMBAT, centered YES/NO prompt overlay, solo time freeze, Y revive (`BP_PlayerGhost_C.F_Revive_Server`) with health/shield restore and 3s protection, N decline to normal death/leaderboard, co-op no-freeze code path, God Mode interaction, cleanup on reset/disable/mission end; new `selfrevive-prompt.jpg` and refreshed v0.5.0 screenshots of all 12 tabs.

## Results summary (v0.5.0)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 16 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py` (final check after the SelfRevive fix). |
| Mod load | **Pass** — `Outlaw Menu v0.5.0 loaded: 12 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`, `moduleLoadErrors=none`, `STATE selfrevive available=true enabled=false`. |
| COMBAT UI | **Pass** — COMBAT renders 7 toggles (God Mode, Infinite Dash, No Reload, No Recoil, No Spell Cooldown, Freeze Enemies, Self Revive) + 4 actions with no overlap; real foreground click toggles Self Revive ON/OFF; `resetcheats` resets it; saloon arms the toggle without prompting (`inMission=false`). |
| 12-tab screenshots | **Pass** — all 12 tabs foreground-clicked with v0.5.0 header, screenshots captured and inspected (no overlap/clipping): `docs/screenshots/tab-*.jpg` refreshed for v0.5.0 + `selfrevive-prompt.jpg`. |
| Self Revive prompt + solo freeze | **Pass** — `callfn:BP_Player_C:F_RequestDeath_Client` in Woodlands → within 50 ms prompt overlay `SELF REVIVE / YOU WOULD HAVE DIED / [Y] YES / [N] NO` rendered (menu closed and above open menu); `STATE selfrevive promptActive=true solo=true frozen=true`, TD `0.0001`, controller pawn `BP_PlayerGhost_C`; ghost held 12.8 s real time (> normal 5–6 s window), movement frozen, menu still rendered; N key did not toggle Noclip. |
| Y revive + 3s protection | **Pass** — foreground Y: `[SelfRevive] revived; health restored; protection=true`, TD 1.00, new `BP_Player_C`, ghost gone, `playerHeal=130/130`, `ps.invincible=true` for 3.02 s then false, `hasFinishedMission=false`, `UI_Leaderboard_C=0`; W moved pawn and LMB fired (mag 9/10). God Mode ON during prompt: revive `protection=false`, after 3.3 s God remained on (`invincible=true`). |
| N decline | **Pass** (after fix) — foreground N: `time dilation restored to 1.00`, prompt closed, no re-prompt/re-freeze; 8.5 s later `BP_Leaderboard_C`, `hasFinishedMission=true`, `UI_Leaderboard_C=1`, TD 1.00. |
| Reset/disable during prompt | **Pass** — `resetcheats` during prompt restored TD 1.00, closed prompt, `enabled=false`, no re-prompt; ghost later reached leaderboard; `F_GoToLobby_Server` returned to saloon cleanly. |
| Regression / cleanup | **Pass** — 12 tabs, moduleLoadErrors=none, no Lua/action errors in final launch (only benign aimbot class-discovery note); Noclip Combat Space smoke still flies with known transient Falling→Flying line and no fall; saves restored (`ca96ea12…` / `0e8c267f…`) and game stopped. |
| Co-op path | **Not live-tested** — code skips time freeze when `BP_GameState_C.PlayerArray` length > 1 and Y calls `F_Revive_Server()` on the ghost; no second client was available. |
| Clean release smoke | **Pass** — final `OutlawMenu-v0.5.0-WithUE4SS.zip`/`-ModOnly.zip` clean-installed from `release\build-full` via `install-outlaw-menu.ps1` (19 files); clean launch saloon log `Outlaw Menu v0.5.0 loaded... self revive...`, 12 tabs, F8 header v0.5.0, COMBAT 7 toggles incl. Self Revive + real click ON/OFF with no saloon prompt, other tabs render, F8 close, N Noclip ON/OFF, J teleport; no DevTest/config/test-command; saves restored and hash-verified; live 19 files identical to build. Installer tested full/mod-only temp Win64 incl. config preservation, backup naming, and mod-only refusal without UE4SS. |

## Clean release installer + smoke (v0.5.0)

- **Installer tests (temp Win64, empty `FarFarWest-Win64-Shipping.exe`):**
  - `build-full` clean → exit 0, `Verified Outlaw Menu v0.5.0`, 19 files incl. `Scripts\SelfRevive.lua`, `SUCCESS!`, no backup created on fresh install.
  - `build-full` over existing install with `config.txt` marker → exit 0, `Backup saved to: ...\OutlawMenu-Backups\<timestamp>`, config preserved (`smoke5-marker=42`), 20 files (19 + config).
  - `build-modonly` over existing UE4SS → exit 0, backup created, config preserved; `build-modonly` with no UE4SS → exit 1 with clear "Use the WithUE4SS package instead." message and no partial install.
  - Final zip checks: ModOnly 73 entries, WithUE4SS 104 entries; both contain `INSTALL-OUTLAW-MENU.bat`, `install-outlaw-menu.ps1`, 19 `ue4ss\Mods\OutlawMenu\*` files incl. `Scripts\SelfRevive.lua`; no `DevTest.lua`/`config.txt`/`test-command.txt`/logs/crash dumps.
- **Clean live install:** `install-outlaw-menu.ps1 -SourceDir release\build-full -GameWin64 Win64 -SkipLaunch` → exit 0, backup `Win64\OutlawMenu-Backups\20261228-175051`, `Verified Outlaw Menu v0.5.0`, `SUCCESS!`; live `ue4ss\Mods\OutlawMenu` 19 files; old `UE4SS.log` removed with clean ue4ss replacement; no config/test-command/DevTest.
- **Clean launch:** Steam → EULA OK → CREATE SESSION → OFFLINE/LAN → saloon ~22 s. Log: defaults `noclip speed preset: 5x`, `noclip hotkey: N`, `teleport hotkey: J`, `menu key bound: Insert`, `menu key bound: F8`, `mouse click routing bound`, `Outlaw Menu v0.5.0 loaded. Insert or F8 opens the menu.`, `Outlaw Menu v0.5.0 loaded: 12 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`; 0 `DevTest` lines.
- **In-game smoke (clean release, no DevTest):** F8 opened menu with header `FAR FAR WEST 0.4.0.2 | v0.5.0` and 12 tabs; COMBAT showed 7 toggles + 4 actions; real foreground click SELF REVIVE OFF→ON highlighted + footer `Self Revive: ON. Lethal hits show a YES/NO prompt (Y = revive, N = die).` + log `[SelfRevive] enabled`, no saloon prompt; ON→OFF logged `[SelfRevive] disabled` + footer OFF; MISSION/WORLD/CHARACTER tabs rendered; F8 closed menu; N toggled freecam ON (`MoveSpeed 600.0 -> 3025.0 (5.0x)`) and OFF; J teleport logged look trace and moved the player; no `config.txt` created.
- **Cleanup:** game stopped; saves restored from `%TEMP%\ffw-save-backup-20261228-145720` — `.save` SHA-256 `ca96ea126ef689a474ac66fad4bb954d23f64d8450e8da1261785c5b4d88b42d`, `.save.bak` SHA-256 `0e8c267f6dd0d9a7224a15e9de1908d6bddbd177c8cafa2964315434d391f025`; live `ue4ss\Mods\OutlawMenu` 19 files with 0 hash mismatches vs `release\build-full`; `dwmapi.dll`, `ue4ss\UE4SS.dll`, `ue4ss\UE4SS-settings.ini` hashes match build; live log archived to `%TEMP%\ffw-smoke5-UE4SS.log` and removed; no config/test-command/DevTest/dmp remain. Installer backup `20261228-175051` retained.

## Bugs found and fixed during v0.5.0 testing (syntax-checked, deployed, retested live)

1. `SelfRevive.lua` — after pressing N (decline), the next tick saw the same `BP_PlayerGhost_C` pawn and re-opened the prompt/re-froze time (TD stayed 0.0001 instead of reaching the leaderboard). Added `ignoredPawn` tracking: set by decline/disable/reset/failed confirm; `tick()` skips it while it remains the lethal pawn; cleared on pawn change/revive/mission end. Retested: N keeps prompt closed, TD 1.00, ghost times out to leaderboard; reset during prompt likewise stays closed.

## Remaining limitations / untested (v0.5.0)

- **Self Revive co-op:** not live-tested with a second client; `F_Revive_Server()` authority in co-op is unverified; time freeze is gated off when player count > 1; teammate revive fields are untouched.
- **Self Revive input/UI:** Y/N keyboard keys only (no clickable prompt buttons); Y may briefly trigger the game's Quick Chat and N the Push-to-Talk binding. A revive after the DEFEAT leaderboard opens is not possible (game behavior).
- **All v0.4.0 limitations preserved:** Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing unavailable honestly; End Game LOSE/Reset Save File/Open Shader Map omitted; Add Disturbance no visible offline effect; All Crits/Ricochet/Damage/Rainbow Trail property writes verified but actual damage/bounce/visual trail not measured; FOV mission readback 94.5° at 3.4 s; Woodlands offline only; 12 tabs verified at 2560×1440 (760×560 not visually resized); aimbot HOLD target lock not re-observed; God Mode controlled-hit negation, Stats Cap +60 live upgrade widget, Joker ground pickup, prop 30-cap untested; English only.

---

# Outlaw Menu v0.4.0 — test evidence (preserved)

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.4.0 (12-tab reorganized menu; built-in cheat-menu features; Combat Noclip jump fix; No Spell CD hardening; one-click installer)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Test sessions:** Offline/LAN saloon (`L_Lobby`) and randomized Woodlands (Easy) missions (`L_Map_Woodlands`), local player, Steam launch.  
**Sources:** `research/v05-probe.md`, `research/test-round-3.md`, `research/test-round-4.md`, `research/test-round-5.md`.  
**Local-only helper:** `tools/DevTest.lua` (excluded from every release archive).

**Scope:** 12-tab reorganization (RESOURCES, PROGRESS, JOKERS, COMBAT, AIM & ESP, MOVEMENT, CHARACTER, WORLD, MISSION, PROPS, TELEPORT, SETTINGS; FUN removed), built-in cheat-menu feature equivalents (new `CheatMenu.lua`), Combat Noclip jump/fall-through fix, No Spell Cooldown 16 ms hardening, one-click installer, screenshots of every tab, and preservation of all v0.1.0–v0.3.0 features.

## Results summary (v0.4.0)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 14 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py` before and after the two CheatMenu fixes. |
| Mod load | **Pass** — `Outlaw Menu v0.4.0 loaded. Insert or F8 opens the menu.`, `Outlaw Menu v0.4.0 loaded: 12 tabs, cheats, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.`, `moduleLoadErrors=none`, STATE cheatmenu available=true/inMission=false. |
| 12-tab UI + screenshots | **Pass** — all 12 tabs clicked with real foreground input at 2560×1440, all 12 screenshots captured (`docs/screenshots/tab-*.jpg`), inspected with no overlap/clipping. PROGRESS includes Stats Cap +60 + Save Unlocks; CHARACTER has Third Person/Dist, FOV, Damage, Player Size, Giant Heads, Rainbow Trail; MOVEMENT has Noclip presets, Combat Noclip, Run/Jump/Low Gravity/Slow Motion/You at Normal Speed; WORLD has Time/Weather/Restore/Reveal Map/Storm; MISSION has Finish Objective/Call Extraction/Spawn Boss/Spawn Modifier/End Mission/Uranium/Disturbance/Return; COMBAT has 6 toggles + 4 actions. |
| Moved controls | **Pass** — thirdPerson/dist/FOV/damage/size/rainbow/giantHeads, stats60, unlockAllChallenges/Difficulties (saved=true), slow motion + youNormalSpeed, 6 combat toggles + refillAmmo/resetSpellCd/heal/killAll, world time/weather/reset/reveal, mission actions all exercised live. |
| Combat Noclip jump fix | **Pass** — ON zeroes `JumpZVelocity=0`, `GravityScale=0`, `JumpMaxCount=0` with `MovementMode=5`, collision 0; rapid 6× + 900 ms Space in saloon and Woodlands raised Z continuously with zero drop and MovementMode stayed 5 (one transient Falling→Flying restore logged in mission with zero fall). OFF restored 840 / 1.25 / 1, Mode 1, collision 3/true, MaxFlySpeed 600, Braking 0; normal Space jump verified working again in saloon and mission. W flight, LMB fire (mag 10/10→9/10), Q spell (cooldown 0→89) preserved. |
| No Spell Cooldown | **Pass** — OFF single Q sets `cooldownSpellA=89`; ON rapid Q×3/E×2/C×2 kept A/B/C at 0.0 and spawned +5 spell actors (spam works); 16 ms fastTick keeps cooldowns 0; `resetSpellCd` clears 89→0; `refillAmmo` 8/10→10/10. |
| Built-in cheat features | **Pass** — saloon honest mission-only messages; revealMap true; addUranium +10; finishObjective sets `hasFinishedMainObjective=true`; spawnModifier `modifierMirage` actor/amount; spawnBoss live `BP_BossSpawner_C.F_Activate` new Cryptic enemies (12→13); callExtraction invokes `F_ForceTrainExtraction` (find fix for streamed sublevel); startStorm eventRunning=true/StormIntensity>0 and stopStorm cleans actor/event; addDisturbance honest no visible offline effect; returnToLobby works; endGameWin → `hasFinishedMission=true`, `BP_Leaderboard_C`; unlockAllChallenges/Difficulties saved; storm stop fix calls `F_DisappearStorm` + `F_Child_StopEvent`. |
| Regression / saves | **Pass** — resources/Gold/Souls unchanged, Jokers/aimbot/ESP state, props spawn/clear, teleport look; saves restored from backup and hash-verified (`ca96ea12…` / `0e8c267f…`), live scripts byte-identical to project + DevTest only. |
| One-click installer | **Pass** — tested on a temp game folder: full package auto-installed 18 files, second run backed up existing files and preserved `config.txt` (`noclipKey=H/noclipSpeed=8.0/teleportKey=K`), ModOnly installer installed into existing UE4SS and preserved config; verification prints `Verified Outlaw Menu v...` and `SUCCESS!`. |
| Clean release smoke | **Pass** — clean-installed from `release\build-full` through `install-outlaw-menu.ps1` (backup created, 18 files identical, no config/DevTest); launch showed `Outlaw Menu v0.4.0 loaded... 12 tabs...`; F8 opened header v0.4.0 with 12 tabs; COMBAT/MOVEMENT/CHARACTER/WORLD/MISSION/PROGRESS tabs inspected; No Spell CD ON/OFF; Combat Noclip ON + Space flight (mode 5) + OFF; N Noclip at 5×/3025 + off; J teleport; no errors; saves restored; game closed. |

## Bugs found and fixed during v0.4.0 testing (all syntax-checked, deployed, retested live)

1. `CheatMenu.lua` — `sameWorld` rejected streamed objective-sublevel actors (`BP_BossSpawner_C`, `BP_TrainExtraction_C`), so Spawn Boss/Call Extraction falsely reported none; now accepts live worlds in the offline single-world session. Retested: boss spawner activated, Cryptic enemies 12→13; extraction invoked.
2. `CheatMenu.lua` — `stopStorm` only called `F_DisappearStorm` (eventRunning stayed true, actor live); now also calls `F_Child_StopEvent`. Retested: storm stopped and actor removed.

## Remaining limitations / known limitations (v0.4.0)

- **Built-in cheat menu:** End Game LOSE has no verified loss function/flag (WIN only); Reset Save File (destructive) and Open Shader Map (developer tool) are omitted; Add Disturbance Level calls the game function but showed no visible offline effect; Spawn Modifier discovers loaded `BP_Modifier_*` names (only `modifierMirage` loaded/verified); lobby shop/journal/list/recording/debug buttons are not gameplay cheats. Unlock All Challenges/Difficulties write the save (test backups restored after QA).
- **Combat Noclip:** a brief Falling→Flying restore can still be logged once on the game jump path, but `GravityScale=0`/`JumpZVelocity=0` prevents any fall and movement recovers next tick; vertical speed equals fly speed (fast at high presets).
- **Unchanged limitations:** Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing unavailable honestly; All Crits/Ricochet/Damage/Rainbow Trail writes verified but actual crit damage/in-flight bounce/damage numbers/visual trail unobserved; FOV mission readback 94.5° at 3.4 s (saloon 90–92°); Woodlands offline only; 12 tabs verified at 2560×1440 (760×560 not visually resized); aimbot HOLD target lock not re-observed; God Mode controlled-hit negation, Stats Cap +60 live upgrade widget, Joker ground pickup, prop 30-cap untested; English only.
- **Screenshots:** 12 tab screenshots are from the v0.4.0 test build (header v0.4.0); older feature screenshots may show earlier version headers.

## Clean release smoke (v0.4.0)

- **Installer tests:** On a temp fake Win64 folder, `install-outlaw-menu.ps1` with `release\build-full` exited 0 with `Verified Outlaw Menu v0.4.0`, `SUCCESS!`, 18 mod files, `ue4ss` + `dwmapi.dll` copied; a second run created a backup in `OutlawMenu-Backups\<timestamp>`, printed `Keeping your existing Outlaw Menu settings (config.txt).`, preserved test config; `release\build-modonly` installed into existing UE4SS and preserved config/loader. Both zips contain `INSTALL-OUTLAW-MENU.bat`, `install-outlaw-menu.ps1`, and 18 OutlawMenu files; desktop/verify folders include both installers and matching hashes.
- **Clean install:** stopped game; ran the installer script against the real Win64 folder with `-SourceDir release\build-full -GameWin64 "<Win64>" -SkipLaunch`; exit 0, backup created at `Win64\OutlawMenu-Backups\20261228-171610`, `Verified Outlaw Menu v0.4.0`, `SUCCESS!`. Live `Win64\ue4ss\Mods\OutlawMenu` had **18 files**, `diff -r` identical to `release\build-full\ue4ss\Mods\OutlawMenu`; no `config.txt`, `test-command.txt`, `DevTest.lua`, logs or crash dumps. (Installer backup folder contains the previous dev `ue4ss` with DevTest, outside the live mod folder.)
- **Launch:** Steam → title clicks → Offline/LAN saloon. `UE4SS.log` startup: `noclip speed preset: 5x (default)`, `noclip hotkey: N (default)`, `teleport hotkey: J (default)`, `menu key bound: Insert`, `menu key bound: F8`, `mouse click routing bound`, `Outlaw Menu v0.4.0 loaded. Insert or F8 opens the menu.`, `Outlaw Menu v0.4.0 loaded: 12 tabs, cheats, progress, jokers, aimbot, world, mission controls, teleport, combat noclip ready.` No `DevTest active` lines.
- **UI (real foreground input):** F8 opened menu with header `OUTLAW MENU FAR FAR WEST 0.4.0.2 | v0.4.0`, 12 tabs. Tab clicks routed for jokers/combat/movement/character/world/mission/progress; COMBAT showed 6 toggles + Kill All/Heal/Refill Ammo/Reset Spell Cooldowns; MOVEMENT showed NOCLIP + presets 5x–15x + COMBAT NOCLIP; CHARACTER showed Third Person/Dist/FOV/Damage/Player Size/Rainbow Trail/Giant Heads N/A; WORLD showed Time/Weather/Restore/Reveal Map/Start/Stop Storm; MISSION showed mission controls + Uranium/Disturbance/Return; PROGRESS showed Save Unlocks. Screenshots in `%TEMP%\ffw-smoke4-*.png` / `ffw-tab-*.png` (not packaged).
- **Feature smoke:** NO SPELL COOLDOWN clicked ON/OFF → `[Cheats] No Spell CD ON/OFF`; COMBAT NOCLIP clicked ON → `[Noclip] combat noclip ON pawn=BP_Player_Lobby_C ... mode=5 collision=0/true walk=605.0 fly=3025.0 braking=2048.0`; foreground Space 500 ms → player flew above saloon rooftops, one transient `restored flight mode (3 -> 5)`, mode 5/no drop; clicked OFF → `combat noclip off`. Closed menu; N → `freecam active; MoveSpeed 600.0 -> 3025.0 (5.0x normal 605.0)`, N again → `remove requested`; J → `[Teleport] look trace found no surface; fallback ... -> teleport look direction (no surface hit, sky-floor)`, character moved. No config created by toggles.
- **Cleanup / saves:** stopped game; restored `.save` `ca96ea126ef689a474ac66fad4bb954d23f64d8450e8da1261785c5b4d88b42d` and `.save.bak` `0e8c267f6dd0d9a7224a15e9de1908d6bddbd177c8cafa2964315434d391f025` from backup; live mod 18 files identical to build-full, no helper/config; game closed.
- **Installer polish after smoke:** backup folder names now auto-suffix `-2`, `-3` if two installs happen in the same second, and the fresh-install `Previous files backup:` line only prints when a backup was actually created.

---

# Outlaw Menu v0.3.0 — test evidence (preserved)

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.3.0 (ten-tab combined menu; v0.1.0/v0.2.0 features preserved; Combat Noclip and Teleport added)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8  
**Test sessions:** Offline/LAN saloon (`L_Lobby`) and randomized Woodlands (Easy) missions (`L_Map_Woodlands`), local player, game launched through Steam.  
**Sources:** `research/v03-probe.md`, `research/test-round-3.md`, `research/v04-probe.md`, `research/test-round-4.md`.  
**Local-only helper:** `tools/DevTest.lua` (excluded from every release archive).

**Scope of this revision:** ten tabs (RESOURCES, PROGRESS, JOKERS, COMBAT, AIMBOT, MOVEMENT, FUN, PROPS, TELEPORT, SETTINGS), Noclip speed presets up to 15× with config persistence, Combat Noclip (flying the real character with weapons/spells/HUD), teleport-to-look with rebindable J hotkey, mission objective/boss teleport, weather/time-of-day, prop spawning/clearing, new Cheats values (third-person distance, You at Normal Speed, damage, FOV), new Aimbot features (Shoot Smoothing, Switch Delay, Breakaway, All Crits, Ricochet Auto-Aim, Bow Homing availability), and full preservation of v0.2.0/v0.1.0 features. Detailed commands/log excerpts/screenshots are in `research/test-round-3.md` and `research/test-round-4.md`.

## Results summary (v0.3.0)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — all 14 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py` before each deploy (final check after all fixes). |
| Mod load | **Pass** — startup log `Outlaw Menu v... loaded: categories, cheats, progress, jokers, aimbot, world, teleport, combat noclip ready.`, `moduleLoadErrors=none`; hotkey/config logs for N/J/5×; no mod action errors (only benign `[Aimbot] class discovery failed: nil`). |
| Tabs / UI | **Pass** — all 10 tabs render at 2560×1440; real foreground clicks on FUN (DAY/RAIN/RESTORE SKY), PROPS (Chair quick spawn), MOVEMENT (8× preset, COMBAT NOCLIP), TELEPORT (TELEPORT TO LOOK, key rebind), SETTINGS (Noclip rebind). Screenshots in `docs/screenshots/` (`menu-fun`, `menu-props`, `menu-movement`, `menu-teleport`, `menu-settings`, etc.). |
| Noclip speed presets | **Pass** — default 5×; presets 5/6/8/10/12/15; freecam MoveSpeed 3025/4840/6050/9075 (5×/8×/10×/15×); R boost 2× (9075→18150); active changes applied live; invalid preset 7 rejected; config `noclipSpeed=` written and reloaded across restarts (`10x (from config.txt)`); reset to 5× default. |
| Combat Noclip | **Pass** — saloon and Woodlands: `MovementMode=5`, capsule collision 0, actor collision false, `MaxFlySpeed=3025/4840` (5×/8×), `BrakingDecelerationFlying=2048`; live preset change 4840, R boost 9680→4840; vertical `Space`/`Left Ctrl` (and test flags) up/down; foreground W flight; foreground LMB fired (mag 10/10→9/10); Q cast Spell A (cooldown 0→88); Space briefly flipped to Falling and runtime restored 5 once per state change; teleport during flight stayed MovementMode 5; freecam↔combat switch; OFF restored capsule 3, actor collision true, `MaxFlySpeed=600`, braking 0, Walking; level exit cleared state without error. See `combat-noclip-flight.jpg`, `combat-noclip-mission.jpg`. |
| Teleport-to-look + keybind | **Pass** — default J triggers trace+teleport; landed on floor/wall/ceiling in saloon (capsule-clear) and 15 m forward fallback in Woodlands; rebind J→K via UI saved `teleportKey=K` to config, K worked and J stopped, conflicts with Noclip key rejected, persistence across relaunch (`teleport hotkey: K (from config.txt)`), restored default J. Freecam Noclip + teleport moved freecam and exited Noclip to land character. |
| Objective/boss teleport | **Pass** — Woodlands (two randomized missions): refs resolved (`BP_Area_Cryptic_Totem_C`/`BP_Area_Boss_Cryptic_Train_C` and `BP_Area_MissileLauncher_C`/`BP_Area_Boss_Cryptic_Saloon_C`), teleports landed on floor near area actor XY (Readback grounded); saloon returns `No active mission. Enter a mission first.` See `teleport-objective.jpg`, `teleport-boss.jpg`. |
| Weather / time of day | **Pass** — saloon and outdoor Woodlands: Day (Intensity 4, FogDensity 0.02, pitch 35), Dusk (orange, FogDensity 0.4), Night (blue/dark, FogDensity 1.5, light 0.30/0.38/0.68), Rain (`NS_Rain.bIsActive=true`, FogDensity 1.1), Storm (rain + FogDensity 2.2), Fog (2.6), Clear (0.02, rain off); overlapping presets non-accumulating; snapshot restore (`rain=false, FogDensity=0.75, Intensity=1.0, sunHeight=-40, light color 107/131/206, tint 0.3794/0.4033/0.8021`). See `mission-day/dusk/night/storm.jpg`, `weather-rain.jpg`. |
| Props | **Pass** — 14-prop catalog; nav; spawn Chair/Mug/Skull/ClockTrain ~150 cm ahead (+20 Z); count increments; clear destroys only spawned props and leaves saloon map props/chairs intact; mission spawn/clear worked. See `props-spawned.jpg`, `menu-props.jpg`. |
| World toggles | **Pass** — Giant Heads honest-unavailable; Rainbow Trail ON tinted 178 pooled bullets (bulletColor cycling) and OFF restored 178/0; resetcheats reset atmosphere/props/rainbow trail. Caveat: bulletColor tint approximation, no ribbon class; visual trail appearance unconfirmed. |
| Cheats new values | **Pass** — Third Person Dist 3.5m→`emoteArmLenght=350`/SpringArm 349.998, 4.5m→450, reset 300 (screenshot `menu-thirdperson` older; v0.3 3.5m view verified); Slow Motion+You at Normal Speed (50% + dilation 2.0 → `GetActorTimeDilation 1.0`; 20%/50%/100% sync 5/2/1; OFF restores); Damage 1.5 readback on pooled bullets (`damageBonusPercent`) and reset 1.0; FOV 90 holds 90–92° in saloon (16 ms reapply), mission visual zoom confirmed (readback 94.5° at +3.4 s), reset restores 110/100. |
| Aimbot new features | **Pass** — defaults Shoot Smooth 95 / Switch Delay 0.15 / Breakaway 3.0; clamp/messages; `aimreset` restores defaults incl. ricochets=2; All Crits saloon 6→9 bones and Woodlands mission enemy 6→54, restored 6; Ricochet Auto-Aim pooled bullets `ricochetsLeft` 0→2→0 and mission enemy-fire readback `RicochetsLeft=2`, restored 0; Bow Homing honest-unavailable; ESP/aim toggles unchanged. Caveats: arrow `isCritical`/crit damage and in-flight bounce not observed; HOLD targetName stayed nil (no enemy in aim FOV at objective/boss areas this run; v0.2.0 HOLD/ALWAYS mission behavior retained). |
| Regression v0.2.0 | **Pass** — God Mode, Infinite Dash, Third Person, Low Gravity, Run Speed, Slow Motion, Player Size, resetCheats; Gold/Souls/resources and progress state unchanged; aimbot/ESP state; Joker browse state; saloon inventory `invdump rows=118` original values. |

## Bugs found and fixed during v0.3.0 testing (all syntax-checked, deployed, retested live)

1. `World.lua` — Rainbow Trail class discovery used `FindAllOf('Class')` (nil on this build); added live-actor class fallback (0 → 178 bullets tinted/restored).
2. `Cheats.lua` — Damage multiplier class discovery had the same issue; added actor-scan fallback (now applies 1.5 to pooled bullets).
3. `Aimbot.lua` — All Crits replaced authored bone list (6→3 on training target); now unions authored + mesh bones (6→9 saloon; 6→54 mission).
4. `Aimbot.lua` — `A.reset()` now resets `ricochets` to 2.
5. `main.lua` — FOV reapply loop 50 ms → 16 ms (saloon holds 90–92° for 90°).
6. `Noclip.lua` — combat enable crashed on zero-return `tostring(U.field(...))`; fixed and collision log uses `GetCollisionEnabled()`.
7. `Teleport.lua` — saloon `activeMission` empty struct reported `inMission=true`; now true only when objective/boss class refs resolve.
8. `Teleport.lua` — mission `S_Mission` field iteration (`struct:ForEachProperty`) and class-ref reading fixed; resolves randomized objective/boss refs.
9. `Teleport.lua` — failed/zero `LineTraceSingle` hit treated as real and teleported to origin; now requires truthy trace + nonzero location (sky fallback works).
10. `tools/DevTest.lua` — state prints noclip speed/preset, World toggles formatted, combatActive/combatAvailable, teleport state, capture target; added teleport/combat/world/noclip commands (local-only).

## Remaining untested / known limitations (v0.3.0)

- **Stat Points / Joker Slots / Prestige / Giant Heads:** unavailable (no verified field/key/bone-scale setter); reported honestly.
- **Bow Homing:** unavailable on 0.4.0.2 (no writable arrow velocity/direction property found by runtime probe).
- **All Crits / Ricochet Auto-Aim / Damage / Rainbow Trail:** property writes verified (bone lists, `ricochetsLeft`, `damageBonusPercent`, `bulletColor`); actual crit damage, in-flight ricochet bounce, damage numbers and visual trail appearance were not independently observed.
- **FOV:** saloon held 90–92° for 90°; mission readback 94.5° at +3.4 s while easing; visible zoom confirmed. **Combat Noclip:** Space briefly flips to Falling, runtime restores 5; vertical speed equals flight speed (fast at high presets). **Teleport:** objective/boss tested in Woodlands only; other maps untested; freecam Noclip exit in saloon can swap lobby pawn to `BP_Player_C` (re-enter/relaunch if mission prompt fails).
- **Aimbot:** no line-of-sight check; HOLD/ALWAYS live target lock not re-observed in the latest mission run (no enemy in FOV); v0.2.0 mission HOLD/ALWAYS verification retained. Weakspot bones verified on saloon training targets only.
- **Window/layout:** 10 tabs verified at 2560×1440; 760×560 minimum layout was not visually resized (layout code fits panels ≤480 px and 11 pt tabs). 
- **Other:** Woodlands (Easy) offline only; no other maps, multiplayer clients, prop 30-cap, God Mode controlled-hit negation, Stats Cap +60 live upgrade widget, Joker ground pickup, or 8× freecam preset in mission (saloon freecam 8× and mission Combat Noclip 8× verified).
- **Screenshots:** v0.3.0 captures were taken during testing before the version bump; some headers show v0.2.0 while the shipped build declares v0.3.0.

## Clean release smoke (v0.3.0)

- **Build:** `tools\build-release.ps1` exit 0 with all five PASS lines (`full mod files match project source (17 files)`, `no helper/config/log/crash artifacts in full`, `modonly mod files match project source (17 files)`, `no helper/config/log/crash artifacts in modonly`, `WithUE4SS loader core matches vendor UE4SS core (18 files)`). `tools\check_lua.py` passed on all 14 `OutlawMenu\Scripts\*.lua` and `tools\DevTest.lua` (local-only, not shipped).
- **Clean install (no DevTest):** stopped game; removed `Win64\ue4ss`; copied `release\build-full\ue4ss` and `dwmapi.dll`. Live `Win64\ue4ss\Mods\OutlawMenu` had **17 files**, `diff -r` identical to `release\build-full\ue4ss\Mods\OutlawMenu`; no `config.txt`, `test-command.txt`, `Scripts\DevTest.lua`, logs or crash dumps.
- **Launch:** Steam launch → EULA OK → CREATE SESSION → OFFLINE/LAN → saloon (~22 s). `UE4SS.log` startup:
  `noclip speed preset: 5x (default)`, `noclip hotkey: N (default)`, `teleport hotkey: J (default)`, `menu key bound: Insert`, `menu key bound: F8`, `mouse click routing bound`, `Outlaw Menu v0.3.0 loaded. Insert or F8 opens the menu.`, `Outlaw Menu v0.3.0 loaded: categories, cheats, progress, jokers, aimbot, world, teleport, combat noclip ready.` No `DevTest active`; only benign `[Aimbot] class discovery failed: nil`.
- **UI (real foreground input):** F8 opened the menu with header `FAR FAR WEST 0.4.0.2 | v0.3.0` (RESOURCES active); clicked TELEPORT, MOVEMENT, FUN, PROPS tabs — all rendered with no "module unavailable" and no errors; MOVEMENT showed NOCLIP + presets 5x/6x/8x/10x/12x/15x + COMBAT NOCLIP. Screenshots in `%TEMP%\ffw-smoke3-menu.png`, `-teleport.png`, `-movement.png`, `-fun.png`, `-props.png`, `-movement-8x.png`, `-combat.png`, `-noclip-off.png`, `-teleport-j.png` (not packaged).
- **Preset/config:** real click on MOVEMENT **8x** → message `Noclip speed preset: 8x. Saved.`, 8x highlighted, `config.txt` written `noclipKey=N`, `noclipSpeed=8`, `teleportKey=J`; set back to 5x via real click; config removed after stopping game.
- **Noclip / Teleport / Combat Noclip:** N → `freecam active; MoveSpeed 600.0 -> 4840.0 (8.0x normal 605.0)`, `freecam camera matched to player FOV 110.00; post-process disabled`; N again → `remove requested`, `exit camera held at player FOV 110.00 across the game transition (20 corrections)`, HUD returned. J → `[Teleport] look trace hit ... -> (1642.6,13275.6,451.1)`, `teleport look point (wall-floor)`, character moved. F8 → MOVEMENT COMBAT NOCLIP click → `[Noclip] combat noclip ON pawn=BP_Player_C ... mode=5 collision=0/true walk=605.0 fly=4840.0 braking=2048.0`; Space briefly produced `combat noclip restored flight mode (3 -> 5)` with no crash; click again → `combat noclip off`.
- **Shutdown / save restore:** stopped game (closed); restored original saves from `%TEMP%\ffw-save-backup-20261228-145720`; SHA-256 verified `.save` `ca96ea126ef689a474ac66fad4bb954d23f64d8450e8da1261785c5b4d88b42d`, `.save.bak` `0e8c267f6dd0d9a7224a15e9de1908d6bddbd177c8cafa2964315434d391f025`; live `OutlawMenu` 17 files identical to clean build, no helper/config/log/crash files; backup folder intact.

---

# Outlaw Menu v0.2.0 — test evidence (preserved)

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.2.0 (tabbed combined menu; v0.1.0 features preserved)  
**Game:** Far Far West 0.4.0.2 — **CL 5353 — Steam build 27610343**, Unreal Engine 5.8.4  
**Loader:** UE4SS v3.0.1-1183 (Git SHA `cdbc0b66`) with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit v1.2.8. UE4SS Blueprint-function script hooks do not fire on this build; button clicks are routed via a native left-mouse key binding.  
**Test sessions:** Offline/LAN saloon (`L_Lobby`) and a Woodlands (Easy) mission (`L_Map_Woodlands`); local player; game launched normally through Steam.  
**Sources:** `research/test-round-1.md`, `research/test-round-2.md`, `research/followup-currency-probe.md`, `research/current-build-probe.md`.  
**Local-only helper used for testing:** `tools/DevTest.lua` (excluded from every release archive). No game files were modified.

**Scope of this revision:** seven-tab menu (RESOURCES, PROGRESS, JOKERS, COMBAT, AIMBOT, MOVEMENT, SETTINGS), five other resources with live HUD refresh, progress edits (hero/weapon/magic), 153-Joker browser and mission spawner, combat toggles/actions, aim assist/ESP, movement FUN controls, and the preserved Noclip/no-zoom camera/N-hotkey behavior. The v0.1.0 evidence is preserved below.

Screenshots in `docs/screenshots/` were captured from the tabbed test build before the `VERSION` bump; the menu header in those captures shows `v0.1.0`. The Combat capture predates the callable-UFunction fix (No Reload is shown dimmed in the saloon in that capture).

## Results summary (v0.2.0)

| Area | Result |
| --- | --- |
| Lua syntax | **Pass** — every `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` passed `tools/check_lua.py` before each deploy. |
| Mod load | **Pass** — `Outlaw Menu v0.1.0 loaded: categories, cheats, progress, jokers, aimbot, noclip ready.` (test build header; final build logs v0.2.0), `menu key bound: Insert`, `menu key bound: F8`, `mouse click routing bound`; `STATE menu ... moduleLoadErrors=none`. |
| Menu / tabs | **Pass** — all 7 tabs render without error at 980×740; tab clicks route to the right tab; Gold 10K preset click via real mouse applied and saved. |
| Resource rows | **Pass** — all 5 other resources render with `+100 / +1K / +100K / MAX`; verified Blueprints 3→103, Quest Tokens 4→14, Jingle Bells 116→216, XP Tickets 0→100→250, Fishcoins 0→500; each restored to original afterwards. |
| Resource save/append | **Pass** — missing rows created (`moneyTicket`, `moneyFishCoin`); existing rows updated; native getter verify + `F_ForceSave` + save-object read-back; `DIAG invdump` confirmed row values. |
| HUD refresh | **Pass** — `UI_Equipment_PlayerStats_C` caches/labels updated immediately: `cacheTickets=100`, HUD `100 XP TICKETS`; `cacheFishcoins=500`; Hero `Text=STR:LEVEL 100` / `cacheLevel=99000`; Gold/Souls HUD sync. |
| Progress — hero | **Pass** — `itemHero` 49,250 XP (level 50) → 99,000 XP (level 100), saved; HUD LEVEL updated immediately after the Hud.lua extension; restored to 49,250 (level 50). |
| Progress — weapons/magic | **Pass (behavior noted)** — equipped `itemWinchester` 18,000 (19) → 19,000 (20) → 29,000 (30) → 99,000 (100); Max All Weapons set 14 rows to 99,000, adding 10 missing weapon rows; Max All Magic set 6 rows to 99,000, adding `itemIce`. Rows were restored from the pre-test save backup. |
| Progress — unavailable | **Pass (messages)** — Stat Points `+1/+10` and Joker Slots `+1/MAX` return clear unavailable messages; prestige rows hidden (no `S_PlayerProgress` prestige field on 0.4.0.2). |
| Jokers — browse | **Pass** — 153 collectible entries loaded from `JokerData.lua`; `jokerstep` changes selection (`AIMING BURST (2/153)`); mode cycles DIRECT ↔ GROUND; navigation/mode work in the saloon after fix #4. |
| Jokers — spawn | **Pass (mission)** — mission-only gate in saloon (`Jokers can only be spawned in a mission.`); in Woodlands DIRECT added to `AC_PlayerStateJoker.playerLocalJokers` (persistent `itemHeroJokers` unchanged); GROUND created `BP_Pickable_Joker_Dropped_C` 150 cm ahead (player X 29583.5 → drop X 29733.5). Ground pickup not performed. |
| Combat toggles | **Pass** — saloon + Woodlands: God Mode (`invincible=true`, heal 130/130; damage negation not hit-tested); Infinite Dash (9/9/9, OFF maxDash=1); No Reload (mission tick refilled mag 0→10 and reserve 1→113); No Recoil (`weaponRecoil` 0.5→0, recoil timeline 0.7→0); No Spell CD (`cooldownSpellA` 5→0); Freeze AI (`CustomTimeDilation` 1.0→0.0001→1.0, 19 mission enemies + training targets); 3rd Person (`isTpsMode=true/false`); Stats Cap +60 toggle/hook registered, live widget patch untested. |
| Combat actions | **Pass** — Kill All Enemies destroyed 24 mission enemies and skips saloon training dummies (`No enemies found in this world.`); Heal to Full restored 130/130; Reveal Map set `BP_GameState_C.mapRevealed=true`. |
| Movement FUN | **Pass** — Run Speed x1.5: `buffMoveSpeed=302.5`, `MaxWalkSpeed=605 → 907.5`, reset 605; Jump x1.5: `JumpZVelocity 840 → 1260 → 840`; Low Gravity: `buffGravity=-0.65`, `GravityScale=1.25 → 0.6 → 1.25`; Player Size x1.5: scale 1.0 → 1.5 → 1.0; Slow Motion 80%: `TimeDilation 1.0 → 0.8 → 1.0` via GameplayStatics. |
| Aimbot | **Pass** — Woodlands: HOLD mode wrote control rotation via `SetControlRotation` after `isPressingAim=true` (yaw -90 → -94.34, target `Cryptic Grunt`); ALWAYS mode moved rotation after 1.2 s (yaw -80 → -74.21, later target `Cryptic Nuker`); `aimtoggle:autoCrit` returned `Not available on this game build.` |
| ESP overlay | **Pass** — saloon training targets and Woodlands enemies; `ESP state count=2 viewport=2560.0x1440.0 attached=true` (Cryptic Nuker, Goblin); overlay text visible in `mission-esp.jpg`; passive host (`espPassive=true`, no mouse panel/input capture). |
| Noclip regression | **Pass** — toggle on/off (`MoveSpeed=3025.0`, 5×), exit FOV guard `exit camera held at player FOV 110.00 across the game transition (19 corrections)`; exit-at-camera preserved. |
| Settings | **Pass** — rebind button toggles capture/cancel in SETTINGS tab without creating `config.txt`; Reset All Cheats (`resetCheats`) reset toggles/values. |
| Save restore | **Pass** — pre-test save backup restored; final launch in saloon showed `moduleLoadErrors=none`, `invdump rows=118` and the exact original rows (list below). |

## Bugs found and fixed during v0.2.0 testing

| # | Bug | File(s) | Root cause | Fix |
| --- | --- | --- | --- | --- |
| 1 | Progress tab hid MAGIC/EXTRAS/Stat Points behind panel bars | `CanvasView.lua`, `MousePanel.lua` | UMG canvas draw order is child attach order, not per-frame scene order; panel bars from earlier tabs painted over reused text widgets. | Apply scene command index as canvas z-order (`CanvasPanelSlot:SetZOrder`) for bars/text/inputs/scroll and pass `z` to `MousePanel:button`; added `SetZOrder` to required functions. |
| 2 | Aimbot labels truncated (`FOV: 20°` → `2°`, `Smoothing: 70%` → `7%`) | `main.lua` | `fmtTrim` stripped trailing zeros unconditionally. | Only strip trailing zeros when the formatted string contains a decimal point. |
| 3 | Aimbot sub-toggles sent the widget id (`aim-esp`) instead of the setting key (`esp`); AUTO-PAUSE showed OFF while active | `main.lua` | One `id` used for both button id and toggle key. | `aimToggleButton(buttonId, toggleId, ...)` with explicit toggle key. |
| 4 | Jokers navigation/mode disabled in the saloon | `main.lua` | Nav/mode used the module `available`, which is false outside a mission. | `catalogReady` from catalog items/reason; nav/mode enabled in saloon, spawn still gated. |
| 5 | Reflected UFunctions treated as non-functions (No Reload always unavailable; 3rd Person, GameplayStatics time dilation, stats label skipped; Player Size always failed) | `Cheats.lua` | UE4SS exposes UFunctions as callable `userdata` (`GetClass()` = `Class /Script/CoreUObject.Function`). | Added `isCallable()` and used it in `hasFunction`, `callZeroArg`, third-person, size, GameplayStatics, upgrade label lookup, restore. |
| 6 | `F_UpdateSpeed`/`F_UpdateGravity` called with zero args → `UFunction expected 1 parameters, received 0`; gravity/speed reset left stale values | `Cheats.lua` | Both Blueprint functions take one numeric argument added to the instance field (`buffMoveSpeed`/`buffGravity`). | Added `callNumberArg`; after direct field writes pass `0`, fixing gravity/speed refresh and resets. |
| 7 | Run Speed x1.5 barely changed speed (`buffMoveSpeed=0.5`, `MaxWalkSpeed=605.5`) | `Cheats.lua` | `buffMoveSpeed` is an additive raw walk-speed delta, not a multiplier offset. | Store `baseWalk = MaxWalkSpeed - currentBuff`; write `baseWalk * (mult - 1)` then `F_UpdateSpeed(0)`. x1.5 → 907.5; reset → 605. |
| 8 | ESP never displayed: `viewport=1.0x1.0`, entries empty, overlay not attached | `CanvasView.lua`, `main.lua` | `viewport()` used a controller that is nil before the renderer's first `_create()`. | Falls back to `getController()`; ESP/overlay treat ≤1×1 as invalid and fall back to 2560×1440. |
| 9 | DevTest `resource:` command unrecognized | `tools/DevTest.lua` (local only) | Lua patterns have no `(set\|add)` alternation. | Captured mode as `([%w_]+)` and validated `set`/`add`; added table-arg `callfn` and `fntype:` probe. |

## RESOURCES / PROGRESS verification detail

- **Resources (Round 2, final):** `PlayerProgress.state()` lists 5 resources in order: Blueprints, Quest Tokens, XP Tickets, Fishcoins, Jingle Bells. Verified add/set and HUD read-back:
  - XP Tickets: `resource:xpTickets:add:100` → row created `moneyTicket = 100`, rows 118→119, `cacheTickets=100`, HUD `100 XP TICKETS` (`menu-resources-tickets.jpg`). `set:250` → 250, `cacheTickets=250`.
  - Fishcoins: `resource:fishcoins:add:500` → row created `moneyFishCoin = 500` (canonical FName `moneyFishcoin`), rows 119→120, `cacheFishcoins=500`, state 500. Lobby hides the fishcoin HUD element (`showFishcoins=false`), but the cache updated.
  - Blueprints 3→103, Quest Tokens 4→14, Jingle Bells 116→216 (Round 1); all restored.
  - Gold preset regression: `presetGold:10000` → menu/HUD 10,000, saved; restored to 9,999,999.
- **HUD refresh mechanism:** `Hud.lua` calls `BPFL_PlayerDatas_C.F_RefreshInventoryCache(gi)` then the live `UI_Equipment_PlayerStats_C` functions (`F_UpdateGold`, `F_UpdateSouls`, `F_UpdateTickets`, `F_UpdateFishcoins`, `F_UpdateQuestTokens`, `F_UpdateBlueprints`, `F_UpdateEventCurrency`, `F_UpdateLevel`, `F_UpdatePrestige`, `F_UpdateVisibilities`, `F_Refresh`), with direct TextBlock fallback for Gold/Souls. Round 1 had found level HUD did not refresh (`Hud.refresh()` only updated Gold/Souls); Round 2 verified `Text=STR:LEVEL 100` / `cacheLevel=99000` immediately after `progress:maxHero`, and `LEVEL 50` / `cacheLevel=49250` after restore.
- **Progress levels:** `maxHero` → 49,250 XP (level 50) → 99,000 XP (level 100); equipped `itemWinchester` 18,000 (19) → 19,000 (20) → 29,000 (30) → 99,000 (100); Max All Weapons → `All 14 weapon levels set to 100; saved.` (existing 4 rows + 10 appended: `itemBanjo, itemBoomerang, itemBow, itemDualRevolver, itemJetpack, itemKnuckles, itemLasso, itemLongRanger, itemMinigun, itemShotgun`); Max All Magic → `All 6 magic levels set to 100; saved.` (existing 5 + appended `itemIce`). Rows restored from the pre-test save backup.
- **Unavailable:** `Stat points cannot be edited on this build: no verified stat point field was found.`; `Joker slots cannot be edited on this build: no verified Joker slot field was found.`; prestige is not stored in `S_PlayerProgress` on 0.4.0.2.

## Mission (Woodlands — Easy) verification detail

Entry: `BP_Player_Lobby_C:F_StartMissionPreparation` opened the map UI; the Woodlands icon was selected and START MISSION clicked (real foreground input); mission loaded in ~18–22 s. Player spawn `BP_Player_C` at `(29583.5, 18421.9, 445.1)`, 24 enemies (`Marauder`, `Cryptic Grunt`, `Cryptic Revolver`, `Cryptic Nuker`, `Goblin`). Mission state: cheats available, jokers available, progress `canApply=false` (`Return to the saloon to edit permanent progress.`), stats60 unavailable (`Only available in the saloon.`). Return via `BP_PlayerState_C:F_GoToLobby_Server`.

| Feature | Mission result |
| --- | --- |
| God Mode | `invincible=true`, heal 130/130, OFF false; damage negation not hit-tested. |
| Infinite Dash | 9/9/9 ON, `maxDash=1` OFF. |
| No Reload | Ammo set to mag 0 / reserve 1 → next probe mag 10 / reserve 113 (tick refilled). |
| No Recoil | `weaponRecoil` 0.5→0; `T_RecoilAlpha_Alpha` 0.7→0. |
| No Spell CD | `cooldownSpellA` 5.0→0.0 (B/C 0.0). |
| Freeze AI | `Freeze AI: ON (19 frozen)`; `CustomTimeDilation` 0.0001 → 1.0 OFF. |
| Kill All Enemies | `[Cheats] enemies destroyed: 24`; `Destroyed 24 enemies.` |
| 3rd Person | `isTpsMode` true → false. |
| Movement values | Run Speed 907.5 → 605; Jump 1260 → 840; scale 1.5 → 1.0; TimeDilation 0.8 → 1.0. |
| Aimbot HOLD | `isPressingAim=true` → `aim write active via SetControlRotation (first target: Cryptic Grunt)`; rotation `(0,-90,0)` → `(-2.14,-94.34,0)`. |
| Aimbot ALWAYS | rotation moved after 1.2 s `(0,-80,0)` → `(-1.50,-74.21,0)`; later target `Cryptic Nuker`. |
| Aimbot unavailable | `aimtoggle:autoCrit` → `Not available on this game build.` |
| ESP | `count=2 viewport=2560.0x1440.0 attached=true entries[Cryptic Nuker(1280.0,720.8,d=25229,hp=200.0), Goblin(2269.0,744.8,d=40438,hp=255.0)]`; visible in `mission-esp.jpg`. |
| Jokers DIRECT | `Direct grant requested: "AIMING BURST".`; `AC_PlayerStateJoker.playerLocalJokers=<array n=1>`; persistent `itemHeroJokers` unchanged. |
| Jokers GROUND | `Requested spawn: "AIMING BURST"...`; `BP_Pickable_Joker_Dropped_C` at `(29733.5, 18420.9, 415.1)` = 150 units ahead of the player. Pickup not performed. |
| Saloon training targets | Freeze AI `CustomTimeDilation` 0.0001→1.0; Kill All skips dummies; ESP lists dummies; 3rd Person verified. |

## Aimbot/ESP caveats verified during testing

- Saloon lobby `canUseWeapons=false`: aim assist stays paused there; it works in Woodlands with a usable weapon (`Leveredge` / `itemWinchester`, 10/10 mag, 113 reserve).
- Target selection has **no line-of-sight check** (aim cone + priority only).
- Special-class target filters use class-name heuristics (pigs/bells/gifts); those classes were not observed live in the saloon, and no special target was observed in the mission run. `BP_GhostChurchBell_Heal_C`, `BP_Animal_Pig_Pickable_C`, `BP_Pickable_KrumpusBell_C` exist as classes in the probe, but filter behavior on them was not exercised live.
- Weakspot bone names (`DEF_Head`/`Head`/`DEF_Neck`/`Neck`/`DEF_Jaw`/`Jaw`) were verified on saloon training targets only; mission enemies use the same lookup with a +50 cm fallback above the actor origin if no bone is resolved.
- Heal Bell HP threshold was not observed with a live heal bell (no heal-bell target was selected in the mission run).
- Transient log during mission travel with ESP enabled: `[Aimbot] class discovery failed: nil` (once; `pcall(FindAllOf,'Class')` returned nil mid-transition). The next class refresh succeeded and ESP worked; not fixed because it is benign and self-correcting.

## Save/state safety — final state

All modified inventory rows were restored during tests, and the save files were additionally restored from the pre-test backup (`%TEMP%\ffw-save-backup-20261228-132746\76561198077441119.save` + `.bak` → `%LOCALAPPDATA%\FarFarWest\Saved\SaveGames\`). Clean saloon relaunch after final restore:

```text
STATE menu activeTab=resources visible=true ... moduleLoadErrors=none
STATE progress available=true canApply=true reason= heroLevel=50 heroPrestige=nil
  weapon=itemWinchester:19 weaponPrestige=nil statPoints=0 jokerSlots=0
  resources{blueprints:3,questTokens:4,xpTickets:0,fishcoins:0,jingleBells:116}
DIAG invdump rows=118 ok=true
  moneyGold=9999999, moneySoul=9999999, moneyBlueprint=3, moneyQuestToken=4, moneyJingleBell=116,
  itemHero=49250, itemPistol=10602, itemQuadCylinder=20000, itemSheriffStar=7000, itemWinchester=18000,
  itemAcid=1550, itemElec=5295, itemFire=7622, itemVoodoo=25083, itemCactus=50175
```

No `moneyTicket` / `moneyFishCoin` / extra weapon / `itemIce` rows remained. This save's original Gold is **9,999,999** (not 999,999,999; older v0.1.0 notes referred to a different value). `test-command.txt` and `config.txt` were removed; `DevTest.lua` was left installed only in the development install (not in any release archive).

## v0.2.0 clean release smoke (2026-12-28)

The final `VERSION = '0.2.0'` build was clean-installed from `release\build-full` (live `ue4ss` folder replaced; `ue4ss\Mods\OutlawMenu` = 15 files, byte-identical to `release\build-full\ue4ss\Mods\OutlawMenu`; **no** `config.txt`, `test-command.txt`, `Scripts\DevTest.lua`, logs, or crash dumps) and launched normally through Steam. No `DevTest.lua` or helper was present during this run.

- **Pre-build checks:** `tools\check_lua.py` passed on all 12 `OutlawMenu\Scripts\*.lua` files and on `tools\DevTest.lua` (local-only helper). `tools\build-release.ps1` reported: `PASS: full mod files match project source (15 files)`, `PASS: no helper/config/log/crash artifacts in full`, `PASS: modonly mod files match project source (15 files)`, `PASS: no helper/config/log/crash artifacts in modonly`, `PASS: WithUE4SS loader core matches vendor UE4SS core (18 files)`. Archives contain 12 scripts (incl. `JokerData.lua`), `enabled.txt`, 2 license files, `OutlawMenu-Docs` (README, CHANGELOG, TEST-EVIDENCE, THIRD-PARTY-NOTICES, LICENSE, licenses, screenshots), `README-FIRST.txt`, and no DevTest/config/test-command/log/crash entries.
- **Clean launch log (`UE4SS.log`):**
  - `[OutlawMenu] noclip hotkey: N (default)`
  - `[OutlawMenu] menu key bound: Insert`
  - `[OutlawMenu] menu key bound: F8`
  - `[OutlawMenu] mouse click routing bound`
  - `Outlaw Menu v0.2.0 loaded. Insert or F8 opens the menu.`
  - `Outlaw Menu v0.2.0 loaded: categories, cheats, progress, jokers, aimbot, noclip ready.`
  - No `DevTest active` line, no Outlaw Menu errors, and no optional-module-unavailable / module load failure lines.
- **Title flow:** background window clicks (`ffw-click.ps1`) on EULA OK (1281,1157) → CREATE SESSION (475,575) → OFFLINE/LAN (1282,967), ~24 s wait; reached the Offline/LAN saloon. Saloon HUD showed LEVEL 50, 0 XP TICKETS, 9,999,999 SOULS, 9,999,999 GOLD, 116 JINGLE BELLS (`%TEMP%\ffw-clean-saloon.png`).
- **Menu open (real foreground F8):** `SetForegroundWindow` succeeded (`isForeground=True`); foreground `keybd_event` with F8 (VK 0x77) opened the menu. Screenshot `%TEMP%\ffw-clean-menu1.png` shows header `OUTLAW MENU  FAR FAR WEST 0.4.0.2 | v0.2.0` and the RESOURCES tab with Gold 9,999,999, Souls 9,999,999, Blueprints 3, Quest Tokens 4, XP Tickets 0, Fishcoins 0, Jingle Bells 116. A second foreground F8 closed it; HUD returned (`%TEMP%\ffw-clean-closed.png`).
- **Noclip hotkey (real foreground N):** pressing N with the menu closed logged `action toggleNoclip`, `[Noclip] spawn requested at (-89.5, 13275.6, 424.7) distance-from-pawn=129.32`, `normal walk speed=605.0; default flight speed=3025.0 (5.0x)`, `player camera FOV=110.0`, `freecam active; MoveSpeed 600.0 -> 3025.0 (5.0x normal 605.0)`; screenshot `%TEMP%\ffw-clean-noclip-on.png` shows the clear freecam view with HUD hidden. A second N logged `remove requested` and `exit camera held at player FOV 110.00 across the game transition (20 corrections)`; HUD, weapon, and character returned (`%TEMP%\ffw-clean-noclip-off.png`). `speed`/DevTest commands were not used (clean release has no helper).
- **Post-smoke state:** game closed (process stopped); live `OutlawMenu` remained byte-identical to `release\build-full\ue4ss\Mods\OutlawMenu` with no `config.txt` / `test-command.txt` / `DevTest.lua` / logs / crash dumps. The game rewrote the save files on launch/exit (no resource edits were made); the original pre-test save was restored again from `%TEMP%\ffw-save-backup-20261228-132746\` and hash-verified: `76561198077441119.save` SHA-256 `ca96ea126ef689a474ac66fad4bb954d23f64d8450e8da1261785c5b4d88b42d`, `76561198077441119.save.bak` SHA-256 `0e8c267f6dd0d9a7224a15e9de1908d6bddbd177c8cafa2964315434d391f025` (match backup; backup folder left intact). The loaded saloon HUD confirmed the original values (Gold/Souls 9,999,999, Jingle Bells 116, XP Tickets 0, LEVEL 50).

## Remaining untested / known limitations (v0.2.0)

1. **Stats Cap +60 live UI patch:** toggle works and the Blueprint refresh hook registers (`hook=true`), but no live `UI_Equipment_Item_C` existed until the saloon upgrade menu is opened manually; the `amountAvailableUpgrades=-1` patch/restore and label behavior were not observed on a live widget.
2. **God Mode damage negation:** only `invincible`/health fields were verified; no controlled enemy hit was taken.
3. **Joker GROUND pickup:** the dropped `BP_Pickable_Joker_Dropped_C` was verified; walking over/picking it up was not performed.
4. **Stat Points / Joker Slots / Prestige:** unavailable — no verified editable field/key on 0.4.0.2.
5. **All Crits / Bow Homing / Ricochet Auto-Aim:** unavailable (`Not available on this game build.`); Ricochets setting stored/displayed only.
6. **Aimbot target heuristics:** no line-of-sight check; pigs/bells/gifts filters and Heal Bell threshold were not observed live; weakspot bones verified for saloon training targets only.
7. **Maps/multiplayer:** mission testing covered Woodlands (Easy) offline only; other mission maps, dedicated servers, and multiplayer clients were not tested.
8. **Nexus 145 features:** weather/time-of-day/props/cosmetics not implemented.
9. **Language:** menu is English only (no RU toggle).
10. **Transient log:** `[Aimbot] class discovery failed: nil` once during mission travel with ESP enabled; self-corrected.
11. **Screenshots:** captured on the tabbed test build before the `VERSION` bump; header shows v0.1.0.

## Screenshot evidence (v0.2.0)

- `screenshots/menu-resources.jpg` — RESOURCES tab: Gold/Souls 9,999,999, other resources (Blueprints 3, Quest Tokens 4, XP Tickets 0, Fishcoins 0, Jingle Bells 116), HUD LEVEL 50.
- `screenshots/menu-resources-tickets.jpg` — XP Tickets 0→100; HUD shows `100 XP TICKETS`.
- `screenshots/menu-progress.jpg` — PROGRESS tab after fix #1: Character, Weapons (itemWinchester level 19), Magic, Extras visible.
- `screenshots/menu-jokers.jpg` — JOKERS tab after fix #4: browse/mode enabled, SPAWN disabled with mission-only reason.
- `screenshots/menu-combat.jpg` — COMBAT toggles/actions (early capture; see header note).
- `screenshots/menu-aimbot.jpg` — AIMBOT tab after fixes #2/#3: FOV 20°, Smoothing 70%, AUTO-PAUSE ON.
- `screenshots/mission-esp.jpg` — Woodlands mission with ESP labels (Cryptic Nuker, Goblin distances).
- `screenshots/menu-thirdperson.jpg` — 3rd Person ON (Settings tab shown, 100 SP / 130 HP, third-person camera).
- v0.1.0 captures preserved: `screenshots/menu-hud-sync.jpg`, `screenshots/menu-noclip-on.jpg`, `screenshots/noclip-freecam.jpg`.

---

# Outlaw Menu v0.1.0 — test evidence (preserved baseline)

**Date:** 28 December 2026  
**Mod:** Outlaw Menu v0.1.0 (new, separate mod; not the Gold & Soul Editor)  
**Game:** Far Far West 0.4.0.2 — Steam build **27610343**
- Engine: Unreal Engine **5.8.4** (`5.8.4-5353+++depot+ReleaseEngine_Dev`)
- Executable ProductVersion: `++depot+ReleaseEngine_Dev-CL-5353`
- Game log ProjectVersion: `0.4.0.2 - CL 5423`
- Test sessions: Offline/LAN, saloon (`L_Lobby`), local character loaded

**Loader:** UE4SS v3.0.1-1183 (Git SHA `cdbc0b66`) with the four 0.4.0.2 signatures and `UE4SS-settings.ini` from halu103's Far Far West modkit (v1.2.8). UE4SS resolves `StaticConstructObject_Internal`, `GNatives` and `ProcessLocalScriptFunction`, loads the mods and reaches `Event loop start` without the earlier scan loop.

**This revision covers:** the preset-only Gold/Souls UI, Noclip's **5× default flight speed**, the moved speed-boost key, the **direct, rebindable Noclip hotkey (default N)**, and the **no-zoom Noclip camera** (entry FOV match plus exit FOV/focal hold). Earlier-verified items (HUD refresh, saving, clear camera, exit-at-camera, click routing) remain in the build; the sections below note where they were re-checked.

## How it was tested

The game was launched normally through Steam with the mod under:

```
C:\Program Files (x86)\Steam\steamapps\common\FarFarWest\FarFarWest\Binaries\Win64\ue4ss\Mods\OutlawMenu
```

For the speed measurements, a local-only test helper was used (excluded from the release ZIPs). It exposed a command file for logs and for restoring Souls to 9,999,999 (a value the preset-only UI cannot produce). Real input was sent with the game window focused in the earlier rounds: system mouse clicks on the preset buttons, Close button, and the **Noclip key** rebind button; real **F8**, **N**, **H** and **R** key presses; and real held **W** and **R** keys. For the final 5× speed change the user was active on the PC and Windows denied foreground access, so the new default and boost scaling were verified through in-game dev commands and the forced-boost hook; the R-key handling and straight-ahead flight code are unchanged. The Noclip camera transition was measured with the same local-only helper's 30 ms in-game trace (`camwatch`), which records the player camera manager FOV, the active pawn's CineCamera FOV/focal length, the view target and the post-process blend weight before, during and after toggling. The release ZIPs contain no helper, command file, or debug logging.

## Results (final build)

| Area | Result |
| --- | --- |
| Mod load | **Pass** — log: `Outlaw Menu v0.1.0 loaded`, `menu key bound: Insert`, `menu key bound: F8`, `mouse click routing bound`, and `Gold/Souls presets plus noclip (5x default speed, hold R to boost) are ready.` |
| Menu rendering | **Pass** — new layout shows only the current Gold/Souls values and four preset buttons per currency (8 total); no text fields and no Set buttons. Right pane: Noclip toggle and controls text. |
| Gold presets (real clicks) | **Pass** — clicking **10K** set Gold to **10,000** (menu + HUD, `Gold set to 10,000. Saved.`); clicking **999M** set it to **999,999,999** (menu + HUD, `Gold set to 999,999,999. Saved.`). |
| Souls presets (real clicks) | **Pass** — clicking **100K** set Souls to **100,000** (menu + HUD, `Souls set to 100,000. Saved.`). |
| Souls restore | **Pass** — restored to **9,999,999** through the development hook `presetSouls:9999999`; message `Souls set to 9,999,999. Saved.` |
| Originals restored | **Pass** — final read `gold=999999999 souls=9999999`; HUD and menu match. |
| HUD refresh | **Pass** — top HUD updated to GOLD 10,000 / SOULS 100,000 and back to the restored values (captured in `screenshots/menu-hud-sync.jpg`). |
| Saving | **Pass** — every preset click logs `Saved.`; the game's `F_ForceSave` call and `SG_PlayerProgress.playerProgress` read-back were verified in earlier runs of the same unchanged Economy code. |
| Normal speed measurement | **Pass** — `CharacterMovement.MaxWalkSpeed = 605.0`; `GetMaxSpeed() = 605.0` on the lobby character (`BP_Player_Lobby_C`). |
| Noclip default speed | **Pass** — logs: `normal walk speed=605.0; default flight speed=3025.0 (5.0x)` and `freecam active; MoveSpeed 600.0 -> 3025.0 (5.0x normal 605.0)`; read-back `MoveSpeed=3025.0`. |
| Speed boost | **Pass (forced hook at 5×)** — `Boost (R) ON: 3025.00 -> 6050.00`, read-back `6050.0`; `Boost (R) OFF: restored 3025.00`, read-back `3025.0`. The physical R-key hold (1815 → 3630 → 1815) was verified in the prior 3× round; the key-handling code is unchanged. |
| R key is not a movement key | **Pass (prior round, unchanged code)** — holding physical R alone with no movement key left the camera at exactly the same position `(-89.51, 13275.59, 424.69)`; only `MoveSpeed` changed. |
| Noclip hotkey default (N) | **Pass** — with the menu closed, a physical **N** press turned Noclip on (HUD hidden, clear freecam) and a second N press turned it off (character/HUD returned). Log shows `action toggleNoclip` for each press; no menu or console appeared. |
| Hotkey rebind in menu | **Pass** — clicked **Noclip key: N (click to change)** with the mouse; button changed to **Press a key... (click to cancel)**; pressing physical **H** changed it to **Noclip key: H (click to change)** with message `Noclip key set to H. Saved.` Config file then contained `noclipKey=H`. |
| Old key disabled after rebind | **Pass** — with the menu closed, N did nothing and H toggled Noclip on/off. |
| Hotkey persists across restart | **Pass** — after exiting and relaunching the game, the log showed `noclip hotkey: H (from config.txt)`; H toggled Noclip after the restart. |
| Rebind back to N | **Pass** — clicking the Noclip key button and pressing N set the label back to `Noclip key: N (click to change)`, saved `noclipKey=N`, and N toggled Noclip with the menu closed. |
| F9/F10 conflict caught | **Pass (note)** — F9 was the first default tried, but pressing it also opened the UE4SS developer console: the bundled `ConsoleEnabler` mod logs `ConsoleKey[3]: F9` and `ConsoleKey[4]: F10`. The default was changed to **N**, and F9–F12 are excluded from the rebind choices. |
| Boost direction (W vs W+R) | **Pass (prior round, 3× default, unchanged code)** — see measurements below: R+W covered 2.04× the W-only distance with the same straight-ahead direction and no downward component. |
| Noclip exit | **Pass** — earlier run of the same exit code: after W flight the character/HUD appeared at the freecam's new spot; re-entering logged the next spawn at X = 442.5 versus −89.5 initially. |
| Noclip camera / toggle state | **Pass** — CineCamera post-process disabled on each spawn (sharp view); NOCLIP button flips ON/OFF immediately; quick off/on works. |
| Noclip camera FOV (no toggle zoom) | **Pass** — entry's first active trace sample was 110° (before the fix the freecam started at ~40.3° and eased to 90°); after exit the first 30 ms sample was 105.73°, then ~110.27° briefly and 110.00° steady (before the fix, 89.48° → 110° over ~1.4 s). |
| Menu keys/clicks | **Pass** — physical F8 opened/closed the menu; real mouse clicks on presets and Noclip were routed by the native left-mouse binding; Close click verified on the shipped build. |
| Clean release check | **Pass** — release installed with no helper; both archives verified against source; game launched with the logs below and no errors. |

### Noclip speed / direction measurements

**5× build (this round, verified via in-game commands/hooks because the game was not foreground):**

- Normal walk speed **605.0** → default flight speed **3025.0** (5.0×); log `freecam active; MoveSpeed 600.0 -> 3025.0 (5.0x normal 605.0)`; read-back `MoveSpeed=3025.0`.
- Forced-boost hook: `Boost (R) ON: 3025.00 -> 6050.00`, read-back `MoveSpeed=6050.0`; release `Boost (R) OFF: restored 3025.00`, read-back `3025.0` (2× the 5× default).
- Noclip still entered with the same spawn offset and camera fix; exit restored the character/HUD; final read `gold=999999999 souls=9999999`.

**Direction measurements (prior real-input round, default was then 3×; the movement/boost direction code is unchanged):**

- Setup: freecam at `pitch=0.01`, `yaw=0.00`, `MoveSpeed=1815.0`.
- R held alone (~1 s): `Boost (R) ON: 1815.00 -> 3630.00`, release restored 1815.00; camera position before and after was identical `(-89.51, 13275.59, 424.69)`.
- W only, held 0.7 s: `(-89.51, 13275.59, 424.69)` → `(1217.25, 13275.59, 424.87)`; ΔX = **1306.76**, ΔZ = **+0.18**.
- W + R held 0.7 s: `(1217.25, 13275.59, 424.87)` → `(3879.19, 13275.59, 425.22)`; ΔX = **2661.94**, ΔZ = **+0.35**.
- Distance ratio vs W-only: **2.04×**; same yaw/pitch and same tiny Z change — straight ahead, no downward angle.

Within the speed change, this revision only changes the scalar multiplier from 3.0 to 5.0; a fresh physical W/W+R position capture was not run in the 5× session because Windows denied foreground while the user was active. The 5× default and 2× boost scaling were confirmed by the logs above.

### Noclip camera transition (toggle zoom fix)

The player camera's normal FOV in the tested saloon was **110.00°**. A 30 ms `camwatch` trace recorded the camera manager FOV, the active pawn's CineCamera `FieldOfView`/`CurrentFocalLength`, the view target, and the freecam's post-process blend.

**Before the fix**

- Entry: the first active freecam sample was **40.30°** (`CurrentFocalLength 32.38`) and climbed to the freecam's 90° target over ~2.6 s. The camera manager followed the freecam camera exactly, so entry was a visible zoom-in.
- Exit: the player camera (`BP_Player_C`, `CineCamera`) was **89.48°** at the first sample and eased to **110°** over ~1.4 s. `PendingViewTarget` was nil throughout and the freecam's location/rotation did not change, so this was the game's own FOV/focal-length transition, not a view-target position blend.

**Fix**

- On enable the mod reads `PlayerCameraManager:GetFOVAngle()` (and the player camera's `CurrentFocalLength`) and configures the spawned freecam CineCamera to that FOV immediately, before it can render a 90° frame. The freecam's post-process is also disabled, as before.
- On disable the mod starts a 3 s exit guard before calling `F_RemoveFreecam_Server`. It applies the saved FOV/focal length immediately after the call if returning control has already completed, then re-applies it every 5 ms while the game's transition runs. The guard timer is cancelled at the end and does not touch the camera afterward.

**After the fix**

- Entry first active sample: `pcmFov=109.99998`, freecam `CineCamera.FieldOfView=109.99999`, `CurrentFocalLength=8.31847`, `ppBlend=0.0` — no 40°→90° ease.
- Exit trace: first 30 ms sample **105.73°** (`CurrentFocalLength 8.99562`), next sample **110.27°** (`8.27733`), then ~110.27° for about 0.28 s and **110.00°** from the 3.60 s trace mark. The previous 89.48°→110° gradual ease is gone; the guard log recorded `exit camera held at player FOV 110.00 across the game transition (20 corrections)`. The residual is at most 4.3° for one 30 ms sample, then within 0.3° of the normal FOV until it settles exactly at 110°.

### Why the boost key moved from Shift to R

The user reported that holding Shift while flying forward in Noclip sent the camera diagonally downward ("super fast ... downward angle"). The mod's old boost multiplied the freecam's `MoveSpeed` while Shift was held, but the game's own freecam also reads Shift as its descend control. So Shift was doing two things at once: the game descended, and the mod made that descent faster.

Freecam inspection (`BP_Freecam_C`):

- Properties: `CineCamera`, `DefaultSceneRoot`, `FOV`, `MoveSpeed`, `SceneFocus`, `Sphere`, `UberGraphFrame`, `curve_MouseSensi`, `deltaTick`, `motionVector`.
- Functions: Enhanced Input handlers for `IA_Aim`, `IA_ScrollDown/Up`, `IA_Shoot`, `IA_SpellA/B/C` and `IA_WepA/B`, plus `ReceiveTick`, `ReceiveBeginPlay`, `ReceivePossessed`, `F_Possess_Client`. There is no Shift/sprint input action in the class; forward/descend keys are read inside its tick.

The mod now uses **R** for the boost and does not reference Shift at all, so the game's own descend behaviour is not amplified or triggered by the mod. R was verified free in the freecam: holding R alone did not move the camera, and W+R flew straight ahead at 2× speed.

Automation note: the CUA tool could not inject a held `LeftShift` (only a generic `Shift`/`shift` key; a key-probe showed `IsInputKeyDown` false for `LeftShift`, `RightShift` and `Shift`, while physical `W` read true). The game's own Shift descend behaviour was therefore not re-driven automatically; the change removes the mod's contribution to the problem, which is what caused the super-fast downward flight.

## Click routing (0.4.0.2 fix, still in use)

The FFWTools overlay this mod is based on routed clicks by hooking the Blueprint function `UI_Template_Button_C:F_ChildClick` with `RegisterHook`. On this game/UE4SS combination that does not work:

- `RegisterHook` on **native** UFUNCTIONs (for example `/Script/UMG.Button:IsPressed`) fired correctly.
- `RegisterHook` on **Blueprint** UFUNCTIONs (`F_ChildClick`, `F_ClickButton`, `F_HandleMouseType`, `BP_Manager_Menu_C:ReceiveTick`) registered as "script hooks" but never fired, even for direct calls and for the game's own tick.

The mod therefore routes its own clicks:

1. `RegisterKeyBind(Key.LEFT_MOUSE_BUTTON, ...)` — a native UE4SS key binding — supplies the click event.
2. The layout records each button's absolute viewport rectangle.
3. On click, the mod reads `WidgetLayoutLibrary:GetMousePositionOnViewport(controller)`, scales by the viewport DPI (`1.333` on the test display), hit-tests the rectangles, and runs that button's action.
4. The legacy script-hook path in MousePanel is disabled, so a click can never be handled twice.

This mechanism is unchanged from the previous round and was re-confirmed with real clicks on the preset and Noclip buttons.

## Noclip hotkey

- A direct hotkey toggles Noclip without opening the menu; the default is **N** (no config file needed out of the box).
- The menu's **Noclip key** button starts capture mode (`Press a key... (click to cancel)`). The next supported key press becomes the hotkey; clicking anywhere else cancels.
- Supported keys: letters A–Z except **W, A, S, D** (flight) and **R** (boost); **F1–F7**; Delete, Home, End, Page Up, Page Down.
- Excluded keys: **F8/Insert** (menu), **F9/F10** (UE4SS developer console, as logged by ConsoleEnabler), **F11/F12** (fullscreen/screenshot keys), and the flight/boost keys.
- The binding is saved to `ue4ss\Mods\OutlawMenu\config.txt` as `noclipKey=<id>` (for example `noclipKey=H`) and loaded on startup. Missing file or an unsupported id falls back to **N**. Deleting the file restores default **N**.
- The capture and rebind were driven with real clicks/key presses, and the binding was verified after a game restart. A config file is only created when a key is changed; the release ZIPs ship without one.

## Currency details

Gold and Souls are the same runtime inventory rows the game uses:

- inventory array: `runtimeInventory_225_2397F74E446B3491AB63C28E8D13ACEC`
- row name field: `name_2_76A6ED884C1808D1663DD8B1AC4A7534`
- row amount field: `amount_5_BCEA82214D7F817FDA90DF805AF0C332`
- rows found: **117** in the tested save
- target rows: `moneyGold` (Gold) and `moneySoul` (Souls)
- menu presets for each: **10K = 10,000**, **100K = 100,000**, **1M = 1,000,000**, **999M = 999,999,999**
- the menu shows the current amounts read from the game; it has no typing fields and no custom value entry

The top-right HUD is `UI_Equipment_PlayerStats_C` inside `UI_PlayerLobby_C` in this saloon session. After a preset is applied, the mod calls the widget's `F_UpdateGold` / `F_UpdateSouls` and updates its TextBlocks directly if needed. A fallback searches transient `UI_Equipment_PlayerStats_C` instances for mission/other HUD layouts; it was added for robustness and was not exercised in a mission.

## Noclip details

- Current 0.4.0.2 `F_SpawnFreecam_Server` and `F_RemoveFreecam_Server` each take two parameters: `Spawn Transform Location` and `Spawn Transform Rotation`.
- Spawn transform comes from `PlayerCameraManager:GetCameraLocation()/GetCameraRotation()` with a **100 cm horizontal forward offset** to clear the player mesh.
- The spawned CineCamera defaults: `FieldOfView ~90`, `CurrentAperture 0.5`, `CurrentFocusDistance ~20.4`, `PostProcessBlendWeight 1.0`, DOF f-stop 4 — blurred. Setting `PostProcessBlendWeight = 0.0` gives the clear view.
- **Entry FOV / no zoom:** the freecam's FOV and focal length are set to the active player camera's values immediately on spawn (110° in the tested saloon), instead of the freecam's 90° default. See the camera transition section above for the trace.
- **Exit FOV / no zoom:** the normal FOV and focal length are captured on enable and held for 3 s after removal while the game's transition runs; the mod stops touching the camera after that.
- **Default speed:** on enable, the mod reads `CharacterMovement.MaxWalkSpeed` from the player pawn (605.0 in the lobby) and sets the freecam's `MoveSpeed` to `normal × 5.0` = **3025.0** (fallback: 5× the freecam's default 600 = 3000 if unmeasured). The freecam logs `MoveSpeed 600.0 -> 3025.0 (5.0x normal 605.0)`.
- **Boost:** hold **R** to apply `MoveSpeed × 2.0` (3025 → 6050) and restore on release. If the game's scroll wheel changes speed while boosting, the new value becomes the boost base. R was verified not to be a freecam movement key.
- **Shift:** the mod no longer reads Shift. Shift remains the game's own freecam descend control, which is why holding Shift while flying forward points the flight downward as the game intends.
- **Active state:** active only while the controller actually possesses the freecam (`BP_Freecam_C`); the button updates immediately on exit and Noclip can be switched straight back on. The possessed freecam is also preferred for the camera fix, so a quick off/on toggle still clears the new camera's blur.
- **Exit:** the character is placed at the freecam's current position and facing, so you stay where you flew. Exiting while the camera is inside geometry or outside the map leaves the character there; fly to a safe spot before turning Noclip off.

## Screenshots

- `screenshots/menu-hud-sync.jpg` — preset-only menu on the 5× build with the **Noclip key: N** button; Gold was set to 10,000 with the 10K preset (via the dev command in this quick capture) and the top HUD matches (Souls shown at their original 9,999,999).
- `screenshots/menu-noclip-on.jpg` — menu with NOCLIP: ON and the Noclip key button, over a sharp freecam view.
- `screenshots/noclip-freecam.jpg` — freecam view with the menu closed; HUD hidden, view clear.

## Not tested

- Entering a mission map or playing through a mission (mission-layout HUD fallback unexercised).
- Multiple players, multiplayer clients or dedicated servers. The mod is intended for offline play or your own hosted session.
- A game restart followed by reloading currency from disk to re-confirm persistence; the hotkey config persistence across a restart was verified, and in-session save messages/save-object read-back were verified for currency.
- Physical Insert key.
- Physical LeftShift hold (automation could not inject it; see the Shift note above).
- Compatibility with other currency/movement mods or trainers loaded alongside Outlaw Menu.
- Noclip camera FOV behavior in mission maps or with other player FOV settings; only the saloon's 110° base FOV was measured. The mod captures the FOV and focal length at runtime rather than hard-coding 110°.

## Restore state

Gold and Souls were changed during testing and restored. The final in-game read before stopping the test session:

```text
gold=999999999 souls=9999999
```
