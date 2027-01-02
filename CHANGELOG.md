# Outlaw Menu changelog

## 0.5.33 — 2027-01-01

New combat tools, a Jetpack spawn button, a smoother Noclip camera and a real co-op PLAYERS fix. Published 2027-01-01 to GitHub (`v0.5.33`) and Nexus Mods page 153. 31 scripts, 14 tabs, no button IDs/actions removed.

### New: SPAWN JETPACK button (MOVEMENT → next to JETPACK DELUXE)

- Added at the user's request: a **SPAWN JETPACK** button (`jetpack-spawn`, action `jetpackSpawn`) sits right beside the JETPACK DELUXE toggle in the MOVEMENT tab. `Jetpack.spawn()` locates the game's Jetpack item blueprint (`/Game/Items/BP_Item_Jetpack.BP_Item_Jetpack_C`, already loaded by the game in the lobby and missions) and calls the game's own item spawner `AC_PlayerItems.F_SpawnItem(Class, Owner, true, false, 0)` on the local pawn. The Jetpack is spawned and equipped straight into the player's hands (the game's own item flow; it then shows in the player's hands and Jetpack Deluxe can detect it: `equipped jetpack detected: itemJetpack`). 0.8 s cooldown; if a Jetpack is already in your hands the click returns `Jetpack is already in your hands.` instead of spawning duplicates. Hidden 150 ms/50 ms Unlimited Jump re-apply logs when no local player is ready were silenced (no boot log spam when saved ON).
- Live verified via DevTest bridge only (no real input): offline lobby spawn → `spawn requested via AC_PlayerItems.F_SpawnItem (equipped=itemJetpack)`, jetpack visible in hands, toggle detected it; second click refused with footer message and only 1 `BP_Item_Jetpack_C` actor; Woodlands mission spawn worked too (`matched=1 liveActors=2964`); screenshots `%TEMP%\ff-v0533-jetpack-spawn.png` / `ff-v0533-jetpack-spawn2.png`. Not tested with real flight key input this session.

### New: Explosive Bullets (COMBAT → `EXPLOSIVE BULLETS: OFF / SMALL / NUKE`)

- Shoots the same explosions as the Exploding Hat on every gunshot. `ExplodingHat.lua` reads the local PlayerState `playerRuntimeStats` weapon slots (`datasWepA_24_*` / `datasWepB_25_*` → `S_ItemDatas.currentMagazineAmmos` + item signature): when the magazine decreases and the weapon did not change, a shot is detected (0.35 s cooldown).
- Blast point: new `Teleport.lookHit(6000)` camera LineTrace (the surface you are aiming at), with an 800 cm forward fallback if the trace misses; the hit/fallback is logged once per mode change.
- **SMALL** runs the same 18-explosion `F_Explosion_Server` ripple as Exploding Hat (`explosionFire1_noPuddles`) around the impact; **NUKE** spawns `BP_Nuke_C` at the impact via `GameplayStatics`.
- Cycles OFF → SMALL → NUKE like Exploding Hat. Saved in mod profiles / `config.txt` as `explodingHat.bulletMode`; RESET ALL MOD OPTIONS turns it OFF first. `ExplodingHat.resetAll`/tick handle the bullet mode even when the hat mode is OFF.
- Live (dev, Woodlands mission): SMALL shot (mag 10→9) → `Explosive Bullets SMALL BLAST: shot blast at look trace`, `SMALL blast x18 at 6181 -30358 1548`; NUKE shot (mag 9→8) → `Explosive Bullets NUKE: shot blast at look trace`, `NUKE x1 at 6178 -30392 1666`; OFF clean; 0 errors/dumps, 75 FPS.

### New: Unlimited Jump (COMBAT toggle `unlimitedJump`)

- While ON, the 33 ms cheat fast tick refills the pawn's numeric `jumpsLeft` counter to 9 so pressing Jump while already airborne jumps again. Toggle availability requires the `jumpsLeft` field; OFF stops refilling. Saved as `cheats.toggles.unlimitedJump`.
- Live (dev lobby): ON refilled `jumpsLeft` to 9; mid-air Space presses raised Z 342.7 → 437.2 → 546.2 with `jumpsLeft` staying 9; OFF returned to normal single jumps.

### Fixed: Noclip enter/exit camera pop/zoom (`Noclip.lua`)

- The freecam pawn now spawns at the exact camera location — the old `+100 cm` forward offset produced a visible forward pop and zoom on entry.
- The local character is hidden while the free camera is active (`SetActorHiddenInGame(true)`, restored on exit/world change/reset) so the player model does not flicker in view.
- `applyFreecamCamera` copies the player camera's `PostProcessSettings` and `PostProcessBlendWeight` from the hidden pawn's `CineCamera` onto the freecam CineCamera (fallback `PPW=0`), with an 80 ms guard for 1.8 s after entry re-applying FOV/focal/post-process.
- Live probe (Woodlands mission): FOV 109.99, focal 8.318, PPW 1.0 constant across enter and exit; entry frames show the same geometry/zoom as the gun camera; hidden original pawn restored on exit. The game's own brief exit blur frames + weapon draw animation still play (engine-driven).

### Fixed: PLAYERS tab friend actions in co-op (`Players.lua`, `Util.lua`)

- **Root cause found live in a real public co-op session (guest):** after a player dies/respawns, the level can keep the old `BP_Player_C` actor at `(0, 0, 0)` while its `localPlayerState` still points at the same PlayerState. `pawnMap()` kept that stale actor for the friend, `locationOf` rejects the origin, and every position-based action failed with *"Could not read <name>'s position."* or targeted the wrong actor (reproduced live: `playeract:gift` failed while the host's old pawn sat at 0,0,0; `players` showed `dist=?`).
- **Fix:** `pawnMap()` / `buildSnapshot()` now resolve each PlayerState's own pawn via `PlayerState:GetPawn()` (`PawnPrivate`/`Pawn` fallback) and rank scan candidates by readable location (+100), live/lobby over ghost (+20/+5) and owned (+40); the best candidate wins. Fresh probes showed `PS#1/PS#2 pawnOk=true pawn=BP_Player_C_...` for both players.
- **UE4SS userdata comparison crash fixed (`Util.unwrap`):** comparing two different UE4SS userdata values with Lua `==`/`~=` invokes a native `__eq` that crashed UE4SS inside dev probes (dumps `crash_2027_01_01_22_42_24`, `22_44_49`, `22_51_21` from the `playerarrayprobe` helper). `Util.unwrap` now uses `rawequal(inner, value)`/`rawequal` in both branches; the old v0.5.32 `U.unwrap` had the same `inner ~= value` pattern on `RemoteUnrealParam:get()` results.
- Live co-op evidence (2027-01-01 22:57–23:05 local): guest in a public Desert mission — PLAYERS listed the host with name/health/distance; real mouse click **HEAL TO FULL** sent `F_HealPlayer_Server +10` and the host's Health went 84 → 100 in the panel (also heal 40 → 100 via DevTest); `Teleport to Player` moved the local player next to the host (`teleport to OnlyDota2 ok`); `Drop Gold` spawned 3 pickups; `Spin 180` and `Freeze` sent their RPCs. In a public Saloon lobby `Gift Pack` (Gold 2, Souls 2, Uranium 2), `Spin` and `Freeze` all succeeded. Also verified the same menu/actions in an earlier public Desert mission session.
- Note: the host marker (`[HOST]`) relies on a PlayerState field that is not replicated to guests; role text for the local player is correct (`GUEST (client)` / `HOST (server)`).

### UI

- COMBAT tab now shows **15 toggles / 8 rows** (`Exploding Bullets` and `Unlimited Jump` added after Exploding Hat); ACTIONS header/buttons/note moved down 42 px. Note text mentions Explosive Bullets and Unlimited Jump. Verified by real clicks at 2560×1440: `Explosive Bullets` cycled OFF → SMALL → NUKE, `Unlimited Jump` toggled ON, footer message shown; `modsave` wrote `cheats.toggles.unlimitedJump=1`, `explodingHat.bulletMode=nuke` (top-level + profile.1).

### Docs / tools

- DevTest: fixed `uiwidgets` (forward-declared `classMembers`/`probeValueText`); still dev-only/not shipped.
- Updated README, REFERENCE (workspace + GitHub copy), CHANGELOG, TEST-EVIDENCE, website, AGENTS docs, HANDOFF, Nexus description/checklist (local; Nexus/GitHub not edited until publication is approved).

## 0.5.32 — 2027-01-01

Stress-hardening pass after user-requested "try to crash it" input/spam testing, plus **Mod Profiles**, **character skins / mount skins / titles unlocking**, and a clearer **Max Upgrade Points** feature. Published to GitHub (`v0.5.32`) and Nexus Mods page 153.

### Crash fixes found by stress testing

- **`Util.unwrap` / `U.text` (`Util.lua`, `Aimbot.lua`, `ExplodingHat.lua`, `CanvasView.lua`)** — `U.unwrap` called `value:get()` on every userdata; on UE4SS `AActor`/`UObject`/`UScriptStruct` userdata that raises a caught metamethod error (`attempt to call a TrivialObject value (method 'get')` / `handle_unreal_property_value: Was unable to retrieve property 'Get' ... S_ItemDatas`). Thousands of caught errors built Lua tracebacks until UE4SS crashed (`UE4SS.dll+0xC77C38` / `+0xC781E9`, dump `crash_2027_01_01_21_12_20`). `U.unwrap` now only unwraps plain-table wrappers and `LocalUnrealParam` / `RemoteUnrealParam` userdata (inventory rows/hook params), never objects/structs. `U.text`/new `U.safeString` only call `ToString()` on `FNameUserdata` / `FText` / `FString` wrappers or tables with a real `ToString` function.
- **Widget host reuse (`CanvasView.lua`)** — a normal close now only hides the menu host in place instead of detaching it from the viewport (detach still happens on world/controller change/abandon). Detaching let the engine GC the widget tree while Lua still held widget/class wrappers; rebuilding then called `StaticConstructObject` on stale objects.
- **Deferred input callbacks (`main.lua`)** — `RegisterKeyBind` callbacks (Insert/F8, F2, left mouse, N/J/H/letter hotkeys) now only record an intent (`pendingMenuToggle`, `pendingClick`, `queueInput`); the 33 ms menu loop performs the toggle, click hit-test, hotkey and Weapon Shop work as a top-level callback instead of calling `ExecuteInGameThread` (which re-entered Lua from C++ inside a keybind callback). This fixes the reproducible F8 toggle-storm crash (`UE4SS.dll+0xC77550` in `StaticConstructObject`, dumps `crash_2027_01_01_21_39_21` / `21_40_39` / `21_41_47`) and the early warning errors `UFunction expected 1 parameters, received 2` / `[Lua::Registry::get_function_ref] Ref was not function`. The 0.20 s toggle guard still applies; clicks still debounce at 0.20 s.

### New: Mod Profiles (SETTINGS → MOD PROFILES)

- Named profiles (up to 12) stored in `config.txt` (`profileVersion=2`, `profile.count`, `profile.active`, `profile.default`, `profile.<i>.name` + `profile.<i>.settings.<section>...`). Top-level hotkey lines and legacy top-level module sections are still written (mirror of current live settings) so v0.5.31 can read the file.
- Panel: `<` / `>` profile selector, **editable name box** (click to focus, type, Enter not required), **SAVE CURRENT**, **LOAD**, **NEW** (from current settings), **RENAME**, **DELETE** (keeps at least one), **SET AS STARTUP DEFAULT** toggle. Status line shows index/count, ACTIVE, STARTS AT LAUNCH.
- Startup loads the startup-default profile if set, otherwise the last active profile; a v0.5.31 `profileVersion=1` config migrates automatically to a profile named "Default" marked as startup default.
- Each profile stores every module section (16 modules incl. cosmetics flags) plus Noclip speed and the three hotkeys; loading applies settings live and re-registers hotkeys; hotkey/speed changes still auto-save into the active profile; CLEAR ALL HOTKEYS clears hotkeys in every profile.
- While the name box has keyboard focus, mod hotkey letters are suppressed so typing does not trigger Noclip/Teleport/Combat keys; clicking outside the box returns keyboard focus to the menu host.

### New: CHARACTER → CHARACTER SKINS, MOUNTS & TITLES

- **UNLOCK ALL SKINS** — `DT_PlayerSkins` (37 rows): `isEnabled`, `canBeBought`, `canBeBoughtWithGold`, `isRevealedInShopWhenLocked` = true, `goldPrice` = 0, `requiredChallenge` = None; originals saved per row/field and restored on OFF (live: 53 edits, 222 fields restored).
- **UNLOCK ALL MOUNT SKINS** — `DT_MountSkins` (7 rows): `canBeBoughtWithGold` = true, `goldPrice` = 0, challenge cleared (live: 7 edits, 21 restored).
- **FREE TITLES** — existing 40-row `DT_PlayerTitles` unlock, now also reachable here (live: 160 restored).
- `<` / `>` browsing for each list shows `index/count name` from the game's DataTable display names (e.g. `3/37 Anvil`, `2/7 Rodulph`, `2/40 Bottomless Pit`); catalogs load lazily and are cached.
- All three flags save in the `dataTweaks` profile section (`freeTitles`, `unrestrictedJokers`, `unlockSkins`, `unlockMounts`) and re-apply on restart/profile load; RESET ALL MOD OPTIONS turns them off and restores originals.
- CHARACTER tab layout reflowed: CAMERA & PLAYER (left), APPEARANCE & EFFECTS (right), new cosmetics panel (full width), compact SPEEDOMETER HUD panel below.
- SETTINGS right column reflowed for the MOD PROFILES panel; CLIENT-SIDE / CLEAR ALL HOTKEYS / RESET / DEBUG CAPTURE kept below it.

### Changed: MAX UPGRADE POINTS (was "Stats Cap +60")

- The existing `stats60` toggle (same id/action so saved profiles keep working) is now labeled **MAX UPGRADE POINTS** and described clearly: while ON it patches the saloon weapon/character upgrade screen (`UI_Equipment_Item_C`) so the upgrade point budget is uncapped (`-1`) and every upgrade node can be purchased; OFF restores the spent/max label. Our own implementation of an upgrade-point unlock; no extra data-table edits.
- PROGRESS tab still shows Stat Points / Joker Slots as unavailable honestly on this build.

### Docs

- Nexus description rewritten (shorter, user-first: what it is, 3-step install, hotkeys, tab overview, Mod Profiles, tips, troubleshooting). Feature/author credit list removed per user request; only the MIT license + source line remains.
- Version `0.5.32` (`enabled.txt` = `OutlawMenu v0.5.32`), 31 scripts, 14 tabs, no existing button IDs/actions removed.

## 0.5.31 — 2027-01-01

Freeze, stutter and resource-edit stability pass after a Nexus user report (Pear2Rahna, 2027-01-01): *"Game would randomly freeze after installation and after changing the value in resources"*. A four-part code audit plus live profiling found constant background work, a heavy periodic diagnostics snapshot, a full menu rebuild twice a second while open, per-line journal file open/close writes, a blocking `cmd.exe` crash-dump listing during load, and a resource-edit click path that synchronously ran a game save + two HUD widget-tree walks/update passes + a menu rebuild on the game thread. Published to GitHub (`v0.5.31`) and Nexus Mods page 153.

### Fixed / hardened

- **Consolidated background schedulers (`main.lua`)** — 18 independent `LoopInGameThreadWithDelay` chains replaced by one loop per cadence (33 / 50 / 100 / 150 / 200 / 300 / 500 / 1000 ms; every task keeps its period and pcall/reportError isolation). Fewer UE4SS timer callbacks and no per-tick timer closures.
- **Per-frame loop idle path** — `updateCombatNoclip` no longer allocates a closure per frame; it calls `Noclip.updateCombat`, `Players.attachTick`, `Jetpack.update` and `AutoBhop.update` only when each feature is active (`Jetpack.isEnabled()` / `AutoBhop.isEnabled()` added), so an idle frame only samples FPS.
- **Diagnostics made cheap (`Diagnostics.lua`)** — snapshot interval 5 s → 10 s; per-tick wrapper labels are precomputed (no string allocation per call); new `Frame hitches (>=50 ms): N [recent]` line in `diagnostics-last.txt`; `diagreset` clears it. Module states benefit from the new state caches.
- **State caches** — `PlayerProgress.state`, `Players.state`, `World.state` cache for 1.25 s (invalidated by every menu action, menu open and world change); `World.resolveAtmosphere` remembers a failed atmosphere lookup for 8 s (no more per-render `FindAllOf('Actor')` on maps without an atmosphere actor); `Cheats.findLocalPlayerPawn` fallback caches misses for 0.5 s (title/loading no longer runs two `FindAllOf` scans every 150 ms); `SelfRevive` caches the `BP_GameState_C` lookup for 1 s; `Hud` caches the stats-widget lookup (validated, 1 s).
- **Menu redraw only when content changes (`main.lua`)** — `renderMenu` deep-compares the freshly built model with the last rendered model and skips the UMG render when nothing changed; any action/open forces a redraw. `openMenu` no longer triggers an extra game-HUD refresh.
- **Coalesced deferred profile save + single HUD refresh (`main.lua`, `PlayerProgress.lua`, `Economy.lua`, `Hud.lua`)** — resource / Progress / Gold / Souls edits with `{ deferSave = true }` write only the runtime inventory row and return immediately (`...; saving...`). After 0.30 s of quiet the profile pipeline calls the game's own non-blocking deferred save `BP_CanyonGameInstance_C.F_ForceSaveSmallDelay()` (falls back to synchronous `F_ForceSave` if missing/erroring), refreshes the HUD once via new `Hud.refreshAll(gold, souls)` (one widget lookup, one `F_RefreshInventoryCache`, one update pass), flips the footer to `...; saved.` and verifies the save-object inventory values at +0.9 s (forcing a synchronous save if they still differ). Rapid edits coalesce into one save request + one HUD refresh; `closeMenu` and world changes flush immediately. Failed actions no longer run `Hud.refresh`.
- **Click backlog guards (`main.lua`)** — `LEFT_MOUSE_BUTTON` sets `clickPending` before queueing and clears it when `handleMouseClick` runs (clicks arriving while one is queued are dropped); `scheduleAction` drops queued panel triggers while one is pending (1 s safety timeout).
- **Buffered journal (`Util.lua`)** — `U.log` writes through one persistent append handle instead of `io.open`/write/close per line; action/CRASH/ERROR/session/menu lines flush immediately, other lines flush from the 100 ms scheduler tick (`U.flushLog()`), with the old open/append/close path as fallback.
- **Startup unblocked (`main.lua`)** — the `crash_*.dmp` directory listing (`io.popen('dir ...')`, spawns `cmd.exe`) moved from mod load to the first scheduler tick; the journal and diagnostics rotation still happen at startup.
- **DataTweaks faster (`DataTweaks.lua`)** — `findProp` caches resolved row-struct field names per table operation; Unrestricted Jokers ON/OFF dropped from ~220 ms to ~17–19 ms (188 rows, 1,316 restored fields verified).
- **Unchanged:** 14 tabs, actions, button IDs, 31 scripts, all features and v0.5.30 crash/input fixes. `VERSION = '0.5.31'`; `OutlawMenu/enabled.txt` = `OutlawMenu v0.5.31`.

### Verified live (v0.5.31, 2027-01-01 14:13–14:30 local, 2560×1440, 75 FPS cap)

- **Idle, menu closed, Woodlands mission, 60 s:** FPS 75.0, avg 13.33 ms, max 16 ms, frame hitches 0, errors 0, slow ticks 0.
- **Menu open, mission, 30 s:** FPS 75.0, avg 13.33 ms, max 25 ms (open), hitches 0, errors 0, slow ticks 0; saloon `renderMenu` benchmark 10.67 ms → 3.00 ms (unchanged-model skip), `Diagnostics.text()` 9.00 ms → 2.50 ms, `PlayerProgress.state` 6.67 ms → 0.00 ms cached.
- **Resource edit pipeline:** single edit → `profile save requested (deferred): moneyTicket=101600` → `profile save confirmed`; 5-edit burst (2× XP Tickets +100, Fishcoins +100, Jingle Bells +100, Gold 100,800) → **one** request `moneyFishCoin=5800, moneyJingleBell=3811, moneyTicket=101800, moneygold=100800` → confirmed; 6 rapid panel triggers → one save `moneyTicket=102400`; edit + immediate menu close → `profile save requested (deferred, menu-close)` → confirmed; restart → values persisted (XP Tickets 103,400; Fishcoins 5,800; Jingle Bells 3,811; Gold 100,800; magic levels 99,000 from `maxAllMagic` batch save).
- **Real mouse click on RESOURCES → XP Tickets +1K (1326,707):** value 104,400 → 105,400, footer `XP Tickets: 104400 -> 105400; saved.`, top HUD refreshed to `105,400 XP TICKETS` / `10,300 SOULS` / `102,800 GOLD` / `3,811 JINGLE BELLS`; 10 rapid foreground clicks → 5 accepted (debounce) → one deferred save `moneyTicket=110400` → confirmed; F8 close → `menuUi=false lookIgnored=false moveIgnored=false`, mouse inactive; diagnostics FPS 75.7, avg 13.21 ms, max 31 ms, hitches 0, errors 0, slow ticks 0.
- **Mission edits:** Gold preset in mission → deferred save confirmed; RESOURCES XP Tickets in mission correctly refused (`Return to the saloon to edit permanent progress.`) with no HUD refresh/hitch.
- **Stress (3 mission rounds, 310 bridge commands + real F8/WASD/Space/clicks):** game alive, 0 failed commands, 0 new crash dumps, 0 ERROR lines; post-stress input clean (`menuUi=false`, `lookIgnored=false`, `moveIgnored=false`, `shopOpen=false`). Per-action profile: menu open/tabs 10–20 ms command / max frame 14–31 ms / 0 hitches; remaining one-off costs are feature toggles (`unrestrictedjokers` now 17–19 ms after the fix, `moreenemies` x2 ~80 ms, first-time `enemyIgnore` ON ~89 ms, first-time ESP/Jetpack hook installs ~200 ms once per session).
- **Sustained feature-ON profiles (More Enemies x2 16 s, Auto Grabber, Aimbot+ESP, No Friendly Fire, Self Revive, God Mode, Freeze AI, Enemies Ignore You, Speedometer, Jetpack, Auto Bhop, ADS FOV, Drop Loop, More Players 8, Weapon Shop):** max frame 14–21 ms, hitches 0, errors 0, slow ticks 0.
- **Not re-tested:** online friends co-op / second client; single-client solo/lobby only. Known limits from v0.5.30 remain.

## 0.5.30 — 2027-01-01

Crash-stability and input hardening after real UE4SS Lua VM crashes on v0.5.29 (`UE4SS.dll+0xc77550` / `luaH_getint` during long sessions) and the WeaponShop/native-UI cursor issue (visible cursor with dead mouse-look/shoot after closing native UI). Published to GitHub (`v0.5.30`) and Nexus Mods page 153 after final clean-install verification. No features, tabs, actions, button IDs or scripts count changed (31 scripts).

### Fixed / hardened

- **Fewer hotkey callbacks during normal gameplay (`main.lua`)** — only the currently bound hotkeys (default N / H / J) are registered at startup instead of all 22 letter keys, F1–F7, Delete/Home/End/PageUp/PageDown. The other candidate keys are registered lazily when the user starts a key capture, so ordinary gameplay key presses no longer enter Lua callbacks. Rebinding to any candidate key still works.
- **Left-mouse routing while the menu is closed (`main.lua`)** — the left-mouse key binding now returns immediately when the menu is hidden instead of queuing an `ExecuteInGameThread` closure for every gameplay click/gunshot. Menu clicks while open still route normally.
- **Idle Lua work trimmed** — `World.tick` returns immediately when weather/time are default and no rainbow/prop/pending work exists (previously it ran controller/world/property scans every 150 ms continuously); `Noclip.updateBoost` idle freecam probe reduced from 5/s to 2/s while inactive; `Speedometer` exposes `isEnabled()` and the main loop skips its tick/display allocation while disabled.
- **Ammo-refill RPC only when needed (`Cheats.lua`)** — `No Reload` and `Infinite Ammo` now call `F_RefillAllAmmo_OwningClient` only when readable weapon slots are actually below max (or fields are unavailable), instead of every 150 ms while already full. Numeric pinning in the fast tick is unchanged.
- **WeaponShop / native UI input restore (`WeaponShop.lua`, `Util.lua`, `main.lua`)** — `WeaponShop.lua` snapshots pre-shop `isMenuOpened`/`isAnySpecialMenuOpened`, restores them with `isUiMode`/cursor/look/focus state via `U.forceGameplayInput` on close, adopts an already-open shop, and runs a 1.5 s post-close watchdog; `main.lua` tracks native UI open→closed transitions every 0.5 s (including long native screens and world changes) and keeps an 8 s recovery window, skipping forced gameplay input while WeaponShop/other native UI/chat is genuinely open. Fixes F2 WeaponShop close leaving `isAnySpecialMenuOpened=true` / `isUiMode=true` / `lookIgnored=true` and cursor visible after closing our menu.
- **Crash root causes fixed** — removed every `ForEachUObject`/`FindAllOf('Object')`/`NotifyOnNewObject` use from shipped scripts (`MoreEnemies.lua` now scans C++-filtered `FindAllOf('Actor')` plus actor-class CDOs every 5 s; `ExplodingHat.lua` uses a bounded 0.5 s class scan; `CheatMenu.lua` modifier discovery no longer iterates all UObjects); capped/coalesced `NoFriendlyFire` protection (no delayed callback storm), `Noclip` combat-switch retries (24 × 150 ms) and exit-guard tick (33 ms), skipped re-pausing enemy ticks in `Cheats.lua`; removed `ExecuteWithDelay`/async callbacks from shipped code.
- **Lua callback/UMG hardening** — CanvasView pooled primitives/text/bars/inputs/scroll widgets validate and rebuild stale entries once; `MousePanel` button entries validate host/button/label/slot, recreate if invalid, and `show` skips/removes invalid hosts (fixes the SETTINGS-render `TrivialObject SetText` crash in Canyon); every external callback boundary (`RegisterKeyBind`, `RegisterHook` Aimbot/NoFriendlyFire/Jetpack/Cheats, delayed/frame loops, Noclip guard/retries) is plain-`pcall` guarded and logged through `reportError` without `debug.traceback`, so Lua errors cannot reach UE4SS's fragile `luaL_traceback`/`luaH_next` path; left-mouse debounce is consumed once in the key callback before queuing.
- **Verified key/action paths** — key capture rebind N→K→N + click-cancel, Jetpack LaunchCharacter hook + real jump, NoFriendlyFire hook register/ON/OFF, ExplodingHat SMALL/NUKE/OFF, MoreEnemies x10→x1, AutoGrab, Speedometer, save settings, Magic Bullet hit hooks + firing, ESP/aim assist toggles, More Players cap 4/6/8, real F8/WeaponShop/F2/menu click sequences, native pause overlay open/close recovery.
- **Unchanged:** v0.5.29 UI scaling/layout, installer UX, 31 scripts, all actions/toggles. `VERSION = '0.5.30'`; `OutlawMenu/enabled.txt` = `OutlawMenu v0.5.30`.

### Crash evidence (v0.5.29, 2027-01-01 06:29:18 local)

- `ue4ss\crash_2027_01_01_06_29_18.1406108.dmp` (38.4 MB): `EXCEPTION_ACCESS_VIOLATION` reading `0x2ba000279` at `UE4SS.dll+0xc77550` — the same Lua table-lookup site as the 2026-12-29 06:23 crash. `diagnostics-last.txt` (06:29:14, uptime 943 s) showed `Errors since start: 0`, `Slow module ticks (>=50 ms): 0`, Lua memory 3308 KB, FPS 75, no Lua errors; UE4SS.log ended at 06:29:16.154 with no ERROR/CRASH lines.
- Last logged user actions before the crash: COMBAT toggles `No Reload`/`No Recoil`/`Rapid Fire`/`Infinite Ammo`/`Infinite Dash` ON (06:27:51–58); Combat Noclip on/off (06:28:21–25); PLAYERS `freezeHold` ON/OFF for `chaosgod55` (06:28:33/35); WeaponShop opened/closed ×4 (06:28:52–06:29:00); Combat Noclip on/off twice (06:29:07–13); Teleport-to-Look ×4 (06:29:14–16); crash ~2 s later. Session had 4 players in `L_Lobby`.

### Crash evidence (v0.5.30 development, 2027-01-01)

- `crash_0653.dmp` + `crash_0705.dmp`: UE4SS crash in `ForEachUObject` UFunction-wrapper construction (`UE4SS+0x31bff0` → `push_object` → UFunction wrapper; `0x2c3b80` / `luaH_getint` at `0x2c...`; 0705 `BP_Manager_Fishes_C:OnFailed` wrapper) with `MoreEnemies` 2 s full-object rescans and ExplodingHat `NotifyOnNewObject` registered. Fixed by deleting those APIs from shipped code; MoreEnemies x10/x5 restore and ExplodingHat cycles re-verified.
- `crash_0736.dmp`: game-exe access violation at `FarFarWest-Win64-Shipping.exe+0x15a53d1` (`cmp eax,[rdx+0x38]`, rdx=0) during SETTINGS tab render in `L_Map_Canyon` after a native transition; stale pooled UMG widget passed to a UFunction. Fixed by CanvasView/MousePanel validity checks and one-time rebuild; exact seed-33 stress sequence re-run in Canyon and Woodlands without a dump.
- `crash_0800.dmp`: `UE4SS.dll+0xc77550` in `luaL_traceback → pushglobalfuncname → findfield → luaH_next` while tracing an uncaught callback error in Lobby; fixed by pcall-guarding every external callback boundary and removing `debug.traceback` handlers. Re-ran the saloon seed and 20+ additional rounds without a dump or `[Lua::call_function]` error.

### Verified live (v0.5.30 final, 2027-01-01 08:00–08:25 local)

- Booted v0.5.30 in saloon with real `J` teleport and `H` Combat Noclip on/off (logs show `action teleportLook`, `action toggleNoclipCombat`, frame-loop OFF stats); real key-capture rebind `N` → `K` then restore `K` → `N` (`noclip hotkey set to K` / `N`).
- `World` weather rain → reset and prop spawn → clear worked with the new idle early-out (captured/applied/settled and `spawn ok`/`clear ok=true` logged).
- Cheats toggles ON/OFF worked; `ammostate`/state checks clean.
- Real F8 open → mouse click COMBAT tab (966,323) → `action tab value=combat` → F8 close (`lookIgnored=false`, `menu closed`).
- Stress loop: 3 rounds of 4× WeaponShop toggle + 2× Combat Noclip toggle + 4× teleport-to-look with all five COMBAT toggles active; no crash, no crash dump, 0 errors, Lua memory 4.5 MB, FPS 75.
- Post-change stress (current code): Canyon seed 33 ×8 rounds, Canyon seed 46 ×8 rounds, Woodlands seed 33/44 ×8–10 rounds, Lobby seeds 22/23/45 ×8 rounds; all alive, `input_bad=[]`, no new crash dumps, no `ERROR`/`stack traceback`, with the 3-timeout harness abort added.
- Runtime limits: original v0.5.29 4-player lobby crash and true online friends co-op were not re-created (single client/LAN only; no second co-op account/client available); More Players cap cycling and PLAYERS tab with one local player were verified. The post-mission cheat map-board screen kept cursor/hover but did not activate buttons after the forced mission end; pause-menu clicks worked normally after overlay open/close. Full clean-install/launch evidence is in `TEST-EVIDENCE.md`.
- Clean install/launch: `install-outlaw-menu.ps1 -SourceDir release/build-full -SkipLaunch -NoPause` printed numbered steps 1 of 5–5 of 5, `Verified Outlaw Menu v0.5.30`, `SUCCESS! Outlaw Menu v0.5.30 is installed.` (backup `20270101-082719`); live folder = 31 scripts + `enabled.txt` v0.5.30 + `licenses`, diff vs `build-full` empty. Steam launch logged `session start v0.5.30`, `journal: crash detection active`, `[Diagnostics] installed: tracking 22 module tick(s)`, `Outlaw Menu v0.5.30 loaded`, toast shown 08:27:34 / hidden after 15 s; `diagnostics-last.txt` 0 errors, 0 slow ticks, FPS 75.0; clean F8 → real click COMBAT (966,323) → `action tab value=combat` → F8 close (`otherUi=true`, cursor kept for title native UI, `lookIgnored=false`), no crash dump.

## 0.5.29 — 2027-01-01

UI readability pass: larger text/controls and trimmed wording across all 14 tabs, plus a friendlier one-click installer and beginner-proof install instructions on GitHub and Nexus. No features, tabs, actions or button IDs changed; v0.5.28 behavior is unchanged.

### Changed

- **Global UI scaling (`main.lua`)** — the layout is built on a 980×740 base canvas and scaled uniformly by `min(1.35, (vpW-20)/980, (vpH-20)/740)` (floor 0.5). At 2560×1440 and 1920×1080 `uiScale = 1.35`: the menu becomes 1323×999, body text rises 13→17.5 px, section headers 15→20 px, the title 26→35 px and tabs 11→15 px. Hit boxes are scaled by the same factor and offset by the centered scene margins so real mouse clicks still match what is drawn.
- **Header/footer cleanup** — title `OUTLAW MENU` (26), subtitle shortened to `FAR FAR WEST 0.4.0.2`, Close button 100×34, tab labels 11; removed the footer hint line and kept only the compact message line.
- **Wording cleanup across all 14 tabs** — long implementation notes were replaced with short actionable captions in RESOURCES, PROGRESS, JOKERS, COMBAT, AIM & ESP, MOVEMENT, CHARACTER, WORLD, MISSION, PLAYERS, PROPS, TELEPORT, SETTINGS and ABOUT; duplicate MISSION feature notes, the SETTINGS footer tab list, repeated offline/online lines and verbose ABOUT paragraphs were removed. PLAYERS action buttons, team buttons and hints were raised from 10 to 11 base px.
- **Friendlier installer (`release/install-outlaw-menu.ps1`, `INSTALL-OUTLAW-MENU.bat`, `DIAGNOSE-OUTLAW-MENU.bat`)** — numbered steps **1 of 5 … 5 of 5**, package type shown up front (`WithUE4SS (Recommended)` vs `ModOnly`), package preflight before touching any game file, clearer success screen with next steps, failure messages with backup path + log location, and a single close prompt owned by the PowerShell script (the `.bat` launchers no longer add a second pause). `START-HERE.txt` is now shipped in both archives with the 3-step install card; `README-FIRST.txt`, `README-FIRST-local.txt`, README, GitHub Pages and the Nexus description lead with a 3-step "new to modding? use WithUE4SS" install guide (extract → run `INSTALL-OUTLAW-MENU.bat` → press F8/Insert), including SmartScreen guidance and no-Vortex warning.
- `VERSION = '0.5.29'`; `OutlawMenu/enabled.txt` = `OutlawMenu v0.5.29`; 31 mod scripts.

### Verified

- Live dev build at 2560×1440 (saloon): all 14 tabs rendered; COMBAT, SETTINGS, PLAYERS checked full size for readability/overlap and the remaining tabs checked in a 14-tab capture sheet (no clipped or overlapping labels found).
- Real mouse clicks on the scaled layout: COMBAT tab at (966, 323) → `action tab value=combat`; `Enemies Ignore You` at (1497, 576) → `action toggleCheat value=enemyIgnore` + `[Cheats] Enemies Ignore You ON`; F8 close logged `MousePanel hide done ... lookIgnored=false err=nil`, `menu input release (menu-close): ... lookIgnored false->false` and `menu closed`.
- `tools/check_lua.py OutlawMenu`: `Scripts\main.lua` OK (31 scripts); `tools/check_lua.py tools` and `py_compile tools/devctl.py` OK.
- Installer: PowerShell parse OK; broken-package preflight exited 1 with `The Outlaw Menu package looks incomplete` + `No game files were changed.`; batch launcher full install from the temp build kept `config.txt` and an unrelated `TestOtherMod` UE4SS mod, logged numbered steps + `Verified Outlaw Menu v0.5.29` + `SUCCESS!`, backup `Win64\OutlawMenu-Backups\20270101-061238`, exit 0; ModOnly install exit 0 (backup `20270101-061241`); `DIAGNOSE-OUTLAW-MENU.bat -NoPause` exited 0 with all `[OK]` checks and produced Desktop report + issue ZIP. Interactive double-click/UAC prompt not automated in this test (batch flow exercised with `-GameWin64 ... -SkipLaunch -NoPause`).
- Final clean install from the updated `INSTALL-OUTLAW-MENU.bat` (temp `build-full`, backup `Win64\OutlawMenu-Backups\20270101-061317`): numbered steps, `Package: WithUE4SS (Recommended) - installs UE4SS + Outlaw Menu v0.5.29`, `Verified Outlaw Menu v0.5.29`, `SUCCESS!` + `WHAT TO DO NEXT`; live folder = 31 scripts + `enabled.txt` + `licenses` only; diff vs build-full empty before launch. Clean launch logged `session start v0.5.29 2027-01-01 06:13:30`, `Outlaw Menu v0.5.29 loaded`, toast shown 06:13:31 / hidden after 15 s, `Errors since start: 0`, slow ticks 0, 22 tracked ticks, FPS 75.0, no crash dump/ERROR. Real input at title: F8 open → click COMBAT (966,323) → `action tab value=combat`; F8 close → `lookIgnored=false`, `menu closed`. Final archive hashes in `nexus-upload/UPLOAD-CHECKLIST.md`.

### Not live-tested

- Window sizes below the 1920×1080 baseline (uiScale drops below 1.35 automatically) and extreme aspect ratios; co-op guest behavior is unchanged from v0.5.28.

## 0.5.28 — 2027-01-01

Fixes after the v0.5.27 user report: **Enemies Ignore You** now also stops special Cryptic boss attack chains and blocks their damage, and closing the menu restores gameplay mouse-look. Prepared locally; **not yet uploaded to GitHub or Nexus** (last published remains v0.5.23).

### Fixed

- **Enemies Ignore You vs special bosses (`Cheats.lua`)** — v0.5.27 cleared `detectRadius`/`detectRadiusCached`, `attackTarget`, `attackTargetTypes` and subclass player-target fields (`targetPlayer`, `TwistTarget`, `localHitPlayer`), but live FarWest probing showed `BP_Enemy_Cryptic_Saloon_B_C` and `BP_Enemy_Cryptic_Necromancer_B_C` still dealt damage through timed Blueprint attack chains and spawned hazards (`BP_NecromancerRotatingWalls_C`, `BP_NecromancerSmash_C`, `BP_CrypticSaloon_Mine_B_C`). Targets/types cleared, `isFrozen=true` (`F_FreezeEnemy`), `Freeze AI` (`CustomTimeDilation=0.0001`) and `SetActorTickEnabled(false)` on spawned hazards did not stop all sources; a diagnostic `BP_Player_C:F_ServerDamages` hook logged the hits but zeroing the damage param did not prevent health loss. Now while ON, Enemies Ignore You additionally **pauses each enemy's actor tick** (`SetActorTickEnabled(false)` saved per actor) and **holds the local player invincible** (`BP_PlayerState_C.invincible=true`, owned flag). OFF/RESET/left-world restores actor ticks, targets, radii, target types and player invincibility; God Mode interaction is preserved (turning God Mode OFF while Ignore is ON keeps invincibility; turning Ignore OFF leaves God Mode's invincibility intact).
- **Live FarWest verification:** ON → Saloon_B boss at 120 units had `invincible=true`, paused tick, `attackTargetTypes=[]`, radius/cached 0, cleared target fields, and health stayed **130/130 for 18 s with God Mode OFF**; OFF restored `invincible=false`, `IsActorTickEnabled=true`, `attackTargetTypes=[6]`, radius/cached 2500, `targetPlayer`/`TwistTarget` and attacks resumed (health 124.75 after 2 s). God Mode interplay: God+Ignore ON → Ignore OFF kept `invincible=true`; God OFF then `invincible=false`.
- **Menu close leaves the mouse/UI input stuck (`MousePanel.lua`, `main.lua`)** — reproduced live in a mission: open with F8, click a COMBAT toggle, close with F8; the OS cursor stayed visible and mouse-look stayed dead. `MousePanel:hide` now calls `SetFocusToGameViewport()` after `SetInputMode_GameOnly` in both normal and abandoned close paths. `main.lua` now logs `menu opened`/`menu closed`, runs `releaseGameplayInput()` after close/world-change (SetIgnoreLookInput(false), SetIgnoreMoveInput(false), SetInputMode_GameOnly, SetFocusToGameViewport, cursor=false, `menu.isUiMode=false`, skipped while a native menu is open), and runs a 1.5 s 33 ms watchdog to re-apply it if the game reasserts UI mode. MousePanel logs hide/show ownership/restore state. Live-verified real F8 → click `Enemies Ignore You` → F8 close: logs `[MousePanel] hide done sameMenu=true ... lookIgnored=false err=nil`, `menu input release (menu-close): cursor false->false menuUi false->false lookIgnored false->false`, `menu closed`; mouse look rotated the camera after close (`%TEMP%\ffw-look-after.png`), no crash dump or ERROR log. The user's report had no UE4SS `crash_*.dmp` or game crash: the session was alive but input was stuck in UI mode and enemies kept damaging the player.
- `VERSION = '0.5.28'`; `OutlawMenu/enabled.txt` = `OutlawMenu v0.5.28`; 31 mod scripts.
- **Not live-tested:** co-op guest behavior (enemy AI is host-simulated; local writes/invincibility are client-side; health may still be host-controlled), long soak, non-1080p/other UI resolutions.

## 0.5.27 — 2027-01-01

**COMBAT → Enemies Ignore You** toggle. Prepared locally; **not yet uploaded to GitHub or Nexus** (last published remains v0.5.23).

### Added / changed

- **Enemies Ignore You (`Cheats.lua`, COMBAT)** — new toggle after Freeze Enemies. While ON, every `BP_Enemy_C` / `BP_Enemy_TrainingTarget_C` in the local world has `detectRadius` and `detectRadiusCached` set to 0.0, `attackTarget` cleared and `attackTargetTypes` emptied; originals (including original target-type array values) are saved per actor and restored when toggled OFF, RESET ALL runs, or the actor leaves the world. Re-applied on the 150 ms cheat tick so newly spawned enemies are picked up automatically; enemies stay alive/idle (not frozen).
- **Why `attackTargetTypes` is cleared too:** live probing showed that zeroing the detection radii and clearing `attackTarget` alone still let Woodlands enemies re-acquire and damage the player between ticks (health 130 → 51 while every sampled `attackTarget` was empty). Emptying `attackTargetTypes` stopped target selection; with that change health stayed 130/130 while ON and OFF restored targets/radii/types and enemy attacks resumed.
- **COMBAT UI** — 13 toggles in a 7-row 2-column grid (`rowH 30`, `rowStep 34`, `gridTop 118`); ACTIONS/note positions unchanged; note updated to mention Enemies Ignore You; toggle saved/reset like the other COMBAT toggles (`cheats.toggles.enemyIgnore`).
- `VERSION = '0.5.27'`; `OutlawMenu/enabled.txt` = `OutlawMenu v0.5.27`; 31 mod scripts.

### Verified live (v0.5.27 dev build, 2027-01-01 ~05:16–05:27 local)

- **Lua syntax:** `tools/check_lua.py OutlawMenu` passes 31 scripts; `tools/check_lua.py tools` passes `DevTest.lua`.
- **Canyon (19 enemies, Vulture boss):** ON cleared Vulture `attackTarget` (`OBJ[BP_Player_C]` → `<userdata>`), set `detectRadius` 10000 → 0 and `detectRadiusCached` 65536 → 0; player health 130 → 121 during the toggle transition, then stayed 121 while ON; OFF restored target/radii (10000/65536) and enemy attacks resumed.
- **Woodlands (41 enemies, Vulture boss + adds):** with only radius/target clearing health kept dropping 130 → 51 while all `attackTarget` samples were empty; adding `attackTargetTypes` clearing gave `types=[]`, `radius=0.0`, `cached=0.0`, cleared targets for 41/41 enemies and health stayed 130/130 for 10 s with God Mode OFF. OFF restored 41 actors (types `[6]`, radii 10000/65536 boss and 2500 adds, valid player target); RESET ALL while ON restored 32 actors to valid targets/types/radii.
- **Spawn while ON:** toggled ON in a fresh Woodlands mission, then spawned the boss and teleported in; the new boss and adds were picked up by the tick (all sampled `types=[]`, radius 0, target cleared) and health stayed 130/130 for ~8 s with God Mode OFF.
- **Not live-tested:** co-op guest behavior (enemy AI is host-simulated; local property writes are expected to affect only the local world, same limitation as Freeze Enemies), long soak, and Cryptic Train boss with the final `attackTargetTypes` change (it was covered by the same mechanism during dev probing).
- **Local state:** no GitHub/Nexus upload; v0.5.26 archived under `nexus-upload/archive-v0.5.26/`; clean v0.5.27 install verified before upload approval.

## 0.5.26 — 2027-01-01

Runtime diagnostics + crash breadcrumbs for everyone, plus a background dev-control harness for much faster iteration. Prepared locally; **not yet uploaded to GitHub or Nexus** (last published remains v0.5.23).

### Added / changed

- **Runtime diagnostics (`Diagnostics.lua`, public mod)** — tracks FPS and frame time (1 s window + max), per-module tick latency/error counts/slow ticks (wraps module `tick` plus per-frame `AutoBhop.update`, `Cheats.fastTick`, `Noclip.updateBoost`, `Noclip.updateCombat`, `Jetpack.update`, `Players.attachTick` — 22 tracked functions), Lua memory, recent errors, and module states. Writes `OutlawMenu\diagnostics-last.txt` every 5 seconds (small, human-readable) for live inspection and crash forensics. Exposed as compact state (`fps`, `avgFrameMs`, `maxFrameMs`, `errors`, `slowTicks`, `trackedTicks`, `memoryKB`, `snapshot`, ...).
- **Crash breadcrumbs** — at startup `main.lua` rotates the previous `diagnostics-last.txt` to `diagnostics-prev.txt`; when a newer UE4SS `crash_*.dmp` is found, it logs the last 40 lines of that previous diagnostics snapshot as `CRASH: DIAG ...` in `UE4SS.log`/`actions.log` next to the existing 25-line action journal, so the FPS/tick/error state just before a crash is preserved. Any `ERROR [key] ...` reported by the mod is counted in Diagnostics and added to recent errors.
- **Debug & Issue Capture + doctor** — `DebugReport.lua` now writes `diagnostics.txt` (live snapshot + module states) and copies `diagnostics-prev.txt` into the debug report zip; `MODULE STATES` includes `[Diagnostics]`. The doctor issue ZIP now also copies `diagnostics-last.txt` and `diagnostics-prev.txt` when present. SETTINGS hint updated to mention diagnostics.
- **Dev control bridge (`tools/DevTest.lua`, dev-only, never shipped)** — command file polling reduced to ~75 ms; optional `@<id>|<command>` framing writes per-command results to `test-result.txt` (ack id/ok/error/ms) and a periodic `test-status.txt` snapshot (ready, pawn, world, inLobby, inMission, menu, fast task flags/phase, startupError). New commands: `fastboot` (drives the title screen from inside the game by invoking the real UMG template click handlers: welcome accept → Create Session → Offline/LAN), `fastsaloon` (CheatMenu.returnToLobby), `fastmission[:filter]` (boots if needed → opens mission prep → picks a **visible** contract button → waits for the Wanted panel → clicks Start Mission), `uiwidgets`, `uiclick`, `uiinvoke`, `uiwidgets`, `diag`, `diagwrite`, `diagreset`. No foreground window or mouse-coordinate clicks are required; this works while the game is in the background.
- **`tools/devctl.py` (workspace-only CLI)** — talks to the running game through the bridge: `boot` (launches game if needed, waits for bridge, fastboot → saloon), `saloon` (mission → saloon), `mission [filter]` (boots if needed + starts a mission), `cycle [filter]`, `cmd <command>`, `diag [--full]`, `status`, `log`. Prints elapsed timings, command acks, new UE4SS/DevTest log lines, and status snapshots. Not shipped in release archives.
- **Safety lessons from live probing** — clicking UMG custom buttons via `F_ClickButton(button)` works for the game's large template buttons and map contract widgets; broadcasting the template's `disp_Click` delegate with no arguments crashed UE4SS (the bound handler expects `(ID:int, Wildcard:FName)`), so the dev bridge never does that. Starting a mission without selecting a visible contract leaves the game on a black transition; `fastmission` only clicks contract widgets whose UMG visibility is visible and waits before pressing Start Mission.
- `VERSION = '0.5.26'`; `OutlawMenu/enabled.txt` = `Outlaw Menu v0.5.26`; 31 mod scripts (30 + `Diagnostics.lua`).

### Verified live (v0.5.26 dev build, 2027-01-01 ~04:57–05:03 local)

- **Lua syntax:** `tools/check_lua.py OutlawMenu` passes 31 scripts; `tools/check_lua.py tools` passes `DevTest.lua`; `python -m py_compile tools/devctl.py` passes.
- **Diagnostics:** snapshot after ~52 s in a Woodlands mission: `FPS 75.0`, `avg 13.33 ms`, `max 814 ms` (loading spike), `Errors 0`, `Slow module ticks 0`, `Lua memory 6796.5 KB`, `Tracked tick functions 22`; top tick costs shown (`World.tick avg 0.757 ms max 11 ms`, `Noclip.updateBoost avg 0.227 ms max 14 ms`, `Cheats.tick avg 0.397 ms max 12 ms`); every module state included.
- **Crash breadcrumb:** with a dummy newest `crash_*.dmp` present, restart logged `CRASH: previous session left a UE4SS crash dump: ...`, `CRASH: diagnostics snapshot before crash (last 40 lines):` and `CRASH: DIAG ...` lines from `diagnostics-prev.txt`; dummy dump and `last-crash.txt` removed after the test.
- **Debug report:** `CAPTURE DEBUG REPORT` zip included `diagnostics.txt` (6,524 B in the earlier capture), `actions*.log`, `config.txt`, `crash-dumps.txt`, `UE4SS.log`, `report.txt` with `[Diagnostics]` states; auto-opened no stale `_zip.ps1` in the report folder (zip helper moved to `%TEMP%`).
- **Dev bridge + fast loop (no foreground/click automation):**
  - Cold start `devctl.py mission woodlands`: bridge ready **9.5 s** after launch, `fastboot` reached the lobby **11.45 s** later (title/UI was still settling; warm boot was 3.4 s), `fastmission:woodlands` loaded the mission **40.11 s** later. Total ~61 s from cold launch vs. previous manual clicks + waits.
  - From mission to saloon: `devctl.py saloon` → `returnToLobby ok=true`, in lobby **1.31 s** after command.
  - From saloon to mission: `devctl.py mission woodlands` → selected a visible contract, Wanted panel appeared, Start Mission → in mission **39.85 s** (engine level-load dominated).
  - Multiple `fastmission` attempts: first version clicked Start without selecting a contract and black-screened the game; fixed by selecting only visible contracts and waiting for the Wanted panel. A test crash from calling `disp_Click:Broadcast()` with no arguments (`crash_2027_01_01_04_45_05.4417291.dmp`) was diagnosed, fixed, and removed.
- **Not live-tested:** a real crash dump from a genuine game crash after the new instrumentation (dummy dump used to verify the reporting path); long multi-hour diagnostics runs; >1 session rotation beyond one previous snapshot; other UI locales/resolutions for the dev widget clicks.
- **Local state:** no GitHub/Nexus upload; live install is the dev build (restored to a clean release install afterward); v0.5.25 remains archived under `nexus-upload/archive-v0.5.25/` once final packaging runs.

## 0.5.25 — 2027-01-01

Nine more Nexus mods integrated in our own form into existing tabs, plus in-game debug capture and a ready-to-share issue ZIP in the doctor. Prepared locally; **not yet uploaded to GitHub or Nexus** (last published remains v0.5.23).

### Added / changed

- **Weapon Shop (`WeaponShop.lua`, PROGRESS → SERVICES, F2)** — Nexus 43 "WeaponSHOP" by MörkBTW, own Lua implementation. Opens `UI_Equipment_Selection_Weapons_C` directly via `WidgetBlueprintLibrary:Create` (saloon and missions), reuses an existing widget, closes cleanly and restores input; falls back to the weapons NPC `F_Interact` when direct construction is unavailable. Physical **F2** key works and remains separate from the menu.
- **Basically Free Titles (`DataTweaks.lua`, PROGRESS → SERVICES)** — Nexus 36, own Lua implementation. Edits live `DT_PlayerTitles.DT_PlayerTitles` rows (40): `goldPrice=0`, `canBeBoughtWithGold=true`, `hiddenIfNotOwned=false`, `requiredChallenge=None`. Saves originals and restores them when toggled OFF.
- **Unrestricted Jokers (`DataTweaks.lua`, JOKERS)** — Nexus 24, own Lua implementation. Edits live `DT_PlayerJokers.DT_PlayerJokers` rows (188): `isEnabled`, `canBeBought`, `canBeGambled`, `canBeRandomlyLooted`, `canBeLootedInSolo` and `canBeDroppedInGame` = true, and clears `associatedChallenge`; OFF restores the saved originals. Works alongside the existing Joker catalog/spawner.
- **ADS FOV Boost (`AimFov.lua`, AIM & ESP)** — Nexus 35 "Increased Aim FOV", own Lua implementation. Scales the equipped weapon's `BP_Item.weaponAimFocal` zoom loss through **OFF → -50% → -75% → -100%**, saving each item's original and keeping newly equipped weapons patched; OFF restores the original values.
- **Auto Grabber (`AutoGrab.lua`, WORLD)** — Nexus 34, own Lua implementation. Mission-only; opens nearby loot chests, ammo boxes (all ammo-box classes) and gold ore through `F_Interact(controller, 0)` with pawn/`F_Open` fallbacks. Categories CHESTS / AMMO / GOLD ORE toggle independently, radius 200–2000 (default 1000, ±100), throttled to 2 interactions per 0.2 s, skips open chests, remembers recent attempts.
- **More Enemies (`MoreEnemies.lua`, WORLD)** — Nexus 29 by Ettokun, own Lua runtime implementation. Presets x1/x2/x3/x4/x5/x10; expands loaded event/horde spawn-count arrays (`spawnEasy/Normal/Hard/VeryHard`, `Normal/hard/veryHard`), speeds up `delayBetweenMobs*` by √multiplier, saves/restores originals, and rescans automatically so blueprints loaded after entering a mission are patched too. Host-side only; skips already-running events.
- **Speedometer (`Speedometer.lua`, CHARACTER)** — Nexus 31, own passive `CanvasView` HUD overlay in missions (hidden in the lobby/mission-select screen). Live speed, rolling 5 s average, max speed with still reset, units km/h / mph / m/s, layouts Speed / Avg / Max, Speed / Max, Speed / Avg, and km/h / mph / m/s. Never injects a game UMG widget.
- **Auto Bhop Dash (`AutoBhop.lua`, MOVEMENT)** — Nexus 39 "Auto Bhop Dash" by dzhorismo, reworked frame-loop implementation. Hold **Left Shift** on the ground to auto-dash; interval 0.05–1.0 s (default 0.20, ±0.05); local-player guard; refills dash cooldown while hopping; diagnostics (`dashes`, `ticks`, `heldTicks`, `groundTicks`). No UFunction hook.
- **More Players (`MorePlayers.lua`, SETTINGS → MORE PLAYERS (HOST))** — inspired by Nexus 63 by Ettokun. Cycles the host lobby cap 4 / 6 / 8 by setting `BP_Manager_Multiplayer_C.MaxPlayers` and reapplying it; OFF restores the original 4; detects the original Nexus 63 companion DLL/pak next to the game. **Honest limitation:** this is our Lua lobby-cap option only — it does not bundle mod 63's DLL/pak (its permissions forbid re-uploading) and does not include its native 5+ mission-objective fixes or native scaling.
- **Debug & Issue Capture (`DebugReport.lua`, SETTINGS)** — captures a timestamped report folder and `.zip` under `OutlawMenu/debug-reports/`: report with module states, `actions.log`, `actions-prev.log`, `config.txt`, `last-crash.txt`, `UE4SS.log`, install log, crash-dump names and README; the zip path is shown in the menu. Nothing is uploaded.
- **Doctor issue ZIP (`release/install-outlaw-menu.ps1 -Diagnose`)** — still writes `Desktop\OutlawMenu-Diagnostics.txt`; now also creates `Desktop\OutlawMenu-Issue-Report-<stamp>.zip` with the doctor report, UE4SS/actions logs, `config.txt` if present, install log, latest in-game debug report and newest crash dump, plus `HOW-TO-SHARE.txt`.
- **UI:** PROGRESS gains a SERVICES panel (Weapon Shop + Free Titles); JOKERS gains UNRESTRICTED JOKERS; AIM & ESP gains ADS FOV BOOST; MOVEMENT gains AUTO BHOP panel (jetpack panel shortened); CHARACTER gains SPEEDOMETER HUD; WORLD bottom split adds AUTO GRABBER and MORE ENEMIES; SETTINGS adds MORE PLAYERS (HOST) and DEBUG & ISSUE CAPTURE. RESET ALL and SAVE MOD SETTINGS cover all new modules.
- **Profile:** `config.txt` now stores `speedometer.*`, `autoBhop.*`, `aimFov.*`, `autoGrab.*`, `moreEnemies.*`, `morePlayers.*` and `dataTweaks.*`; restored on startup.
- **Credits:** More Players (Ettokun, Nexus 63), WeaponSHOP (MörkBTW, 43), Basically Free Titles (Chivved, 36), Increased Aim FOV (NotOfficeChair, 35), Auto Grabber (GoldBl4d3, 34), Speedometer (Stormyblade, 31), More Enemies (Ettokun, 29), Unrestricted Jokers (EmoUsedHM01, 24), Auto Bhop Dash (dzhorismo, 39) — see THIRD-PARTY-NOTICES.md.
- `VERSION = '0.5.25'`; `OutlawMenu/enabled.txt` = `Outlaw Menu v0.5.25`.

### Verified live (v0.5.25 dev build, 2027-01-01 ~04:09–04:24 local)

- **Lua syntax:** `tools/check_lua.py OutlawMenu` and `tools/check_lua.py tools` pass (30 mod scripts + DevTest only in the workspace).
- **AutoBhop:** toggled ON in saloon; held physical Left Shift 1.5 s → **8 dashes** (`ticks=248, heldTicks=113, groundTicks=113`), no hook error.
- **Speedometer:** ON, km/h → mph, layout Speed / Max; HUD visible in mission; state `inGame=true` in mission and `inGame=false` in lobby (overlay hidden on mission-select screen); OFF sets `enabled=false`.
- **AimFov:** cycled 50% → 75% → 100% → OFF with a weapon held; OFF logged `restored 1 weapon(s)` and state `patched=0`.
- **WeaponShop:** opened directly in saloon and in mission (`open=true, visible=true`), closed cleanly (`closed, open=false`).
- **AutoGrab:** in a Woodlands mission with chests ON grabbed **53 chests** via `controller+0`; with chests OFF grabbed **2 ammo boxes** (`BP_AmmoBox_Spell_C`, `BP_AmmoBox_Utility_C`) and **2 gold ore** (one spawned in front, one nearby); all categories counted separately; opening a 2000 radius worked; default changed to 1000 afterwards.
- **MoreEnemies:** x2 in mission patched **66 objects / 203 arrays**; x1 logged `restored 243 fields on 66 objects` and state returned `applied=false, patchedArrays=0, patchedObjects=0`; x2 re-applied cleanly. Starting with x2 saved in the saloon (14 objects / 44 arrays) automatically grew to 66 objects / 203 arrays once mission blueprints loaded (incremental rescan fix); mission stayed stable.
- **MorePlayers:** cycled cap 4 → 6 → 8 → OFF (vanilla 4) → 6; state `currentCap` matched each step and `companionDetected=false`.
- **DataTweaks:** Free Titles ON changed 40 rows (`titleSheriff`: `goldPrice=0`, `requiredChallenge=None`); OFF restored 160 fields (`requiredChallenge=challengeFinish50Con…`). Unrestricted Jokers ON changed 188 rows (`jokerCdrAcid`: loot/buy/gamble flags true, `associatedChallenge=None`); OFF restored 1316 fields (`canBeDroppedInGame=false`, `associatedChallenge=challengeLvl50Acid`).
- **Saved profile:** saved with Speedometer ON (mph, Speed/Max), AutoBhop 0.30 s, AimFov 50%, AutoGrab ON radius 2000 (chests off, ammo/gold ore on), MoreEnemies x2, MorePlayers 6, Free Titles + Unrestricted Jokers ON; restart logged `saved mod profile loaded: ... speedometer, auto bhop dash, ads fov boost, auto grabber, more enemies, more players, title & joker tweaks` and every module restored the saved values.
- **Debug capture:** `CAPTURE DEBUG REPORT` produced `OutlawMenu-Debug-20270101-042331.zip` (31,408 B) containing report/module states, actions logs, config, install log, UE4SS log and README; doctor produced `OutlawMenu-Issue-Report-20270101-041830.zip` (34 KB) with diagnostics, logs, config and HOW-TO-SHARE.
- **Not live-tested:** true 5+ player lobby connection (needs multiple players), native 5+ mission objective/scaling (not included), full mission completion with MoreEnemies x2, actual 1.0 s AutoBhop interval/other non-default values, non-16:9 layouts.
- **Local state:** no GitHub push, release upload or Nexus update was performed for v0.5.25 — waiting for the user's go-ahead. Published baseline remains v0.5.23.

## 0.5.24 — 2027-01-01

Imported mod features: Magic Bullet, No Friendly Fire, Exploding Hat and Jetpack Deluxe — integrated into existing tabs, saved profile and UI; prepared locally, not yet uploaded to GitHub/Nexus.

### Added / changed

- **Magic Bullet (`Aimbot.lua`, AIM & ESP → `MAGIC BULLET: ON/OFF`)** — own Lua integration of Nexus mod 82 (1Stalk). Hooks `BP_PlayerBullet_C:F_StartBullet` and `BP_Item_C:F_TraceBullet`; redirects fired hitscan and projectile shots to the nearest enemy inside the Aim FOV circle (uses the existing FOV slider, default 20°), preferring critical/head bones when available. The camera/control rotation is never moved. Target classes also include boss weak points, train sections, saloon planks and cryptic spheres. Toggle state and hooks are included in SAVE MOD SETTINGS.
- **No Friendly Fire (`NoFriendlyFire.lua`, COMBAT → `NO FRIENDLY FIRE: ON/OFF`)** — host-side Lua integration of Nexus mod 118 (RRaccoonO). Hooks `BP_Player_C:F_ServerDamages`, `BP_PlayerState_C:F_ClientDamagesServer`, `BP_Player_C:F_DamageFeedback` and `BP_PlayerState_C:OnRep_playerHeal`; zeros float damage when attacker and victim are different player characters, briefly protects the victim (`invincible`, `invincibleFrame`, etc.) and restores a health drop within 400 ms. Persists in the mod profile.
- **Exploding Hat (`ExplodingHat.lua`, COMBAT → `EXPLODING HAT: OFF / SMALL / NUKE`)** — integration of Nexus mod 131 (Hahagaming). Watches new `BP_PhysicObject` actors (and checks hat classes as backup), arms hats spawned within 600 cm of the local player, tracks flight and detonates on impact/stop or fuse (3 s small / 4 s nuke). SMALL calls the game's `F_Explosion_Server` with a 2-center + 6/10-ring ripple (18 explosions); NUKE spawns `/Game/Spells/Explosions/BP_Nuke.BP_Nuke_C` through GameplayStatics and boosts the thrown hat 2×. Uses a tick-driven scheduled queue instead of many `ExecuteWithDelay` Lua callbacks (an early spawned-hat test with 18 delayed callbacks crashed `UE4SS.dll+0xc77550`; after switching to the queue the same 18-blast ripple ran twice without crashing). Destroys the hat after the blast and caps simultaneous watchers.
- **Jetpack Deluxe (`Jetpack.lua`, MOVEMENT → `JETPACK DELUXE`)** — own Lua implementation of Nexus mod 120 (BattleBradley)'s movement/fuel features. Hooks `/Script/Engine.Character:LaunchCharacter`; while the local player is flying a held `BP_Item_Jetpack_C` (including skin subclasses), rewrites horizontal launch velocity: keeps momentum, 4-way WASD air control, backpedal 0.75×, cruise speed default 1500 adjustable 500–3000 (defaults/step 100), thrust 4000; sets the jetpack `transitionDuration = 0` while ON and restores it OFF; rewinds `T_Fuel` with `SetPlaybackPosition(0,false,false)` at 10 Hz for infinite fuel. The original C++ mod's Hover Pack bytecode patch and hover skin swap are not reproduced. Persists enabled/cruise speed.
- **UI/layout:** COMBAT now has 12 toggles in a 2-column grid (added No Friendly Fire and Exploding Hat), actions moved down 20 px; AIM & ESP gained MAGIC BULLET (right column row 7) and an explanatory note; MOVEMENT gained a full-width JETPACK DELUXE panel at the bottom with a toggle and Cruise Speed −/+ controls.
- **Saved mod profile:** `config.txt` now also stores `noFriendlyFire.enabled`, `explodingHat.mode`, `jetpack.enabled` and `jetpack.cruiseSpeed`; startup restored them live (`saved mod profile loaded: ... no friendly fire, exploding hat, jetpack`).
- **Credits:** original mods' authors credited in README, THIRD-PARTY-NOTICES and ABOUT-era docs.
- `VERSION = '0.5.24'`; `OutlawMenu/enabled.txt` = `Outlaw Menu v0.5.24`.

### Verified live (v0.5.24 dev build, 2027-01-01 ~03:13–03:22 local)

- **Lua syntax:** all 21 mod scripts + DevTest pass `tools/check_lua.py`.
- **Magic Bullet:** hooks registered live (`F_StartBullet`, `F_TraceBullet` at `/Game/Items/BP_Item.BP_Item_C:F_TraceBullet`); spawned a `BP_Enemy_TrainingTarget_C` in the saloon, fired one shot with `MAGIC BULLET: ON` → log `[Aimbot] Magic Bullet: hitscan shot redirected to Training Target (BP_Enemy_TrainingTarget_C)` and `[Aimbot] Magic Bullet: projectile redirected to Training Target (BP_Enemy_TrainingTarget_C)`. Screenshot `%TEMP%\ffw-v0524-aim.png` shows the toggle and note; test scene `%TEMP%\ffw-magic-test.png`.
- **No Friendly Fire:** toggling ON registered `hooks active (host-side player damage guard)` live; profile restore enabled it at startup. Two-player actual damage prevention was not live-tested (needs a second player in the session).
- **Exploding Hat:** mode SMALL/NUKE both callable (`SMALL blast x18`, `NUKE x1 at ...`); `NotifyOnNewObject` registered for `BP_PhysicObject_C`; spawned hat armed and detonated after fuse with `SMALL blast x18` and the game stayed responsive; after the tick-queue fix a second spawned-hat blast also completed without a crash. Screenshot `%TEMP%\ffw-v0524-combat.png` shows the `EXPLODING HAT: SMALL` control; no live Battlecry throw was performed.
- **Jetpack Deluxe:** `Character:LaunchCharacter` hook registered live; with the hook active a test launch (`gameSpd=200`) was rewritten to `ours=0` and `CharacterMovement.Velocity` stayed 0 (no movement) proving LaunchCharacter receives the rewritten velocity (`movement active: currentSpd=0 gameSpd=200 ours=0`). Real equipped-jetpack flight/fuel/hover were not live-tested (test save had no equipped jetpack); `T_Fuel` methods verified to exist with expected signatures (`GetPlaybackPosition` 1 FloatProperty return; `SetPlaybackPosition` 3 params).
- **Saved profile:** saving with all four new features ON wrote `aim.magicBullet=1`, `explodingHat.mode=small`, `jetpack.enabled=1`, `jetpack.cruiseSpeed=1500`, `noFriendlyFire.enabled=1`; restart logged `saved mod profile loaded: ... no friendly fire, exploding hat, jetpack` and restored `Magic Bullet ON`, `NoFriendlyFire ON`, `Jetpack ON`, `ExplodingHat watching physics objects`.
- **UI/layout:** screenshots `ffw-v0524-combat.png`, `ffw-v0524-aim.png`, `ffw-v0524-move.png`; all buttons readable and inside the 980×740 menu.
- **Not yet tested:** two-player No Friendly Fire damage; actual Battlecry hat throw (spawned hat watcher tested); actual equipped jetpack flight/fuel and hover; non-16:9.
- **Local state:** no GitHub push, release or Nexus upload was performed for v0.5.24 — waiting for the user's go-ahead.

## 0.5.23 — 2027-01-01

Menu click-spam crash guard + dummy-proof installer/doctor.

### Added / changed

- **Click-spam crash guard (`main.lua`):**
  - `handleMouseClick` now ignores any click closer than **0.20 s** (`CLICK_GUARD_SECONDS = 0.20`) to the previous accepted click. The previous implementation ran `handleAction` + a full `renderMenu()` synchronously from every left-click callback; very rapid clicks queued many `ExecuteInGameThread` callbacks, each running a heavy action and full UMG rebuild in one frame, which could hit a UE4SS Lua runtime access violation. Ignored clicks are throttled in the log: `menu click ignored: 0.20 s guard active (N ignored total)` (at most once every 2 s).
  - `handleAction` is now a re-entrancy wrapper around `handleActionInner` (`actionBusy`); a menu action never starts while another action is still running in the same callback.
  - `renderMenu()` gained a re-entrancy guard; clicks set `menuDirty` via `requestMenuRender()` and one redraw is coalesced onto the existing 33 ms fast-tick loop. Menu open/close still render immediately.
  - `bindMenuKey` (Insert/F8) ignores toggles closer than 0.20 s; `scheduleAction` has a 0.10 s debounce and also coalesces its render.
  - Startup logs `menu input guard: 0.20 s click debounce, coalesced render`.
- **One-click installer rewritten (`release/install-outlaw-menu.ps1`, `release/INSTALL-OUTLAW-MENU.bat`):**
  - **Fixed `Illegal characters in path` on UAC self-elevation.** The old installer passed `%~dp0` (which ends in `\`) as `-SourceDir "C:\...\folder\"`; Windows parsed `\"` as an escaped quote, so the elevated process received a path containing a literal `"` and `Resolve-Path` failed with `Illegal characters in path`. The new installer trims/normalizes `-SourceDir` and launches the elevated copy with `-EncodedCommand` (UTF-16LE base64), so spaces, `&`, apostrophes, brackets, Unicode and trailing slashes survive UAC intact. The `.bat` passes `-SourceDir "%~dp0."` and a clear message if run without extracting the ZIP.
  - **Robust game detection:** running `FarFarWest-Win64-Shipping` process path, Steam registry (`SteamPath`/`InstallPath`), Steam App 3124540 uninstall entry, every fixed drive's common Steam paths, `libraryfolders.vdf` parsing (including escaped backslashes), bounded folder search, and a Windows folder picker + typed-path fallback.
  - **Dummy-proof flow:** refuses to run if the package was extracted directly into the Win64 folder; warns if the game build is not CL 5353/0.4.0.2; closes the game only after asking; backs up existing `ue4ss` + `dwmapi.dll` to `Win64\OutlawMenu-Backups\<timestamp>\`; preserves `OutlawMenu\config.txt` and unrelated UE4SS mod folders when doing a full install; refuses ModOnly when UE4SS is missing with a clear "use WithUE4SS" message; calls `Unblock-File` on installed files; verifies all required scripts, `enabled.txt`, mod version, UE4SS.dll and dwmapi.dll; writes `%TEMP%\OutlawMenu-Install.log`; explicit `exit 0`/`exit 1` and pause on failure.
  - `release/INSTALL-OUTLAW-MENU.bat` forwards optional arguments, checks for a missing `.ps1` (opened inside ZIP), and preserves the PowerShell exit code.
- **New read-only doctor (`release/DIAGNOSE-OUTLAW-MENU.bat`, `install-outlaw-menu.ps1 -Diagnose`):** checks game folder/build, `dwmapi.dll`, `ue4ss\UE4SS.dll`, `UE4SS-settings.ini`, `StaticConstructObject.lua`, `ue4ss\Mods\OutlawMenu` version + Lua script count, `enabled.txt`, `config.txt`, `UE4SS.log` (OutlawMenu start/loaded lines), latest `crash_*.dmp` and running game; prints `[OK]/[WARN]/[FAIL]/[INFO]` lines and saves `Desktop\OutlawMenu-Diagnostics.txt`; exit code 1 when blocking issues are found. No UAC and no file changes.
- **Packaging (`tools/build-release.ps1`):** includes and SHA-verifies `INSTALL-OUTLAW-MENU.bat`, `DIAGNOSE-OUTLAW-MENU.bat` and `install-outlaw-menu.ps1` in both ZIPs and the desktop folder. `OutlawMenu/enabled.txt` now reads `OutlawMenu v0.5.23`. README, docs/REFERENCE, site, README-FIRST and README-FIRST-local updated with new install/doctor steps.
- `VERSION = '0.5.23'`.

### Verified live / tests (2027-01-01)

- **Lua syntax:** all 18 scripts pass `tools/check_lua.py`.
- **Live rapid-click test (v0.5.23 dev build, 2560×1440):** launched game, opened menu with F8 on the main screen; sent 200 rapid real mouse clicks across the tab bar at 8 ms spacing and 120 rapid clicks on the AIM & ESP `ESP` button at 8 ms spacing. Game stayed alive and responding (`FarFarWest-Win64-Shipping` PID 59460, Responding=True), no new `crash_*.dmp`, no `[OutlawMenu]` errors. Log showed `menu input guard: 0.20 s click debounce, coalesced render`, sparse processed actions (`action tab value=...`, `action aimToggle value=esp`), and throttled `menu click ignored: 0.20 s guard active (N ignored total)` lines; screenshots `%TEMP%\ffw-v0523-menu.png`, `%TEMP%\ffw-v0523-rapid.png`, `%TEMP%\ffw-v0523-combat.png`, `%TEMP%\ffw-v0523-rapid-toggle.png`.
- **Old installer bug reproduced:** simulated old self-elevation argument with trailing backslash produced a path ending in a literal quote; `Resolve-Path -LiteralPath` threw `Illegal characters in path` (`C:\...\Package" `). New installer avoids this via normalized path + `-EncodedCommand`.
- **Installer tests in a deliberately nasty temp path (`ffw installer test [weird] & Bob's space`):**
  - Direct full install (`-GameWin64` temp fake): exit 0, UE4SS.dll/dwmapi.dll/main.lua present, backup created, existing `config.txt` preserved, unrelated UE4SS mod folder `OtherMod` preserved.
  - Batch launcher from the same weird path (`INSTALL-OUTLAW-MENU.bat -GameWin64 ... -SkipLaunch -NoPause`): exit 0, full install created and recognized.
  - **Final ZIP end-to-end:** extracted `release/dist/OutlawMenu-v0.5.23-WithUE4SS.zip` with .NET `ZipFile` into `ffw zip test [weird] & Bob's space\Extracted WithUE4SS`; archive contained `INSTALL-OUTLAW-MENU.bat`, `DIAGNOSE-OUTLAW-MENU.bat`, `install-outlaw-menu.ps1`, `README-FIRST.txt`, `OutlawMenu-Docs`, `dwmapi.dll`, `ue4ss`. Running the extracted batch against a fake Win64 exited 0 and installed `Outlaw Menu v0.5.23` (18 scripts, dwmapi.dll, UE4SS.dll); doctor then reported all file checks `[OK]` with only the expected `UE4SS.log not found` warning before first launch.
  - ModOnly without UE4SS: exit 1, clear message mentioning WithUE4SS package, no mod files installed.
  - ModOnly with existing UE4SS: exit 0, mod installed, no dwmapi.dll added.
  - Doctor (`-Diagnose`) on fake full install with fake `UE4SS.log`: all checks OK, exit 0, report saved.
  - Doctor auto-detection on the real Steam install: found `C:\Program Files (x86)\Steam\steamapps\common\FarFarWest\FarFarWest\Binaries\Win64`, reported game build `++depot+ReleaseEngine_Dev-CL-5353`, UE4SS files/settings/signatures, mod v0.5.22 (before final install), config, log and crash info.
- **Final real-Steam clean install/launch:** installer ran against the real Far Far West Win64 folder with backup `20270101-021412` (exit 0, `Verified Outlaw Menu v0.5.23`); clean launch logged `session start v0.5.23`, `journal: crash detection active (no crash_*.dmp found in ue4ss folder)`, `menu input guard: 0.20 s click debounce, coalesced render`, `Outlaw Menu v0.5.23 loaded`, `startup toast shown...` / `startup toast hidden after 15 s`; live doctor all `[OK]`.
- **Not yet tested/published:** real UAC prompt click (elevation mechanism tested via encoded command); Unicode/emoji folder path (spaces, `&`, apostrophes, brackets tested); non-16:9; Windows PowerShell below 5.1; a broken third-party UE4SS install; real-user v0.5.22→v0.5.23 update preserving actual user `config.txt` (tested in temp fake folders). No GitHub push, release or Nexus upload performed for v0.5.23 yet.

## 0.5.22 — 2026-12-29

Startup loaded notice + current version in ABOUT.

### Added / changed

- **Boot toast (`main.lua`):** a passive CanvasView (`toastRenderer`, zOrder 9950, HitTestInvisible) draws a small bottom-left panel at `x=24`, `y=viewportHeight-210` (372×66, dark panel + gold accent stripe/top line) with **`OUTLAW MENU v<version> LOADED`** and `Mod menu ready - press INSERT or F8 to open`. It appears as soon as the game has a PlayerController/world at boot (including the title/boot notice screen), stays **15 seconds** (timer starts when first rendered, counted with `os.time()`), then hides and discards itself. Its 200 ms loop retries if the controller/world is not ready yet and survives title→game transitions while active. Logs `startup toast shown: Outlaw Menu v0.5.22 loaded (bottom-left, 15 s)` and `startup toast hidden after 15 s`.
- **ABOUT shows current version:** `Version <VERSION>` line added under the title (reads `Version 0.5.22`), with the summary lines shifted to fit the panel.
- `VERSION = '0.5.22'`; README/site/README-FIRST/REFERENCE updated.
- **Nexus Mods page 153 updated to v0.5.22** (29 Dec 2026): title `Outlaw Menu - All-in-One Mod Menu`, version 0.5.22, new short + full description (`nexus-upload/DESCRIPTION.bbc`), Main `Outlaw Menu v0.5.22 - With UE4SS (Recommended)` + Optional `Outlaw Menu v0.5.22 - ModOnly (For Existing UE4SS)` uploaded via Update existing file + Archive existing file (v0.5.7 archived), changelogs added; both showed Nexus virus scanning in progress right after upload.

### Verified live (v0.5.22 dev build, 2026-12-29 13:00 local)

- **Lua syntax:** all 18 scripts + DevTest pass `tools/check_lua.py`; startup logged `Outlaw Menu v0.5.22 loaded`.
- **Boot toast:** launched from main menu; startup log `startup toast shown: Outlaw Menu v0.5.22 loaded (bottom-left, 15 s)` at 13:00:09.8 while the game boot notice ("WHAT'S TO COME / OK, NOW LET ME PLAY PLEASE") was on screen; screenshot `%TEMP%\ffw-v0522-toast.png` shows the panel bottom-left with version/title and subtitle, clear of the game UI. At 13:00:24.2 log `startup toast hidden after 15 s`; screenshot `%TEMP%\ffw-v0522-hidden.png` on the main menu shows no toast.
- **ABOUT:** opened menu on `tab:about` at the main menu; screenshot `%TEMP%\ffw-v0522-about.png` shows `OUTLAW MENU`, `Version 0.5.22`, tagline and description fit above `MADE WITH AI`.
- **Not live-tested:** title→saloon transition while the toast is still within its first 15 s; non-16:9 aspect ratios (placement is computed from viewport height).

## 0.5.21 — 2026-12-29

Saved mod profile, clear-all-hotkeys and mod-menu theming.

### Added / changed

- **SETTINGS → SAVE & LOAD MOD PROFILE (`saveSettings`):** saves the current mod profile to `config.txt` (`profileVersion=1`):
  - `cheats` — all 13 Combat/Movement/Character toggles (`god`, `infiniteDash`, `noReload`, `infiniteAmmo`, `noRecoil`, `rapidFire`, `noSpellCd`, `weaponsAnywhere`, `freezeAi`, `thirdPerson`, `stats60`, `lowGravity`, `youNormalSpeed`) and the 8 values (`runSpeed`, `jump`, `gravity`, `size`, `slowMotion`, `thirdPersonDistance`, `damage`, `fov`).
  - `aim` — all Aim & ESP settings (toggles, mode, priority, fov, smoothing, shoot smooth, heal threshold, ricochets, switch delay, breakaway).
  - `selfRevive` — automatic Self Revive ON/OFF.
  - `world` — weather, time of day, Rainbow Trail.
  - `drop` — Drop Loop active state, interval, amount, Gold/Souls/Uranium selection.
  - `players` — Auto Revive, Auto Heal, Freeze All, Gift 20 Each and KEEP FROZEN player names (`players.freezeHoldNames.N`, percent-encoded).
  - `noclipSpeed` and the three mod hotkeys (`noclipKey`, `teleportKey`, `combatKey`, or `none` when unbound).
- **Automatic restore:** startup parses `config.txt` and calls each module's `importSettings()`; logs `saved mod profile loaded: ...` plus per-module `saved settings restored: ...`. Safe before a pawn/world exists — Cheats sets flags/values and its tick reapplies; Self Revive, Aimbot hook toggles, Rainbow Trail and PLAYERS team toggles/KEEP FROZEN names stay pending and retry until available (team toggles restore when the matching friend is present); saved Drop Loop ON starts on the next ready mission under the 300-pickup cap. Old configs without a profile still load hotkeys only.
- **SETTINGS → CLEAR ALL HOTKEYS (`clearKeybinds`):** unbinds Noclip, Teleport-to-Look and Combat Noclip at once (`none` in config) and saves; Insert/F8 menu keys stay bound. Rebind any key afterwards; hotkey load/handlers accept nil keys and UI shows `Unbound`.
- **SETTINGS → RESET ALL MOD OPTIONS (`resetCheats`):** now also resets Aim & ESP (`Aimbot.reset` expanded to all defaults), then writes the cleared profile to `config.txt` so the reset persists; hotkeys/Noclip speed are preserved.
- **SETTINGS tab redesign:** MOD HOTKEYS (Noclip / Combat Noclip / Teleport-to-Look rebind buttons), MENU KEYS, SAVE & LOAD MOD PROFILE (SAVE MOD SETTINGS, CLEAR ALL HOTKEYS), CLIENT-SIDE / CO-OP MOD, RESET.
- **Mod-menu theming:** header subtitle `MOD MENU - FAR FAR WEST 0.4.0.2`; user-facing "cheat" wording replaced with "mod options/menu" across COMBAT/MOVEMENT/CHARACTER/PROGRESS/MISSION/TELEPORT/SETTINGS/ABOUT, `Cheats.lua` messages and startup log (`mod options`); footer now says `Save toggles and hotkeys in SETTINGS`.
- **Players state fix:** `buildState`/`state` now include `freezeAll`, `giftAll`, `giftCount`, so the FREEZE ALL and GIFT 20 EACH ON/OFF buttons reflect their real toggle state.
- `VERSION = '0.5.21'`; `tools/DevTest.lua` adds `modsave`, `modclear`, `modprofile`; docs/site/README-FIRST updated.

### Verified live (v0.5.21 dev build + DevTest, 2026-12-29 12:46–12:53 local)

- **Lua syntax:** all 18 scripts + DevTest pass `tools/check_lua.py`; clean launch `Outlaw Menu v0.5.21 loaded`.
- **Save + restart (solo saloon):** toggled god/noRecoil, run speed 1.5, damage 1.5, ESP on + FOV 25 + mode ALWAYS, Self Revive on, weather rain/time dusk, drop loop 5 items @0.40 s Gold+Souls, Auto Revive/Auto Heal on, noclip speed 10; `modsave` → `Mod settings saved to config.txt.`; restarted; startup loaded the profile and in the saloon `DIAG modprofile` showed `on=god,noRecoil,weaponsAnywhere runSpeed=1.5 damage=1.5`, aim fov=25 mode=ALWAYS, `selfRevive enabled=true`, weather=rain dusk, drop amount=5 interval=0.4 items=gold,souls, autoRevive/autoHeal=true, noclip speed 10, hotkeys Unbound; `[World] applied weather=rain time=dusk`, `[SelfRevive] enabled (automatic revive)` logged on entering the lobby.
- **Hotkeys + real UI clicks:** `CLEAR ALL HOTKEYS` clicked via mouse → `all mod hotkeys unbound (noclip/teleport/combat)`, config `noclipKey=none/teleportKey=none/combatKey=none`; clicking Noclip key button + pressing N → `noclip hotkey set to N`, config `noclipKey=N` with the other two `none`; `SAVE MOD SETTINGS` clicked → `mod settings saved to config.txt`; `RESET ALL MOD OPTIONS` clicked → all modules reset and `All mod options and movement values reset. Saved.`, config cleared (`cheats.toggles.god=0`, `aim.esp=0`, values default) while `noclipKey=N` and `noclipSpeed=10` remained.
- **Team toggles across restart (guest with friend Альфарий):** saved `KEEP FROZEN` on Альфарий + `FREEZE ALL` + `GIFT 20 EACH`; restarted; friend joined; logs `freezeHold restored for Альфарий applied=true`, `freezeAll toggle ON frozen=1 failed=0`, `saved freezeAll toggle restored`, `giftAll start friends=1 each gold=20 souls=20 uranium=20`, `giftAll complete spawned=60 failed=0 ... Альфарий g=20 s=20 u=20`, `saved giftAll toggle restored`. Toggled all OFF and reset afterward; test pickups remain in that lobby.
- **UI:** 2560×1440 screenshots verified (`%TEMP%\ffw-v0521-settings2.png`): `MOD MENU - FAR FAR WEST 0.4.0.2` header, all three hotkeys Unbound, SAVE MOD SETTINGS / CLEAR ALL HOTKEYS / RESET ALL MOD OPTIONS fit and read; toast `All mod hotkeys unbound and saved. Keys: Unbound.`
- **Not live-tested:** saved Drop Loop `active=1` auto-start in a new mission; saved Rainbow Trail ON restore; Aimbot hook toggles (autoCrit/bowHoming/ricochet) pending retry; host (non-guest) and >1 friend cases.

## 0.5.20 — 2026-12-29

Crash reduction after the 06:23:56 UE4SS crash.

### Crash analysis

- `ue4ss/crash_2026_12_29_06_23_56.1059478.dmp`: access violation `0xc0000005` at `UE4SS.dll+0xc77550` — the **identical Lua table-lookup site** as the 05:12 crash (garbage Lua pointer in Rax/Rbx).
- Session right before the crash: `giftAll` auto waiting at **506 pickup actors**; Mission Item Drop Loop set to Gold+Souls+Uranium × 10 every 0.30 s spawned **810 pickups in 8 seconds** (`dropped 780` at 06:23:17, loop OFF total=810 at 06:23:18); Self Revive then fired **17 times in ~8 s** on a ghost (#69–#85, every ~0.5 s, `protection=false`); Combat Noclip was toggled on a `BP_PlayerGhost_C`; then 7 `cheatAdjust` clicks on MOVEMENT before the crash at 06:23:56.
- The v0.5.17 crash journal worked: next launch logged `CRASH: previous session left a UE4SS crash dump: crash_2026_12_29_06_23_56.1059478.dmp` and the last 25 `actions-prev.log` lines in `UE4SS.log`.

### Fixed / hardened

- **DropLoop 300-pickup cap (`DropLoop.lua`):** before each drop counts `BP_Pickable_Gold_C` / `BP_Pickable_Soul_C` / `BP_Pickable_Fuel_C` via `FindAllOf`; at 300+ actors it sets `active=false`, logs `loop auto-stopped: N pickup actors in world (limit 300); collect some before restarting`, and `toggleLoop` refuses to start with `Too many pickups on the ground (N). Collect some before starting the loop.` Because it checks before each drop, the final drop can overshoot by up to selected items × amount.
- **Self Revive runaway guard (`SelfRevive.lua`):** tracks the same ghost actor name and recent revive timestamps; pauses with `auto revive paused: same ghost still down after 3 attempts` or `auto revive paused: 5 revives in 3.0 s; waiting for pawn change` and sets `ignoredPawn` until the pawn/state changes. `resetAll` clears the streak and timestamps.
- `main.lua describeActionValue`: logs `cheatAdjust` tables as `key delta` instead of `table`.
- `VERSION = '0.5.20'`; docs/site/README-FIRST updated.

### Verified live (v0.5.20 dev build + DevTest, `L_Map_Desert`, 2026-12-29 06:25–06:30 local)

- **Startup/crash report:** `Outlaw Menu v0.5.20 loaded`; startup logged the 06:23 crash report with the prior journal tail (25 lines ending in the `cheatAdjust` clicks).
- **Lua syntax:** all 18 scripts pass `tools/check_lua.py`.
- **DropLoop cap:** `dropitem:uranium`, `dropitem:souls`, `dropamount:10`, `droptoggle` → `first drop spawned=30`; drops every ~0.6 s (60 pickups): 59 → 119 → 179 → 239 → 299 pickups; then `loop auto-stopped: 321 pickup actors in world (limit 300); collect some before restarting`; a second `droptoggle` returned `DevTest droptoggle ok=false message=Too many pickups on the ground (321). Collect some before starting the loop.` Game stayed alive (process 1, no crash dump). Test pickups removed with `destroyclass:BP_Pickable_Gold_C` / `_Soul_C` / `_Fuel_C` (99 each destroyed).
- **Not live-tested:** Self Revive pause path with a real ghost loop (code only), host (non-guest) mission, and the exact heavy combo (300+ pickups + ghost loop + Movement sliders) that crashed 06:23.

## 0.5.19 — 2026-12-29

Adds saloon weapon/spell freedom, persistent freeze toggles and a repeating 20-each gift toggle.

### Added / changed

- **COMBAT → Weapons & Spells Anywhere (ON by default):** forces `BP_Player_Lobby_C.canUseWeapons = true`, `AC_PlayerItems.isInShootingRange = true`, `canUseSpells`, `canUseWepA`, `canUseWepB`, `canUseGrenades = true`; re-applied on the 150 ms cheat tick; originals saved per pawn and restored ON→OFF. Default ON so gun and spells work in the saloon at spawn; turning it OFF restores saloon limits.
- **PLAYERS → KEEP FROZEN: ON/OFF** (selected friend): ON applies `UO_Buff_PlayerFrozen_C` and re-applies every 2.4 s (buff lasts 3 s) from the 300 ms players tick; OFF calls `F_RemoveBuff_Server` for the frozen buff; auto-stops if the player leaves.
- **PLAYERS → FREEZE ALL: ON/OFF** team toggle: ON freezes every friend and re-applies every 2.4 s; OFF removes the frozen buff from every friend and stops refreshing.
- **PLAYERS → GIFT 20 EACH: ON/OFF** team toggle: amount changed **10 → 20** (20 Gold + 20 Souls + 20 Uranium per friend, 60 per friend, 3 ticks ~0.9 s); ON starts immediately and auto-repeats every 5 s under the 300-pickup world cap; at the cap it logs `giftAll auto waiting` at most every 8 s and resumes when pickups are collected; OFF stops future repeats (in-flight batch finishes). `lastUsed.giftAll` is set even if an auto attempt fails (e.g. during host level transition), so it retries on the next 5 s cooldown.
- `Players.lua` `addBuffTo(..., quiet)` suppresses refresh log spam; `removeBuffFrom` added. `buildState`/`state` include `freezeAll`, `giftAll`, `giftCount`; player entries include `freezeHeld`. `resetAll` clears freeze holds/toggles and the gift toggle.
- `main.lua`: COMBAT tab now 10 toggles (2 columns, still fits above ACTIONS); PLAYERS tab shows KEEP FROZEN/FREEZE ALL/GIFT 20 EACH ON-OFF buttons; README/site/README-FIRST updated.

### Verified live (v0.5.19 dev build + DevTest, co-op as GUEST, 2026-12-29 06:10–06:17 local)

- **Startup/syntax:** all 18 scripts pass `tools/check_lua.py`; `Outlaw Menu v0.5.19 loaded`.
- **Saloon weapons/spells (L_Lobby, friend present):** with the toggle default ON, `v04combat` showed `BP_Player_Lobby_C.canUseWeapons=true`, `AC_PlayerItems.isInShootingRange=true`; Q spawned `BP_Item_SpellCast_Voodoo_HealArea_C` (actors `0 → 1`, no "shooting range" message); LMB equipped `BP_Item_Winchester_C`. Earlier manual-field test produced a real muzzle flash in the saloon with the same fields. `cheat:weaponsAnywhere` OFF → `canUseWeapons=false` + `BP_Item_Empty_C`; ON again → `true`.
- **KEEP FROZEN:** `playeract:freezeHold` ON for friend speidgames → `freezeHold ON ... applied=true`; `BP_Manager_Buffs_C.BuffList` `Items=<array n=1>` after ~3 s and still `n=1` after ~8 s (refresh works past the 3 s buff); toggle OFF → `freezeHold OFF ... removed=true`, Items `n=0`.
- **FREEZE ALL toggle:** `playerteam:freezeAll` → `freezeAll toggle ON frozen=1 failed=0 (reapplies every 2.4 s)`; Items `n=1` after ~8 s; OFF → `freezeAll toggle OFF removed=1`, Items `n=0`.
- **GIFT 20 EACH toggle:** in `L_Map_Desert` (friends Kubaben, KunilingusMaximus): ON → `[Players] giftAll start friends=2 each gold=20 souls=20 uranium=20 batch=8/type/tick` → `complete spawned=120 failed=0 elapsed=0.9s ... g=20 s=20 u=20`; auto-repeat ~5 s later `start friends=1 ...` → `complete spawned=60 ... KunilingusMaximus g=20 s=20 u=20`; another repeat followed; OFF → `giftAll toggle OFF` and no further starts (in-flight batch completed). During the host's lobby→mission transition one auto attempt logged `giftAll auto start failed: No friends could receive gifts.` and did not crash; 300-pickup cap was not reached in this short test.
- **UI:** screenshots `%TEMP%\ffw-v0519-players.png` (KEEP FROZEN: OFF, FREEZE ALL: OFF, GIFT 20 EACH: OFF, 3-column action grid, 2×4 team grid) and `%TEMP%\ffw-v0519-combat.png` (10 toggles incl. `Weapons & Spells Anywhere: ON`, ACTIONS below) verified at 2560×1440.
- **Not live-tested:** 300-pickup cap refusal live, host (non-guest) saloon, friend-side visual confirmation of persistent freeze (checked via replicated BuffList count).

## 0.5.18 — 2026-12-29

Fixes the menu staying open / glitching when the host starts a mission.

### Fixed

- **Stuck/duplicated menu overlay across level travel:** the game's `PlayerController` survives a lobby → mission transition, and UMG hosts created with `WidgetBlueprintLibrary.Create(controller, class, controller)` are owned by it. `CanvasView.Renderer:hide(abandon=true)` skipped `SetVisibility(2)`/`RemoveFromParent` when the world/controller changed, leaving the old overlay on screen permanently (closing the menu only hid the new host, and hotkey toggles opened additional hosts while the stale one stayed).
  - `CanvasView.lua`: `Renderer:hide` now always sets visibility 2 and removes a valid host, even when `abandon` is true (stale controller/world).
  - `MousePanel.lua`: abandoned hide now also hides every valid button host.
  - `main.lua`: the 500 ms `updateVisible` loop checks `renderer:isCurrent()`; on a controller/world mismatch it logs `world/controller changed while menu open: menu closed`, clears `S.visible`/capture state, and calls `renderer:discard(true)` (which detaches the old host and releases the shared cursor/UI input lock).
- `VERSION = '0.5.18'`; docs/site/README-FIRST updated.

### Verified live (v0.5.18 dev build + DevTest, co-op as GUEST, 2026-12-29 05:37–05:39 local)

- **Host mission start with menu open:** log `05:37:56 world/controller changed while menu open: menu closed`; screenshot `%TEMP%\ffw-v0518-transition.png` shows the normal game HUD with no leftover menu overlay; cursor/input usable for gameplay.
- **Reopen/close after discard:** Insert/F8 opened a fresh menu (`%TEMP%\ffw-v0518-open.png`, PLAYERS tab, 2 players, `41 (you)`) and closed cleanly (`%TEMP%\ffw-v0518-closed.png`).
- **5 s gift-all cooldown live (from the same session):** `05:38:38` giftAll started/completed (30 pickups at Masimus); `05:38:42` click was rejected by cooldown; `05:38:44` started/completed again. 300-pickup cap was not reached in this short test.
- **Lua syntax:** all 18 scripts pass `tools/check_lua.py`.

## 0.5.17 — 2026-12-29

Stability update after the user's 05:12 crash while toggling features and spamming PLAYERS actions.

### Added

- **Crash journal & report:** `Util.lua` `U.setJournal(path)` appends every `[OutlawMenu]` log line to `ue4ss/Mods/OutlawMenu/actions.log`. `main.lua` rotates it to `actions-prev.log` each launch, finds the newest `ue4ss/crash_*.dmp` (`io.popen dir /b /o-d`), compares it with `last-crash.txt`, and on a newer dump logs `CRASH: previous session left a UE4SS crash dump: <file>` plus the last 25 `actions-prev.log` lines prefixed `CRASH:`. Without a new dump it logs `journal: no new UE4SS crash dump since previous launch (latest ...)`.
- **Action log fix:** `playerAction` lines now log `value=<action> target=<key>` (previously `value=table: 0x...`).

### Changed (crash/load reduction)

- `Players.lua`: `giftAll` cooldown 2 s → **5 s**; `GIFT_ALL_MAX_WORLD_PICKUPS = 300` — before starting, counts `BP_Pickable_Gold_C` / `BP_Pickable_Soul_C` / `BP_Pickable_Fuel_C` via `FindAllOf`; at/over 300 it logs `giftAll blocked: N pickup actors already in world (limit 300)` and refuses with "Too many pickups on the ground (N). Collect some before gifting again."
- `main.lua`: menu refresh loop 250 ms → **500 ms**; spell/ammo `fastTick` loop 16 ms → **33 ms**; ESP overlay checks `Aimbot.espEnabled()` instead of calling `aimbot.state()` every 100 ms; per-frame combat/attach loop skips `Noclip.updateCombat` / `Players.attachTick` unless active.
- `DropLoop.lua`: `M.tick` returns before `context()` when inactive and no tracked pickups (was doing controller/pawn/playerState lookups 20×/s while idle).
- `Noclip.lua`: `updateBoost` probes freecam state at 5×/s while boost is inactive (was every 50 ms with a full controller/pawn/PlayerState/`FindFirstOf('BP_Freecam_C')` lookup); full 50 ms cadence resumes when a freecam is active/boosted.
- `Aimbot.lua`: added `A.espEnabled()`.

### Crash investigation (2026-12-29 05:12)

- Crash dump `ue4ss/crash_2026_12_29_05_12_38.3569781.dmp` (38 MB): access violation `0xc0000005` at `UE4SS.dll+0xc77550` (Lua table lookup path, corrupted table/key pointer; stack shows Lua VM frames), 1.4 s after `spawned joker jokerCdrAcid at Пиво`. Earlier dumps at 03:54 / 04:21 were also inside UE4SS's Lua runtime.
- Session activity before the crash: `noSpellCd`, `freezeAi` (on/off), `rapidFire`, `infiniteAmmo`, `infiniteDash`, `selfRevive`, `autoHeal`, `autoRevive`, combat noclip (on/off), 14 successful `giftAll` drops (~840 pickup actors), two boss spawns (`F_Activate_Location_Server`), gift pack, Joker spawn; menu was open. v0.5.17 limits pickup buildup (cap + cooldown) and cuts idle polling, and records the last actions for future dumps; it does not patch UE4SS itself.

### Verified live (v0.5.17 dev build + DevTest, solo, 2026-12-29 05:20–05:23 local)

- Lua syntax: all 18 scripts pass `tools/check_lua.py`; startup `Outlaw Menu v0.5.17 loaded: 14 tabs ...`.
- First launch on the new build: `session start v0.5.17 ...`; `CRASH: previous session left a UE4SS crash dump: crash_2026_12_29_05_12_38.3569781.dmp`; `CRASH: no previous Outlaw Menu action journal was available`; wrote `last-crash.txt`.
- Second launch: `journal: no new UE4SS crash dump since previous launch (latest crash_2026_12_29_05_12_38.3569781.dmp)`; earlier `actions.log` rotated to `actions-prev.log`; actions (`toggleCheat`, `playerTeam`, `playerAction`) appended to `actions.log` including module results.
- Simulated newer dump (`crash_2026_12_29_05_25_00.0000000.dmp` copied for the test, then removed): startup logged `CRASH: last Outlaw Menu activity before crash (25 lines):` with the previous session's last action/journal lines.
- `playerteam:giftAll` solo: `No friends could receive gifts.`; second click 2 s later: `Please wait 2.9 s before using that again.` (5 s cooldown works); pickup counter executed without error.
- Not re-tested live in co-op after these changes: 300-pickup cap refusal with friends, attach/combat noclip/noclip boost/idle loop behavior in a mission, and gift-10 completion (unchanged since v0.5.16 live verification).

## 0.5.16 — 2026-12-29

Changes the PLAYERS team gift from **GIFT 500 EACH ALL** to **GIFT 10 EACH ALL**: **10 Gold + 10 Souls + 10 Uranium pickups at every friend** (30 per friend). v0.5.15 (auto smart aim / auto shoot / sentry turret) was removed before release and is not present; v0.5.16 is based on clean v0.5.14.

### Changed

- `Players.lua`: `GIFT_ALL_COUNT = 10` (was 500); team `giftAll` still queues the batched job and pulses 8 pickups per type per friend per 300 ms tick, so 10 each finishes in two ticks (~0.6 s). Spiral placement (80–170 cm), progress line, re-click guard, RESET ALL cancel, skip/stop logging unchanged.
- `main.lua`: button label `GIFT 10 EACH ALL`; PLAYERS bottom hint says 10 Gold / 10 Souls / 10 Uranium per friend. `VERSION = '0.5.16'`.
- README / REFERENCE / AGENTS / TESTING / `docs/index.html` / `release/README-FIRST.txt` updated; ATTACH TO PLAYER / DETACH and all other v0.5.14 features unchanged.

### Verified live (v0.5.16 dev build + DevTest, co-op as GUEST, 2026-12-29 05:01 local)

- **Lua syntax:** all 18 scripts pass `tools/check_lua.py`; startup `Outlaw Menu v0.5.16 loaded: 14 tabs ...`.
- **3 players (local 41 guest; Nev, PeterB):** `playerteam:giftAll` → `[Players] giftAll start friends=2 each gold=10 souls=10 uranium=10 batch=8/type/tick`; 0.6 s later `[Players] giftAll complete spawned=60 failed=0 elapsed=0.6s Nev g=10 s=10 u=10 failed=0; PeterB g=10 s=10 u=10 failed=0`; game stable, no errors.
- **UI:** screenshot `%TEMP%\ffw-v0516-gift10.png` shows `GIFT 10 EACH ALL` and `ATTACH TO PLAYER`/`DETACH` in the PLAYERS team grid and the updated 10-each hint.

## 0.5.14 — 2026-12-29

Adds **ATTACH TO PLAYER / DETACH** to the PLAYERS tab: stand on top of a selected friend's head and follow them at all times while still looking around and shooting.

### Added

- `Players.lua`: `attach` / `detach` player actions. ATTACH TO PLAYER rejects self/downed targets, saves collision + movement state, puts the local pawn in **Flying mode (5)** with capsule/actor collision off, `GravityScale`/`JumpZVelocity` zeroed and `MaxFlySpeed` 0, then on every rendered frame sets the local pawn to the target's location + target capsule half-height + own capsule half-height + 4 cm (golden head offset; 164 cm in the live test). Rotation/controller look is untouched so mouse aim, weapons and spells keep working. Target pawn is re-checked every 0.3 s; if the target is gone/down >1 s or the local pawn changes, it auto-detaches and restores movement. Switching to another selected friend while attached retargets without restoring movement.
- DETACH (special-cased before target resolution, so it works even if the selected player left) / `resetAll` restore saved capsule+actor collision, movement mode (Flying -> saved walk), JumpZVelocity, GravityScale, JumpMaxCount, MaxFlySpeed, braking, and stop movement. Starting free-camera Noclip while attached is rejected; enabling free-camera or Combat Noclip detaches first.
- `main.lua`: ATTACH TO PLAYER and DETACH buttons in the last row of the 3×8 PLAYERS grid; attached hint (`Attached to <name> - close the menu to look around and shoot. Click DETACH to stop.`); `attachActive`/`attachTargetKey`/`attachTargetName` in Players state; `Players.attachTick` added to the existing per-frame loop (same driver as Combat Noclip, with 16 ms fallback); `REQUIRES` Noclip attached to Players for conflict handling. `VERSION = '0.5.14'`.
- Cooldowns: attach 0.8 s, detach 0.4 s. README / REFERENCE / AGENTS / TESTING / `docs/index.html` / `release/README-FIRST.txt` updated.

### Verified live (v0.5.14 dev build + DevTest, co-op as GUEST, 2026-12-29 04:35–04:37 local)

- **L_Map_Desert (3 players: local 41 guest, host + Ryder4Dead + one other):** `playeract:attach` → `[Players] attach ON target=...Ryder4Dead pawn=... mode=5 headOffset=164.0`; distance to Ryder4Dead went `5861 -> 164 cm`.
- **Follow:** `playeract:launch` moved Ryder4Dead to `(20982.5,-22696.0,1587.3)` (+280 cm); 3.3 s later distance stayed `164 cm` (local pawn followed).
- **Look / shoot:** focused game, moved mouse and held left click 350 ms → ammo dropped `10/113 -> 6/75`; screenshot `%TEMP%\ffw-attach-3.png` shows aiming down at Ryder4Dead's hat directly below; no errors.
- **Movement input:** held W for 0.5 s while attached; distance stayed `164 cm`.
- **Friend visibility:** user asked their friend, who confirmed they see the attached player on their head.
- **Detach:** `playeract:detach` → `attach detach from Ryder4Dead (manual)`; distance became `522 cm` after restoring walking/gravity.
- **UI:** screenshot `%TEMP%\ffw-v0514-attach.png` shows `ATTACH TO PLAYER` (row 7 col 2) and `DETACH` (row 7 col 3) fitting the 3×8 grid, with the attach hint in the bottom hint area.
- **Not live-tested:** target leaving/dying auto-detach and Noclip conflict paths (code paths/static only); long normal walking by the target (follow was verified with a server launch + held W).

## 0.5.13 — 2026-12-29

Turns the PLAYERS team action **GIFT GOLD TO ALL** into **GIFT 500 EACH ALL**: **500 Gold + 500 Souls + 500 Uranium pickups at every friend** (1500 per friend), spawned in batches so the game stays stable.

### Changed

- `Players.lua` `actionGiftAll` now queues a batched job: for each friend with a live pawn it drops **500 `BP_Pickable_Gold_C` + 500 `BP_Pickable_Soul_C` + 500 `BP_Pickable_Fuel_C` (Uranium)** around them on a golden-angle spiral (radius 80–170 cm), 8 pickups per type per friend per 300 ms tick (~19 s per friend; 3 friends = 4500 pickups over ~19 s at 3× that rate). No single-frame flood of thousands of `F_SpawnActor_Server` calls.
- The job follows each friend's current position while their pawn is valid, falls back to the last valid position if not, and stops that friend with a log if no position is known. Local player leaving/menu reset cancels the job. `giftAllRemaining` is exposed to the menu state; left panel shows `Gift drop in progress: N pickups left`; clicking again while running returns `Gift drop already in progress (N pickups left)`; RESET ALL CHEATS cancels it.
- Button label changed from `GIFT GOLD TO ALL` to `GIFT 500 EACH ALL`; PLAYERS bottom hint documents the 500 each drop. `VERSION = '0.5.13'`.
- Fixed a Lua forward-reference bug found on the first live run: `GIFT_ALL_COUNT` / `GIFT_ALL_TYPES` / `GIFT_ALL_BATCH` were declared below `giftAllRemaining`, which made the first pump tick error (`giftAll pump failed: attempt to index a nil value`); constants moved above the helper.
- README / `docs/REFERENCE.md` / AGENTS / TESTING / `docs/index.html` / `release/README-FIRST.txt` updated.

### Verified live (v0.5.13 dev build + DevTest, co-op as GUEST, 2026-12-29 04:27–04:28 local)

- **Lua syntax:** all 18 scripts pass `tools/check_lua.py`; startup `Outlaw Menu v0.5.13 loaded: 14 tabs, ... players ...`.
- **L_Map_Desert (4 players):** first attempt before the fix logged `giftAll start friends=3 ...` then `giftAll pump failed: attempt to index a nil value` (caught, game stayed alive).
- **L_Map_Redwood (2 players: host Ces1lly0, local guest 41):** `playerteam:giftAll` → `giftAll start friends=1 each gold=500 souls=500 uranium=500 batch=8/type/tick`; 19.3 s later `giftAll complete spawned=1500 failed=0 elapsed=19.3s Ces1lly0 g=500 s=500 u=500 failed=0`; game stayed alive with no `ERROR` lines. Post-run actor scan: `BP_Pickable_Gold_C matched=537`, `BP_Pickable_Soul_C matched=51`, `BP_Pickable_Fuel_C matched=500` (liveActors=3667) — pickup actors for all three types present (some already collected/moved).
- **UI:** 2560×1440 screenshot `%TEMP%\ffw-v0513-gift.png` shows `GIFT 500 EACH ALL` fitting in the team grid and the message bar `Gift drop started at 1 friend: 500 Gold, 500 Souls and 500 Uranium each (batched).`
- **Not live-tested:** 3-friend / 4500-pickup job in one click (same code path per target; 1-friend job verified).

## 0.5.12 — 2026-12-29

Expands the **PLAYERS** tab with player buffs, more pranks/gifts and more team controls; live-verified as a guest in 4-player co-op sessions. Source on GitHub `main`; packaged as GitHub Release `v0.5.12`.

### New / changed — PLAYERS tab (`Players.lua`, `main.lua`)

- **Player buffs** via own-PS `F_AddBuff_Server(TargetPawn, ownPawn, UO_Buff_*_C)` and `F_RemoveBuff_Server(TargetPawn, BuffClass)`:
  - **FREEZE (3s)** — `UO_Buff_PlayerFrozen_C` (ice material; replicated `BP_Manager_Buffs_C.BuffList.Items` went `n=0 -> n=1` on the guest).
  - **LOW GRAVITY (3.5s)** — `UO_Buff_LowGravityField_C`.
  - **SPEED BOOST (1s, Speed 1024)** — `UO_Buff_Speed_VeryFast_Lasting_C`.
  - **VOODOO CURSE (10s)** — `UO_Buff_Voodoo_C`.
  - **SHROOM TRIP (1s)** — `UO_Buff_Shroom_C`.
  - **CLEAR BUFFS** — removes the five player buffs from the target (`removed=5 errors=none` live).
- **New pranks / gifts:**
  - **BIG BONK -50** — `F_DamageActor_Server` with 50 (the game caps per-hit damage around 25; a 9999 test only removed 25 HP).
  - **SPIN 180** — `F_SetActorRot_Server(TargetPawn, yaw + 180)`.
  - **DROP URANIUM** — 3 `BP_Pickable_Fuel_C` pickups around the target.
  - **GIFT PACK** — 2× Gold + 2× Souls + 2× Uranium pickups plus the selected Joker pickup (mission only).
  - **SPAWN BOSS ON PLAYER (mission)** — own PS `F_Activate_Location_Server(Target=live BP_BossSpawner_C, Location=target position, Owner=ownPawn, 0, nil)` (fallback `F_Activate_Server`).
  - **EXPLOSION FX** — `F_Explosion_Server(FName('explosionIce2_BreakFreeze_Large'), targetPos, ownPawn)` (name from `UO_Buff_FrozenShatter_C.shatterExplosionName`).
- **Team controls (8 buttons):** AUTO REVIVE, AUTO HEAL, REVIVE ALL, HEAL ALL, BRING ALL TO ME, **FREEZE ALL (PRANK)**, **GIFT GOLD TO ALL**, **CLEAR BUFFS ALL**. Team actions now log their counts.
- **UI:** PLAYERS right panel is a **3-column × 8-row grid** (22 buttons, font 10, 32 px high); left panel = player rows + 2×4 TEAM grid; verified at 2560×1440.
- **Safety / limits:** `locationOf()` rejects `(0, 0, *)` and out-of-range positions after `LAUNCH ALL` sent two friends to the map origin when their pawns briefly read `(0, 0, 0)`. **Removed after live tests:** `PUSH` (`F_AddImpulse_Server` produced no pawn movement), `KNOCK OUT` (9999 damage only removed ~25 HP), `LAUNCH ALL` (origin bug). Cooldowns added for every new action (spin 0.4 s; freeze/low gravity/speed/shroom 1 s; voodoo/gift/explosion 1.5 s; boss 3 s; freeze/gift/clear-buffs-all 2 s).
- `VERSION = '0.5.12'`; README / `docs/REFERENCE.md` / AGENTS / DEVELOPING / TESTING / `docs/index.html` / `release/README-FIRST.txt` updated.

### Verified live (v0.5.12 dev build + DevTest, co-op as GUEST, 2026-12-29 04:09–04:21 local)

- **Lua syntax:** all 18 `OutlawMenu/Scripts/*.lua` + `tools/DevTest.lua` pass `tools/check_lua.py`.
- **Startup:** `Outlaw Menu v0.5.12 loaded: 14 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.`; no module load errors.
- **L_Map_Desert (4 players: Cucumis, Vicora, xBLACKxFEETx, local 41):** `buff frozen/lowGravity/speedBoost/voodoo/shroom applied to Cucumis via F_AddBuff_Server (pawn:ok)`; `BP_Manager_Buffs_C.BuffList` Items `n=0 -> n=1` immediately after single freeze and `n=2` with two active buffs (replicated to guest); `clear buffs Cucumis removed=5 errors=none`; `explosion FX ... at Cucumis`; `boss spawner activated on Cucumis via location:ok`; `spin Cucumis yaw=335`; `dropped 3 Uranium at Cucumis`; `gift pack at Cucumis: gold=2 souls=2 uranium=2, Joker "ACID MASTERY"`; `bonk Vant_vortex`/`bonk Cucumis -10 hp`; auto-heal (user toggled ON) healed `xBLACKxFEETx +7` repeatedly while damaged.
- **L_Lobby (3 players: Masimus, Mifidron, local 41):** user + DevTest exercised BONK -10, GIFT PACK (×5, `gold=2 souls=2 uranium=2`), EXPLOSION FX, SHROOM TRIP, VOODOO CURSE, DROP SOULS/GOLD/URANIUM, FREEZE (BuffList `n=2`), CLEAR BUFFS (`removed=5`), BRING ALL TO ME (`move bringAll Masimus at (418.8,10725.8,174.0)`, `Mifidron at (505.9,10703.2,174.0)`); PLAYERS tab screenshot at 2560×1440 shows all 22 actions + 8 team buttons readable.
- **Negative results / fixes:** `PUSH` moved nothing; `KNOCK OUT` 9999 dmg only removed 25 HP (auto-heal +25); `LAUNCH ALL` read two pawns as `(0,0,0)` and sent them to `(0,0,280)` (pawns recovered) → removed + origin guard added; `BRING ALL` after the guard moved both friends to valid points.
- **Cleanup:** live `OutlawMenu` replaced with clean v0.5.12 (18 scripts, no DevTest/test-command/config; clean v0.5.11 backup at `%TEMP%\ffw-mod-clean-v0511`); saves backed up to `%TEMP%\ffw-save-pre-v0512` and left as played; running game left open.

## 0.5.11 — 2026-12-29

Adds the **PLAYERS** tab (14th tab): co-op session player list and player-targeted actions plus team toggles, all through Server RPCs on your own PlayerState so the host processes them and everyone sees the result. Live-verified as a guest in several friends' missions. Source on GitHub `main`; packaged as GitHub Release `v0.5.11`.

### New — PLAYERS tab (`OutlawMenu/Scripts/Players.lua`, 18th mod script)

- **Player list:** everyone in the session with name (`BP_PlayerState_C:GetPlayerName()`), local/host marker, health / max health, shield, status (Alive / In saloon / DOWN - ghost / No pawn yet) and distance from you. Source: `FindAllOf('BP_PlayerState_C')` (fallback `BP_GameState_C.PlayerArray`), linked to `BP_Player_C` / `BP_Player_Lobby_C` / `BP_PlayerGhost_C` via `localPlayerState` / `PlayerState` fields. Click a name to select.
- **Player actions** (selected friend; Server RPCs on your own PlayerState, processed by the session host):
  - **TELEPORT TO PLAYER** — moves you next to them via the Teleport module (`F_TeleportPlayer_OwningClient`); live distance 48780 → 208 cm.
  - **BRING PLAYER TO ME** — `F_SetActorLocRot_Server(friendPawn, point in front of you, rot)`; live host moved 140 cm in front.
  - **HEAL TO FULL** — `F_HealPlayer_Server(targetPS, amount, ownPS, true)`; live healed a damaged host (+20, +76).
  - **REVIVE PLAYER** — `F_RevivePlayer(ghost)` Server RPC on your own PS with `BP_PlayerGhost_C:F_Revive_Server()` fallback; live revived a downed host in ~0.3 s.
  - **DROP GOLD / DROP SOULS** — `F_SpawnActor_Server(BP_Pickable_Gold_C / BP_Pickable_Soul_C, 3 pickups around target, ownPawn, 0)`; live pickups appeared in the mission.
  - **DROP SELECTED JOKER** — `F_SpawnJoker_Server` at the target using the Joker selected in the JOKERS tab; live spawned "ACID MASTERY" at the host.
  - **SPAWN PROP ON PLAYER** — `F_SpawnActor_Server` with the prop selected in PROPS (default Chair); live Chair appeared on the host.
  - **LAUNCH PLAYER UP (PRANK)** — `F_SetActorLocRot_Server(friendPawn, target + 280 Z, rot)`; live moved the target up on both sides.
  - **BONK (PRANK -10 HP)** — `F_DamageActor_Server(friendPawn, 10, ownPawn, BP_DamageType_Melee_C, 0, sourceLocation)`; live host health 130 → 114.7.
- **Team controls:** **AUTO REVIVE: ON/OFF** (auto-revives any downed friend; live guest confirmed: downed 04:04:58.79 → attempt 04:04:58.93 → alive 04:04:59.24, `revives=1`), **AUTO HEAL: ON/OFF** (heals damaged friends every 2 s; live 120 → 130), **REVIVE ALL**, **HEAL ALL**, **BRING ALL TO ME**.
- **Cooldowns:** teleport 0.5 s, bring/heal/drop/prop 0.8 s, revive 0.6 s, Joker 2 s, launch 2 s, bonk 1.25 s, revive/heal all 1 s, bring all 1.5 s. Added after six rapid LAUNCH clicks in 3 s crashed the game (`crash_2026_12_29_03_54_47`); launch height lowered to +280 cm.
- **Runtime/wiring:** `Players.tick()` every 300 ms in `main.lua` (verifies revive requests, runs auto toggles; cheap no-op when OFF and nothing pending); `Players.resetAll()` called from RESET ALL CHEATS (auto toggles OFF, cooldowns cleared). `VERSION = '0.5.11'`; startup log `14 tabs, ..., players, teleport, ...`.
- **Menu/UI:** 14-tab bar (font 10 at 980 px); PLAYERS tab = left player list + TEAM controls, right selected-player info + 10 action buttons; no extra friends-only warning (the existing single SETTINGS/ABOUT note remains).
- **Docs/site:** README (14 tabs, PLAYERS row), `docs/REFERENCE.md` PLAYERS section (RPC table, limits, live results), AGENTS/DEVELOPING/TESTING, `docs/index.html` tab list + footer v0.5.11. `release/README-FIRST.txt` updated to v0.5.11.

### Verified live (v0.5.11 dev build, co-op as GUEST in friends' missions, 2026-12-29 03:52–04:06 local)

- **Lua syntax:** all 18 `OutlawMenu/Scripts/*.lua` + `tools/DevTest.lua` pass `tools/check_lua.py`.
- **Startup:** `Outlaw Menu v0.5.11 loaded: 14 tabs, cheats, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.`; no module load errors.
- **Player list:** 2–3 players with real names (`41`, `In the middle of smt`, `Clover`, `NinjaJson`, `Vant_vortex`), hp/distance updates; `GetPlayerName()` and `GetPawn()` both work (`PlayerArray` count 2–3).
- **Actions live (as guest):** BRING (target moved 140 cm in front), LAUNCH (target Z +340→1555 in the spam test; +280 after change), TELEPORT TO PLAYER (distance 48780 → 208 cm), DROP GOLD (3 pickups; `BP_Pickable_Gold_C` live), DROP SOULS (`BP_Pickable_Soul_C` live), SPAWN PROP (Chair live), SPAWN JOKER ("ACID MASTERY" at host), BONK (host 130 → 114.7), HEAL (+20/+76), AUTO HEAL (bonk to 120 → auto-heal → 130/130, `heals=2`), AUTO REVIVE (host downed → attempt → confirmed alive in 0.3 s, `revives=1`).
- **Co-op roles:** tested as guest only (`isHost=false`; host-side PLAYERS use not separately live-tested). `F_RevivePlayer` on the target PS logs `No owning connection for actor ... will not be processed`; own-PS call works.
- **Known issue / crash:** rapid LAUNCH spam crashed the game at 03:54:47; cooldowns + lower launch height added afterwards (verified in next session: actions rate-limited; no crash during heal/auto-revive/bonk tests).
- **Cleanup:** live `OutlawMenu` folder replaced with the clean v0.5.11 scripts (18 scripts, no `DevTest.lua`, `test-command.txt` or `config.txt`; previous clean v0.5.7 backed up at `%TEMP%\ffw-mod-live-clean-v057-0346`); saves backed up to `%TEMP%\ffw-save-pre-v0511b` and left as played (not restored); the user's running game was left open.

## Website — 2026-12-29

Simplified the GitHub Pages site (`docs/`) for fast loads. Docs-only change; mod source stays v0.5.10.

- Replaced the multi-section animated page (`docs/index.html` + `styles.css` + `script.js`) with **one self-contained static `index.html`** (~7.5 KB): inline CSS, system fonts, no JavaScript, no animations/transitions/box-shadows/gradients, no external CSS/JS/fonts.
- Kept it short: intro + Download/GitHub/Nexus/Reference buttons, one hero screenshot (68 KB WebP), plain 13-row tab list, three lazy 8–10 KB thumbnails, 3-step install, short About with the one-line friends-only note, footer.
- Deleted `docs/styles.css`, `docs/script.js`, and 7 unused WebP copies (`site-img/tab-{about,combat,mission,jokers}.webp`, `site-img/thumbs/tab-{about,jokers,resources}.webp`); kept only images used by the page, README and REFERENCE (`tab-resources.webp`, `mission-esp.webp`, `menu-aimbot.webp`, 3 thumbs).
- `AGENTS.md`, `docs/DEVELOPING.md` updated for the single-file site.

### Verified locally (headless Chromium, 2026-12-29)

- 0 `<script>`, 0 stylesheet links, 0 `animation`/`transition`/`@keyframes`/`box-shadow`/`gradient`/`filter` refs in the 28 inline CSS rules; `scroll-behavior: auto`.
- Resources: HTML 7.5 KB + 4 images = 68.5 + 8.8 + 9.6 + 10.0 KB (~104 KB total; no CSS/JS files). DOMContentLoaded ~16 ms locally.
- Desktop 1365×768 and mobile 390×844 render cleanly, no horizontal overflow (0 px), all 4 sections + 13 tab rows, all links correct.

## 0.5.10 — 2026-12-29

**Co-op with friends is supported again as host or guest** (reversing the v0.5.8 host-only gate), plus a README/docs cleanup. Published as **GitHub Release `v0.5.10`** (WithUE4SS + ModOnly zips + `SHA256SUMS.txt`) and source on `main`; not uploaded to Nexus (Nexus latest remains v0.5.7).

### Changed

- **Co-op with friends — host or guest:**
  - **Drop Loop (`DropLoop.lua`):** removed the `isHostPlayer` guest block from `missionReady` and the guest branch in `toggleLoop`; the loop now runs in any mission, host or guest (spawn RPCs go to the session host). `state()` returns `friendsOnly = true` and `isHost` for diagnostics (replaces `hostOnly` / `guestBlocked`).
  - **God Mode (`Cheats.lua`):** removed the `isHostPlayer` guest gate from `toggleAvailability('god')` and `applyGod`, and the auto-off branch in `tick`; added `C.isGodModeOn()`.
  - **Self Revive (`SelfRevive.lua`):** `godModeActive()` uses `Cheats.isGodModeOn`; while God Mode is ON the automatic revive also runs as a co-op safety net (`tick` returns early only when neither Self Revive nor God Mode is on); `state()` adds `godSafety`.
  - **Friends-only note:** one small line in SETTINGS -> CLIENT-SIDE / CO-OP ("In online games, use it only with friends in their lobby.") and ABOUT ("Play offline or co-op with friends - only in friends' lobbies online."); no per-tab warnings.
  - `VERSION = '0.5.10'`; DevTest `dropstate` logs `friendsOnly=`, `selfrevive` state logs `godSafety=`.
- **README simplified (~70 KB -> ~6 KB):** the front page is now title/hero, quick facts, 13-tab feature table, install, controls, co-op note, two screenshots, docs links, credits/license. The old detailed sections (per-tab feature notes, "How each feature works", limitations, troubleshooting, save safety, screenshot gallery) moved (with co-op wording fixes) to **`docs/REFERENCE.md`** (~63 KB).
- **Docs:** `AGENTS.md`, `docs/DEVELOPING.md`, `docs/TESTING.md` updated for co-op host/guest, `docs/REFERENCE.md`, new `godSafety`/`friendsOnly` state fields and the README split.
- **Website (`docs/index.html`):** hero lead, float card ("Co-op with friends"), MISSION card, install step 3, About and footer now say co-op with friends / friends' lobbies (site stays static-first; no CSS/JS changes).

### Release build (2026-12-29)

- `tools/build-release.ps1 -SkipDesktop`: all checks PASS — full/modonly mod files match source (20 files, 17 scripts, no DevTest/config/log/crash), docs + `docs/REFERENCE.md` match source, installer scripts match, WithUE4SS loader core matches vendor UE4SS core (18 files); ModOnly has no UE4SS.dll/dwmapi.dll, WithUE4SS has both.
- `release/README-FIRST.txt` updated to v0.5.10 (13 tabs, co-op host/guest, automatic Self Revive, ABOUT tab, `docs\REFERENCE.md`, friends-only note).
- `OutlawMenu-v0.5.10-ModOnly.zip` — 13,007,678 bytes, SHA-256 `7CBCA172330422AE3E73495EA38EB7E19DD1C547580433890973D49FE2094E6B`.
- `OutlawMenu-v0.5.10-WithUE4SS.zip` — 21,748,129 bytes, SHA-256 `0EAF9DC3609E58A3593D5E7B2CA917FC56283B4C762035089171E917ED637F75`.
- Both zips pass `zipfile.testzip()`; 20 mod entries / 17 scripts, `enabled.txt`, `OutlawMenu-Docs/docs/REFERENCE.md` present.

### Verified live (v0.5.10 dev build + DevTest, offline Woodlands, 2026-12-29 03:26–03:36 local)

- **Lua syntax:** all 17 `OutlawMenu/Scripts/*.lua` + `tools/DevTest.lua` pass `tools/check_lua.py`.
- **Startup:** `Outlaw Menu v0.5.10 loaded: 13 tabs, ...`; no `[OutlawMenu] ERROR`.
- **Saloon:** `STATE cheats` — `god:off` available; `STATE selfrevive ... enabled=false auto=true godSafety=false`; `dropstate ... inMission=false isHost=true friendsOnly=true`; `cheat:god` -> ON (`god:on`), `STATE selfrevive ... godSafety=true`.
- **Mission (Woodlands, God Mode ON + Self Revive toggle OFF):** `STATE selfrevive enabled=false auto=true godSafety=true inMission=true`; forced death -> `[SelfRevive] auto revived #1; health restored; protection=false` (safety revive) -> `revives=1`.
- **Drop Loop (same mission):** `droptoggle` ON (`ok=true`, loop ON items=Gold every=0.30s) -> 10 dropped in ~3 s, 0 failed; OFF at 16 dropped (16 gold, 15 pulled); `dropstate` `isHost=true friendsOnly=true`, no guest block.
- **Self Revive toggle:** God Mode OFF -> `selfrevive` ON; forced death -> `[SelfRevive] auto revived #2; health restored; protection=true`, 3 s protection ended; `resetcheats` -> all toggles off, `revives=0`.
- **Cleanup:** live mod folder restored to clean v0.5.7 (20 files, 17 scripts, no DevTest/test-command/config); saves restored (`.save` sha256 e47a7121..., `.bak` ce9dbc86...); game closed.

## 0.5.9 — 2026-12-29

Adds the **ABOUT** tab (13th tab) and a **GitHub Pages website**. Source update on GitHub (`main`) only — not packaged as a release archive, not uploaded to Nexus; the latest packaged release is still v0.5.7.

### New

- **ABOUT tab (13th tab, `main.lua`):** a two-column page showing
  - the mod summary (`OUTLAW MENU` — an all-in-one 13-tab mod menu for Far Far West 0.4.0.2, made for fun and to test what AI can build);
  - the **MADE WITH AI** note: everything (mod code, docs, menu) was built with AI using **DeepSeek** (DeepSeek Harness, DeepSeek V4.1-Flash) and **OMP** (the coding agent harness);
  - **LINKS**: GitHub `github.com/jlaiii/far-far-west-outlaw-menu`, website `jlaiii.github.io/far-far-west-outlaw-menu`, author `jlaiii - github.com/jlaiii`;
  - **PROJECT** (GitHub/MIT source, GitHub Pages site, 13 tabs) and a **FAN PROJECT / DISCLAIMER** (not affiliated with Evil Raptor, Fireshine Games, Nexus Mods or DeepSeek; offline / own hosted session only).
  - `TAB_ORDER` gained `{ id = 'about', label = 'ABOUT' }`; the tab bar auto-sizes (69 px per tab at 980 px, font 11) and still fits one row at 2560×1440. The SETTINGS footer text now includes `About`. `VERSION` bumped to `0.5.9`; startup log says `13 tabs`.
- **GitHub Pages website** in `docs/` (source: `main` /docs, published at <https://jlaiii.github.io/far-far-west-outlaw-menu/>):
  - `docs/index.html`, `docs/styles.css`, `docs/script.js`, `docs/site-img/*.webp` (`site-img/thumbs/*.webp`), `docs/.nojekyll`.
  - Single-page dark site in the menu's palette (gold/bronze on ink): hero with gradient title + screenshot frame (pointer tilt on hover), static tab strip, 13 feature cards with one-shot scroll-reveal + spotlight hover, manual screenshot showcase (thumbnails or click image to advance), 3-step install guide with links to GitHub Releases / Nexus Mods / README, "Made with AI" (DeepSeek + OMP) section, footer, scroll progress bar, back-to-top, sticky nav with active-section highlight, mobile menu, `prefers-reduced-motion` support. No external JS/CSS dependencies.
  - **Performance pass 1** (user: "very laggy slow sluggish"): images converted to WebP — 1400×788 display copies (32–88 KB each) + 420×236 thumbnails (4–10 KB), gallery images loaded on demand via `data-src` (only the active image + next preload), total site images 2.5 MB → 435 KB and ~70% fewer decoded pixels per image; removed every `backdrop-filter` blur, blurred animated orbs, spinning conic gradient, h1 shimmer repaint, fixed masked grid background.
  - **Performance pass 2** (user: "still very like unoptimized"): made the site **static-first with zero continuous animations and zero timers** — removed the scrolling marquee (now a static tab strip), hero particles, floating frame/cards, pulse ring, button sheen, AI-card glow pulse and the auto-rotating gallery; only one-shot reveals/counters and interaction-triggered transitions (hover, pointer tilt/spotlight, thumbnail/click gallery) remain; scroll/tilt/spotlight are rAF-throttled. README embedded images now point at the small WebP derivates (`docs/site-img/*.webp`, 63–91 KB instead of 400–560 KB JPGs) so the GitHub repo page is lighter; CSS/JS cache-busted with `?v=2`.
  - `docs/screenshots/tab-about.jpg` (also published as `screenshots/tab-about.jpg` in the repo) captured live from the v0.5.9 dev build.
- **Repo metadata:** the GitHub repository About/description and homepage now point at the website; README top has a Website link and a "Made with AI" credit.

### Verified live (v0.5.9 dev build with DevTest + headless browser, 2026-12-29 02:50–03:05 local)

- **Lua syntax:** all 17 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` pass `tools/check_lua.py`.
- **ABOUT tab (offline saloon, dev build):** log `Outlaw Menu v0.5.9 loaded: 13 tabs, ...`; `tab:about` → `action tab value=about` / `DevTest tab activeTab=about`; `STATE menu activeTab=about visible=true moduleLoadErrors=none`; screenshot captured with the game focused at 2560×1440 (13 tab buttons fit the bar, ABOUT highlighted, all five panels readable) → `tab-about.jpg` (213,590 bytes).
- **Website:** served locally and opened in headless Chromium at desktop 1365×768 and mobile 390×844 — all sections render, gallery images load on demand (active + next), thumbnails/gallery/hero all display, gallery rotates, no horizontal overflow on mobile (`scrollWidth == innerWidth == 390`), counters animate, 0 console errors; site images total 435 KB (was 2.5 MB).
- **Clean up:** live mod folder restored to the clean v0.5.7 release (20 files, 17 scripts, no DevTest/test-command/config); game closed.

## 0.5.8 — 2026-12-29

Source update on GitHub (`main`) only — not packaged as a release archive, not uploaded to Nexus. Fixes three reported problems: the Mission Item Drop Loop getting a guest removed from a matchmade online session, God Mode half-applying as a guest ("regens my health but I can still be killed"), and Self Revive needing a YES/NO prompt instead of reviving automatically.

### Fixed

- **Mission Item Drop Loop is now offline / own hosted session only.** The loop spawns pickups through `BP_PlayerState_C.F_SpawnActor_Server`, a Server RPC. In v0.5.7 it also ran when the local player was a **guest in someone else's online lobby** (a matchmade EOS session joined from the title screen). In that case the spawn requests go to the other player's host and the game removes the guest from the session — the game log (`%LOCALAPPDATA%\FarFarWest\Saved\Logs\FarFarWest-backup-*.log`) showed `LogFFWNet: net client kick_received: ST_UI_Menu_KickReason The ban hammer has spoken!` at 01:16:22 followed by `UEngine::BroadcastNetworkFailure: FailureType = ConnectionLost` and a return to `L_Disconnected`; the session had joined a remote host at 01:13:48 (`[MP_Join] Client shadow session ... ConnectString=[EOS:...]`, `LoadMap: EOS:.../Game/Levels/L_Map_FarWest`). It was a server-side removal, not a client crash: the game log ends with a normal `RequestExit(0, UGameEngine::Tick.ViewportClosed)` / `Log file closed`, no crash dump was written and Windows recorded no Application Error for the game. (`ue4ss\UE4SS.log` of that session was overwritten by the next launch.)
  - `DropLoop.lua` now checks the local `BP_PlayerState_C.isHost` in `missionReady` (new `isHostPlayer` helper): offline play and your own hosted session have `isHost == true` and work as before; a guest has `isHost == false` and the loop is blocked. If `isHost` cannot be read, a valid `PlayerController.NetConnection` (present only for clients) is the fallback guest test.
  - In a guest session the MISSION panel shows `Item drops are offline / own hosted session only - you are a guest in someone else's online session.` instead of the drop status, the DROP LOOP button is disabled (item toggles / interval / amount stay usable for setting up), `toggleLoop()` returns `false` with that message and logs `[DropLoop] loop blocked: guest in another host's online session (offline / own hosted session only)`; no spawn RPC is sent. The same reason stops an active loop if the player stops being the host (`loop auto-stopped: ...`).
  - `DropLoop.state()` adds `hostOnly = true`, `isHost`, `guestBlocked`. `tools\DevTest.lua` `dropstate` logs `isHost=` and `guestBlocked=`, and new action-path commands `droptoggle`, `dropitem:<id>`, `dropamount:<n>`, `dropinterval:<delta>`, `dropamountadj:<delta>` exercise the MISSION panel actions through `runAfterAction`.
- **God Mode is now offline / own hosted session only — no more guest "health regenerates but I can still be killed".** The 2026-12-29 01:17–01:35 co-op session log showed the local player was a **guest** in matchmade EOS lobbies (`[MP_Join] Client shadow session`, `ConnectString=[EOS:...]`, old Self Revive `solo=false`): the tick kept topping up `playerHeal` (so health visibly regenerated) and wrote local `playerState.invincible = true`, but the host applies damage, so lethal hits still swapped the player to `BP_PlayerGhost_C`. `Cheats.lua` now uses the same `isHostPlayer(ctx)` test as `DropLoop.lua` (`BP_PlayerState_C.isHost`, fallback `PlayerController.NetConnection`):
  - `toggleAvailability('god', ctx)` returns `God Mode is offline / own hosted session only - you are a guest in someone else's online session (the host decides damage, so local invincibility cannot stop it).` for a guest; the COMBAT button is disabled and the main.lua COMBAT tab prints that reason under the note.
  - `applyGod(true, ctx)` refuses a guest instead of writing/healing; `setToggle('god', true)` returns the reason.
  - The cheat tick auto-disables God Mode (`toggleState.god.on = false`, clears local `invincible`) and logs `God Mode OFF: ...` if the player joins someone else's online session while it is ON.
  - Offline / own hosted sessions work as before: `invincible=true`, health and shield topped up every 150 ms tick.
- **Self Revive is now an automatic toggle — no YES/NO popup window (v0.5.0–v0.5.7 behaviour replaced).** The passive prompt overlay, the Y/N key routing and the solo time-dilation freeze were removed from `main.lua` and `SelfRevive.lua`. While **COMBAT → Self Revive: ON**, a lethal state (controller pawn is `BP_PlayerGhost_C`, or `playerHeal <= 0` in a mission with a live ghost found via `FindAllOf('BP_PlayerGhost_C')`) is revived immediately:
  - Calls the live ghost's `F_Revive_Server()` (0 args), restores `playerHeal` to `playerMaxHeal` and shield to max, applies 3 s `invincible` protection (unless God Mode holds it), and lets the mission continue. 0.5 s cooldown between auto revives; a failed revive is stored in `lastError` and not retried every tick.
  - `SelfRevive.state()` now reports `enabled`, `auto = true`, `revives`, `lastReviveAt`, `lastError`, `protectionRemaining`, `inMission`; toggle ON message: `Self Revive: ON. You are revived automatically when you would die (3 seconds protection).`
  - `tools\DevTest.lua`: `state` logs `auto=`, `revives=`, `lastError=`; `selfreviveyes`/`selfreviveno` now log that Self Revive is automatic (no prompt) instead of calling removed functions.
- `VERSION` bumped to `0.5.8`. README documents the host-only rule (Drop Loop and God Mode), the automatic Self Revive, troubleshooting entries for *"The ban hammer has spoken!"*, Self Revive and the greyed-out God Mode; the public developer/agent docs (`AGENTS.md`, `docs\DEVELOPING.md`, `docs\TESTING.md`) are updated in the same GitHub commit; the stale `screenshots/selfrevive-prompt.jpg` was removed.
- Not done on purpose: release zips were not rebuilt, Nexus was not touched, no GitHub release was created; built-in mission controls and Joker spawn are not gated yet (the mod's rule remains offline games or your own hosted session).
- Note for testers: the game's forced-death RPC `BP_Player_C:F_RequestDeath_Client` swaps to the ghost even with `invincible=true` (raw field or `F_SetGodmode(true)`) — it is not a valid test of normal damage negation. God Mode was verified against live boss/enemy damage instead.

### Verified live (v0.5.8 dev build with DevTest, 2026-12-29 01:54–02:21 local)

- **Lua syntax:** all 17 `OutlawMenu/Scripts/*.lua` and `tools/DevTest.lua` pass `tools/check_lua.py`.
- **God Mode (offline, Woodlands, `isHost=true`):** `cheat:god` ON → `invincible=true`, `playerHeal=130/130`; OFF → `invincible=false`. With a boss spawned and enemies actively attacking, health stayed 130/130 and the player stayed `BP_Player_C` for the whole 47 s God Mode window (02:19:47–02:20:34); after `resetcheats` (God Mode off) the same enemies killed the player within ~13 s (leaderboard, `playerHeal=0`).
- **God Mode guest path:** code path only — an offline session reports `isHost=true`; the disabled button/guest reason needs a real matchmade guest session to see live (same `isHostPlayer` test as DropLoop).
- **Self Revive (offline, Woodlands):** toggle ON → `STATE selfrevive available=true enabled=true auto=true revives=0`; `callfn:BP_Player_C:F_RequestDeath_Client` → 40 ms later `[SelfRevive] auto revived #1; health restored; protection=true`, new `BP_Player_C`, `playerHeal=130/130`, `invincible=true`; `[SelfRevive] 3s protection ended` at 3.0 s → `invincible=false`, mission continues; a real enemy kill at 02:19:16 was auto-revived (`auto revived #2`); `resetcheats` → `enabled=false revives=0`.
- **Drop Loop host guard:** `v06snap` in the offline mission reported `ps.isHost=true`; the guest block itself was not re-run live in this round (single offline client; code is the same `isHostPlayer` check).
- **Clean up:** live mod folder restored to the clean v0.5.7 release (20 files, 17 scripts, no DevTest/config/test-command); saves restored from `%TEMP%\ffw-save-pre-v058` (`.save` SHA-256 `309e9bb3251ece89540e76348f293ce5a58ddcd935258c2da812daee0a14783d`, `.save.bak` `0c7204bdf05d65ac10483267973b7bd2baf3093eb4a8253bfa8704051175245e`, matching the backup); game closed.

## 0.5.7 — 2026-12-29

Adds a **Mission Item Drop Loop** on the MISSION tab for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**. Published 2026-12-29 on [Nexus Mods](https://www.nexusmods.com/farfarwest/mods/153) and [GitHub](https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.7).

### New

- **Mission Item Drop Loop (MISSION tab, new bottom panel):** drops the three in-mission HUD pickups — **Gold**, **Souls** and **Uranium** — as real world pickup actors around the player and lets the game's own pickup logic collect them. Nothing is added straight to the counters.
  - **GOLD / SOULS / URANIUM** toggle buttons choose which pickup types the loop drops (any one item, two, or all three; default Gold only).
  - **DROP LOOP: ON/OFF** starts/stops the loop (mission only — disabled in the saloon). **Drop every** is adjustable from 0.10 s to 2.00 s in 0.05 s steps (default 0.30 s). **Amount per drop** is 1–10 (default 1) with **1 / 2 / 5 / 10** preset buttons.
  - Pickup actors used (verified live): `BP_Pickable_Gold_C` (`/Game/GPE/Assets/BP_Pickable_Gold`, +1 `pickedUpGolds`), `BP_Pickable_Soul_C` (`/Game/GPE/Assets/BP_Pickable_Soul`, +1 `pickedUpSouls`) and `BP_Pickable_Fuel_C` (`/Game/GPE/Assets/BP_Pickable_Fuel` — the game's Uranium pickup, internally "Fuel", +1 `pickedUpUranium`).
  - Each drop tick spawns the selected pickups through `BP_PlayerState_C.F_SpawnActor_Server(class, transform, pawn, 0)` (fallback `F_SpawnActorForLocalClient`) on a 105 cm ring around the player at near-ground height (Z −50 cm).
  - Newly spawned pickups pop/roll 100–300 cm from the spawn point and the game only auto-collects within ~185 cm. The module therefore tracks the actors it just created (`FindAllOf` diff) and, while they are still within 3 s, sets any that drifted farther than 110 cm back to the player's feet (`K2_SetActorLocation(target, false, {}, true)`). The game's own overlap/magnet then collects them. Tracked actors are released when collected (the game parks them at 0,0,0), after 3 s, or when the mission ends.
  - Mission-only: the loop auto-stops when the mission ends / you return to the saloon. **RESET ALL CHEATS** stops the loop and restores the default selection (Gold only), 0.30 s interval and amount 1.
  - New module `OutlawMenu\Scripts\DropLoop.lua` (`toggleLoop`, `toggleItem`, `adjust`, `setAmount`, `dropOnce`, `tick`, `state`, `resetAll`). `main.lua` wires the MISSION panel, actions (`dropLoopToggle`, `dropItemToggle`, `dropAdjust`, `dropAmountPreset`), model state, the 50 ms tick loop and reset-all. `tools\DevTest.lua` (local-only) gained `dropstate`, `droponce`, `dropadjust:<key>:<delta>`.
  - `docs\screenshots\tab-mission.jpg` re-captured from the clean v0.5.7 build (saloon, version-free header). The other 11 tab screenshots remain valid from v0.5.6 because the header shows no mod version.
  - `VERSION` bumped to `0.5.7`.
- **Backup:** pre-change v0.5.6 scripts preserved in `backups\v0.5.6-pre-drop-loop\Scripts\`.

### Verified live (v0.5.7 dev build with DevTest, Woodlands + Canyon missions, solo Offline/LAN)

- **Probes (Canyon/Woodlands):** spawnprop `BP_Pickable_Gold_C` at 100/150/200 cm → `pickedUpGolds` +1 each; at 250/400 cm → not collected; at 45/55/60 cm → physics-flung out of range. `BP_Pickable_Soul_C` at 60/100/150 cm → `pickedUpSouls` +1. `BP_Pickable_Fuel_C` at 45/60 cm → `pickedUpUranium` +1. Uncollected gold actors sat 188–450 cm away (auto-pickup reach ≈ 185 cm). OverlapBox extent 32 on all three pickup classes; collected actors stay in the actor list parked at (0,0,0).
- **First geometry (60 cm ring +20 Z, no assist) — rejected:** 63 Gold dropped, 46 collected (17 actors scattered 188–450 cm). **Second geometry (105 cm ring −50 Z, no assist) — rejected:** 27 dropped, 16 collected.
- **Final implementation (105 cm ring −50 Z + track/pull assist), Gold only 0.30 s / 1 per drop:** 67 dropped → `pickedUpGolds=67`, tracked 0. No loop errors.
- **All three items, 0.30 s, amount 5 per drop (50 pickups/s):** 682 dropped (Gold 272, Souls 205, Uranium 205) → `pickedUpGolds=272`, `pickedUpSouls=205`, `pickedUpUranium=205`; HUD top-right showed 272 / 205 / 205; tracked 0.
- **All three items, 0.10 s (min), amount 1:** 910 dropped (348 / 281 / 281) → counters 348 / 281 / 281; tracked 0.
- **Auto-stop on mission leave:** `cheatmenu:returnToLobby` while loop ON → `[DropLoop] loop auto-stopped: Enter a mission first ... (dropped=1009)`; state `active=false inMission=false tracked=0`.
- **Saloon UI:** MISSION tab shows the new panel with `Enter a mission first (pickups only drop during a mission).` and disabled DROP LOOP button; item toggles, interval 0.30→0.35→0.30 and amount presets 5→1 changed by real foreground clicks; `resetcheats` restored `interval=0.30 amount=1 items[gold=true,souls=false,uranium=false]`.
- **Clean build (no DevTest):** Insert opened the menu; foreground click on MISSION tab logged `action tab value=mission`; screenshot `%TEMP%\ffw-r14-tab-MISSION.png` → `docs\screenshots\tab-mission.jpg` (449,060 bytes). 0 `[OutlawMenu] ERROR` lines.

### Known limitations in 0.5.7

- Drop loop tested in Woodlands and Canyon missions (solo Offline/LAN) with the final geometry; the loop ran cleanly at 50 pickups/s (amount 5 × all three at 0.30 s) and 30 pickups/s (amount 1 × all three at 0.10 s). The maximum amount 10 × all three at 0.10 s (300/s) was not stress-tested.
- Dropped pickups count toward the in-mission Gold/Souls/Uranium HUD counters and are settled by the game's normal mission-end flow; the loop is client-side/local (offline or own hosted session).
- All v0.5.6 and earlier limitations remain.

## 0.5.6 — 2026-12-28

Presentation / screenshots release for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)** — **no gameplay or feature changes** from v0.5.5. Published to Nexus Mods and a public GitHub repository.

### Changed

- **No mod version in the menu UI:** the header now shows only `FAR FAR WEST 0.4.0.2` (was `FAR FAR WEST 0.4.0.2 | v0.5.x`) and the SETTINGS footer reads `Outlaw Menu | Resources, Progress, Jokers, ...` without a version. The running version is still printed in `UE4SS.log` at startup and reported by the installer. This keeps the menu screenshots valid across releases so they no longer have to be re-captured on every version bump.
- **All 12 tab screenshots re-captured fresh** at 2560×1440 from the clean v0.5.6 build (version-free header). They now only need refreshing when the menu layout or text actually changes.
- **COMBAT tab note reworded** so the feature notes read generically: `Rapid Fire: fire delay 0.07 s - tap or hold shoot. Infinite Ammo: magazine and reserve stay full. No Spell Cooldown keeps cooldowns at 0. Self Revive: lethal hits show YES/NO (Y = revive, N = die).`
- **Nexus Mods page:** title/summary/description updated so the mod is presented as the all-in-one 12-tab **Outlaw Menu** mod menu — Self Revive is listed as one COMBAT toggle among the other features instead of being part of the mod title/summary or a standalone headline section; version set to **0.5.6**; both v0.5.6 files uploaded (With UE4SS recommended + ModOnly); v0.5.2 files archived under Previous files; new version-free header banner and fresh version-free gallery (the 12 tab screenshots).
- **Public GitHub repository:** source, docs, screenshots, licenses and installer published at `github.com/jlaiii` (public repository `far-far-west-outlaw-menu`) with a GitHub Release carrying the v0.5.6 archives.

### Verified live (v0.5.6)

- `tools\check_lua.py` passed all 16 scripts + DevTest; `tools\build-release.ps1` all 7 PASS lines.
- Clean install (`Verified Outlaw Menu v0.5.6`, 19 files) + clean launch: log `Outlaw Menu v0.5.6 loaded...`, 0 DevTest lines, 0 `[OutlawMenu] ERROR`.
- F8 menu header shows `OUTLAW MENU  FAR FAR WEST 0.4.0.2` (no version); all 12 tabs clicked and captured freshly; SETTINGS footer shows no version; COMBAT tab shows the reworded note; menu closed with F8.
- Saves restored hash-verified; game closed; live install left clean.

### Known limitations in 0.5.6

- All v0.5.5 and earlier limitations remain (Rapid Fire and Infinite Ammo live-verified on the mission Winchester only; Jump x30 launches far; co-op Self Revive untested live; unavailable Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing; End Game LOSE/Reset Save File/Open Shader Map omitted; English only).

## 0.5.5 — 2026-12-28

Adds an **Infinite Ammo** combat toggle for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**. Local iteration build (not published online; v0.5.4 is the previous local build and v0.5.2 remains the last Nexus release).

### New

- **Infinite Ammo (COMBAT toggle, off by default — 9th toggle next to No Reload):** keeps both weapon slots' magazine and reserve ammo pinned to their maximum values (`S_PlayerRuntimeStats.datasWepA/B` → `S_ItemDatas` `currentMagazineAmmos`/`currentTotalAmmos` to `maxMagazineAmmos`/`maxTotalAmmos`) on the ~16 ms fast tick, and also calls the game's own `F_RefillAllAmmo_OwningClient` refill on the 150 ms cheat tick. Ammo never runs out and auto-reload never starts, even while holding **Rapid Fire**. Unlike **No Reload** (native refill every 150 ms), the fast-tick pin restores a shot's ammo cost before the next shot, so the magazine stays at max mid-spray.
  - Works on both weapon slots (`datasWepA` and `datasWepB`); the saloon's empty placeholder (0/0) and max-0 slots are left untouched. Nothing needs restoring when switched off — the game simply resumes consuming ammo normally.
  - `Cheats.lua`: `ammoState()` diagnostic; `DevTest.lua` (local-only) gained `ammostate` and the `state` dump now lists `infiniteAmmo`.
- **COMBAT tab reflowed for 9 toggles:** toggle buttons 34 px (38 px row step), 2×2 actions moved to y = 336/374 and the note line updated to mention Infinite Ammo. No overlap; refreshed `docs\screenshots\tab-combat.jpg` from the v0.5.5 build.

### Verified live (v0.5.5 dev build, Woodlands mission + saloon)

- **Saloon:** `state` lists `infiniteAmmo:off`; `ammostate on=false fields=true | datasWepA=mag 0/0 total 0/0 | datasWepB=mag 0/0 total 0/0`; enabling/disabling reports `Infinite Ammo: ON (magazine and reserve stay full; no reload needed).` / `Infinite Ammo: OFF.`; placeholder untouched.
- **Mission baseline:** 1.2 s LMB hold without the toggle dropped ammo `mag 10/10 → 7/10` (reserve 113).
- **Infinite Ammo ON:** immediately refilled `mag 7/10 → 10/10`, reserve `113/113`; two further 1.2 s holds stayed `mag 10/10 total 113/113`.
- **Rapid Fire + Infinite Ammo:** 1.6 s hold (≈22 shots at 0.07 s, which without Infinite Ammo would empty the 10-round magazine and force reloads): mid-hold sample `10/10 113/113`, post-hold `10/10 113/113`, `isReloading=false`, `isPressingShoot=false`; HUD showed 10/113 after the spray.
- **OFF / regression:** both toggles off → 1.2 s hold drained normally `mag 10/10 → 7/10`; `No Reload` ON refilled back to `10/10 113/113` (existing toggle unchanged); `resetcheats` → `all cheats reset`, 0 errors in the final dev run.
- **UI:** COMBAT tab rendered 9 toggles (God Mode, Infinite Dash / No Reload, Infinite Ammo / No Recoil, Rapid Fire / No Spell CD, Freeze AI / Self Revive) + 4 actions + note with no overlap.

### Known limitations in 0.5.5

- Infinite Ammo was live-verified on the mission Winchester; other weapon types (shotgun, bow, melee) were not individually tested (they share the same two ammo slots in `S_PlayerRuntimeStats`).
- It does not remove the manual reload key or change the fire rate; it keeps magazine/reserve at max so reloads are never needed.
- Live-tested in Woodlands (Easy) offline only.
- All v0.5.4 and earlier limitations remain (Rapid Fire other weapons untested; Jump x30 launches far; co-op Self Revive untested live; unavailable Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing; End Game LOSE/Reset Save File/Open Shader Map omitted; English only).

## 0.5.4 — 2026-12-28

Adds a **Rapid Fire** combat toggle and raises **Jump Height** up to **x30**, for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**. Local iteration build (not published online; v0.5.2 remains the last Nexus release).

### New

- **Rapid Fire (COMBAT toggle, off by default):** caps the equipped weapon's `fireRate` (shot interval) at **0.07 s** (~14 shots/sec) while on. The game's own hold-to-shoot loop reads `fireRate` live, so **holding shoot sprays** at the capped rate and **each quick tap fires immediately** (taps closer than 0.07 s are capped, so it stays fast without overwhelming the game).
  - Ammo, auto-reload and bullet spawning all stay with the game (no ammo bypass); combine with **No Reload** for endless spraying.
  - Original `fireRate` is saved per weapon actor and restored on OFF, RESET ALL CHEATS, reset, weapon switch, or leaving the mission; the saloon's `BP_Item_Empty` placeholder is never modified — enabling in the saloon applies automatically when the mission weapon appears (`canUseWeapons=true`).
  - `DevTest.lua` (local-only) gained `rapidstate` (item, `fireRate`, original, `isPressingShoot`, `isReloading`, `canUseWeapons`) and the `state` dump now lists `rapidFire`.
- **Jump Height x0.5–x30 (was x0.5–x3):** the `+`/`-` buttons step 0.25× up to x3 and then 1× up to x30 (x3 → x4 → … → x30; stepping down from x4 returns to x3, then 0.25× steps). `RESET` restores `JumpZVelocity`. Verified: x30 writes `JumpZVelocity=25200` (840 × 30), reset returns 840.

### Verified live (v0.5.4 dev build, Woodlands mission + saloon)

- **Rapid Fire values:** ON changed the Winchester `fireRate` 0.5 → 0.07 with `original=0.5`; OFF restored `fireRate=0.5` (`original=nil`); `resetcheats` restored too.
- **Fire rate (350 ms LMB holds):** Rapid Fire OFF = **1 shot** (mag 10→9); ON = **5 shots** (mag 9→4), i.e. ~14 shots/sec. A 600 ms hold emptied the magazine and triggered the normal auto-reload; after reload mag 10/10 with reserve reduced.
- **Quick taps:** two 40 ms clicks fired **2 shots** (rapid cooldown 0.07 s; 2 shots in the same 350 ms window where baseline fires 1).
- **No Reload + Rapid Fire:** 500 ms hold kept `mag=10/10 total=113/113` (continuous spray with no ammo loss).
- **Saloon ON → mission:** enabled in the saloon (`BP_Item_Empty` untouched, `original=nil`), entered Woodlands, arrival auto-applied `fireRate=0.07 original=0.5`; 350 ms hold fired 5 shots.
- **Design check:** calling `F_Child_Shoot()` directly from Lua bypassed the 0.07 s delay (≈23 shots/sec when combined with the native loop), so the direct call is intentionally not used — only the `fireRate` cap remains.
- **Jump Height:** stepping reached x30 (1.25 … 3, 4 … 30) with `JumpZVelocity` 840 → 25200 → reset 840; down-step boundary 4 → 3 → 2.75 verified.
- **Errors:** 0 `[OutlawMenu] ERROR` / action failures in the final dev run. (One intermittent `[Lua::call_function] ... requiring userdata as param #1` UE4SS-level message, not prefixed `[OutlawMenu]` and with no Outlaw Menu hooks installed, appeared once during an earlier mission transition in a different launch; it did not occur in the final run.)

### Known limitations in 0.5.4

- Rapid Fire was live-verified on the mission Winchester only; other weapon types (shotgun, bow, melee) were not individually tested. The saloon's placeholder item is untouched; the toggle applies once a mission weapon is present.
- Jump Height at very high values (toward x30) launches far above/outside the map; landing/fall can kill you. Reset returns to x1.
- Live-tested in Woodlands (Easy) offline only.
- All v0.5.3/v0.5.2/v0.5.1/v0.5.0 limitations remain (co-op Self Revive untested live; unavailable Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing; End Game LOSE/Reset Save File/Open Shader Map omitted; English only).

## 0.5.3 — 2026-12-28

Makes **Combat Noclip flight smooth** by moving the character once per rendered frame instead of on a 16 ms wall-clock timer, for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**. Local iteration build (not published online; v0.5.2 remains the last Nexus release).

### Fix

- **Combat Noclip no longer snaps forward in bursts.** v0.5.1/v0.5.2 moved the real character from a `LoopInGameThreadWithDelay(16, ...)` timer. On this UE4SS build delayed actions run once per engine tick, so at frame rates above ~62 FPS the timer skipped frames and the character jumped forward in 2–3-frame chunks (very visible at 75–144+ FPS).
  - The runtime now uses UE4SS's frame-based loop (`LoopInGameThreadAfterFrames(1, ...)`, engine-tick hook) so `Noclip.updateCombat` runs **once per rendered frame**, matching the cadence of the smoothly moving free-camera Noclip.
  - Each step now uses the game's real frame delta (`UGameplayStatics.GetWorldDeltaSeconds`, with an `os.clock()` fallback) and caps hitches at 0.1 s, so per-frame distance and velocity smoothing advance by exactly the rendered frame time (and follow time dilation like the camera does).
  - If an install's UE4SS has no frame-based delayed actions (or the engine-tick hook is unavailable), the module logs `per-frame combat noclip loop unavailable ...; using 16 ms loop` and keeps the previous 16 ms timer as a fallback.
  - Startup logs `combat noclip driver: per-frame engine tick loop` (or `16 ms fallback loop`); the `[Noclip] combat noclip ON` line now ends with `frameLoop=1` (or `0`); the OFF line now reports `updates=N avgFrame=..ms maxFrame=..ms driver=frame|delay16`.
  - No change to controls, direction math, smoothing responses (30/s accelerate, 36/s stop), speed presets, R boost, jump suppression, collision restore, teleport reset, hotkeys or UI. `Noclip.lua` gains `setFrameLoop`/`isFrameLoop` and `getCombatDebug()` gains `driver`, `dtSource`, `updates`, `avgDt`, `maxDt`.

### Verified live (v0.5.3 dev build, Offline/LAN saloon, ~75 FPS)

- Startup: `combat noclip driver: per-frame engine tick loop`; `combat noclip ON ... cameraFlight=1 frameLoop=1`.
- **Cadence:** 151 flight updates in 2.01 s = **75.3/s** vs engine 75.6 FPS (`ratio=1.00`); repeated 114 updates in 1.50 s = 75.9/s (`ratio=1.00`); with the menu closed 113 updates in 1.51 s = 75.0/s (`ratio=0.99`). `combatstate` reports `driver=frame dt=engine`.
- **Flight:** forward for 3.68 s at 3025 cm/s moved 11,115.7 cm along +X with Y/Z unchanged and velocity exactly `(3025, 0, 0)`; stop decayed to 0.
- **Boost/presets:** 3025 → 6050 (R) → 9680 (8× + R) → 4840 (8×) → 3025 (5×).
- **Teleport while flying:** moved to the traced point and stayed in Flight mode.
- **Disable:** `combat noclip off updates=3411 avgFrame=13.19ms maxFrame=18.14ms driver=frame`; MovementMode 1, `MaxFlySpeed=600`, `BrakingDecelerationFlying=0`, `GravityScale=1.25`, capsule collision 3, actor collision restored.
- **Errors:** 0 `[OutlawMenu] ERROR` / action failures in the dev log.

### Known limitations in 0.5.3

- Live-tested in the Offline/LAN saloon only (same scope as v0.5.1); mission Combat Noclip was not re-run, though only the update cadence/dt and the driver registration changed.
- Flight is local character translation (offline games or your own hosted session).
- If a specific UE4SS install lacks the engine-tick hook, Combat Noclip falls back to the old 16 ms timer cadence (`frameLoop=0`).
- Tab screenshots remain the v0.5.2 captures (no UI changed; header text shows v0.5.2).
- All v0.5.2/v0.5.1/v0.5.0 limitations remain (co-op Self Revive untested live; unavailable Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing; End Game LOSE/Reset Save File/Open Shader Map omitted; Woodlands-only mission testing; English only).

## 0.5.2 — 2026-12-28

Adds a **rebindable toggle hotkey for Combat Noclip**, matching the existing Noclip toggle hotkey, for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**.

### New

- **Combat Noclip toggle hotkey (default H):** press **H** in-game (menu open or closed) to turn Combat Noclip on/off. Works in the saloon and missions when Combat Noclip is available; uses the same toggle path as the MOVEMENT button (including switching from free-camera Noclip automatically).
- **Rebind UI:** **SETTINGS → NOCLIP & COMBAT HOTKEYS** now has **Noclip key: N (click to change)** and **Combat Noclip toggle key: H (click to change)**. Click, press a new key, and the menu confirms `Combat Noclip toggle key set to <key>. Saved.` Clicking anywhere cancels. Keys already used by Noclip or Teleport-to-Look are rejected.
- **Config persistence:** saved as `combatKey=H` in `ue4ss\Mods\OutlawMenu\config.txt`; loaded at startup and logged (`combat noclip hotkey: H (default)` / `(from config.txt)`).
- **MOVEMENT tab:** Combat Noclip section now shows `Toggle hotkey: H (change it on SETTINGS).` when Combat Noclip is available.
- **MENU KEYS summary:** now lists `Noclip: N | Teleport: J | Combat: H`.

### Verified live (v0.5.2, Offline/LAN saloon)

- Startup log: `combat noclip hotkey: H (default)`, `Outlaw Menu v0.5.2 loaded...`; no Lua/module errors.
- Rebound Combat toggle to **G** through the SETTINGS button: label updated to `Combat Noclip toggle key: G`, message `Combat Noclip toggle key set to G. Saved.`, `config.txt` wrote `combatKey=G`.
- Conflict test: while rebinding Combat toggle, pressing **N** was rejected with `That key is already used for Noclip. Pick another.` and the key stayed **G**.
- In-game hotkey: foreground **G** toggled `combatActive true`, **H** no longer toggled, **G** again toggled off (`Combat noclip off. Back to your character.`).
- Restart persistence: log reported `noclip hotkey: N (from config.txt)`, `teleport hotkey: J (from config.txt)`, `combat noclip hotkey: G (from config.txt)` while `config.txt` held `combatKey=G`; reset to H afterward.
- Default **H** verified after resetting: foreground H toggled Combat Noclip ON then OFF.
- Combat flight behavior from v0.5.1 remains unchanged (hardcoded W/S/A/D/Space/Left Ctrl/R movement; no movement-key rebinding was added in the final 0.5.2 scope).

### Known limitations in 0.5.2

- Toggle hotkey works only while the game window is active; it is ignored while the menu is waiting for a key rebind, and Self Revive's Y/N prompt still takes priority over hotkeys while open.
- Combat Noclip flight remains local character translation (offline games or your own hosted session); live-tested in the Offline/LAN saloon. Mission weapon/spell behavior is unchanged from v0.5.0/v0.5.1.
- All v0.5.1/v0.5.0 limitations remain (co-op Self Revive untested live; Y/N keyboard only; unavailable Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing; End Game LOSE/Reset Save File/Open Shader Map omitted; Woodlands-only mission testing; English only).

## 0.5.1 — 2026-12-28

Fixes **Combat Noclip flight** so it flies smoothly along your full 3D camera look direction, like free-camera Noclip, for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**.

### Fix

- **Combat Noclip now follows where you look (pitch + yaw):** v0.5.0 used the game's native `CharacterMovement` Flying mode, which only moves along view yaw — looking up/down then pressing W still flew horizontally, with Space/Left Ctrl as the only vertical controls. In v0.5.1:
  - Combat Noclip keeps the character's `CharacterMovement.MaxFlySpeed = 0` while active (neutralizing the game's own yaw-only flying input) and translates the real character every frame (16 ms loop) along the **live camera look vector**.
  - **W / S** fly forward/backward exactly where the camera points: look up and W climbs, look down and W descends, look anywhere and W goes there.
  - **A / D** strafe horizontally relative to view yaw; **Space / Left Ctrl** remain explicit world up/down; diagonal/combined inputs are normalized so speed stays consistent.
  - Velocity is smoothed (`30/s` response toward the look vector, `36/s` stop response), so mouse-look turns curve the flight smoothly and releasing keys stops smoothly instead of snapping or drifting.
  - Camera rotation comes from `PlayerCameraManager:GetCameraRotation()` with `Controller:GetControlRotation()` fallback.
  - Speed presets (`5×/6×/8×/10×/12×/15×`) and **R** 2× boost now drive the camera-flight speed (`normal walk speed × preset × boost`); changing the preset live updates the speed immediately.
  - `Teleport to Look` while flying resets the smoothed velocity so you stop at the destination and stay in Combat Noclip.
  - Collision-off, `MovementMode=Flying`, jump suppression (`JumpZVelocity=0`, `GravityScale=0`, `JumpMaxCount=0`), weapons/spells/HUD staying active, and clean restore on disable are unchanged. The enable log now includes `cameraFlight=1`.
  - MOVEMENT tab copy and the enable message now say **W flies where you look (including up/down)**; `tools/DevTest.lua` (local-only) gained `combatfwd/back/left/right` flags and `combatstate` / `forceForward/Back/Left/Right` diagnostics.

### Verified live (v0.5.1, saloon)

- Camera pitch **+45°** + forward: horizontal and vertical deltas matched (+4396 cm X, +4396 cm Z); pitch **−45°** + forward: matched descent (+3483 cm X, −3483 cm Z). Velocity vector at 5× was `(2139, 0, ±2139)` = `3025 × 0.707`.
- Foreground **W** with camera pitch 30°/yaw 90°: moved **2724 cm** along exactly `(0, cos30°, sin30°)` (`+2359 Y, +1362 Z`), with menu closed and window focused.
- Foreground **D / A**: strafed `+Y` / `−Y` with X unchanged; **Space** climbed (`Z 635 → 2327`) and the runtime restored the transient Falling→Flying transition; **teleport to look** while flying stayed in Combat Noclip, moved to the hit point and reset velocity to 0.
- Boost/preset: `forceShift` 5× → 6050, `8×` → 4840, boost 8× → 9680, back to 5× → 3025; all logged and read back.
- OFF restored `MaxFlySpeed=600`, `BrakingDecelerationFlying=0`, `GravityScale=1.25`, collision `3/true`, capsule `3`, `MovementMode=Walking` and `combatstate active=false`; the `JumpZVelocity`/`JumpMaxCount` restore path is unchanged from v0.5.0 (normal jump verified in v0.5.0; not separately re-tested in this round).

### Known limitations in 0.5.1

- Combat Noclip flight is local character translation (as with all cheats, intended for offline games or your own hosted session); it was live-tested in the Offline/LAN saloon. Weapons/spells in mission Combat Noclip were verified in v0.4.0/v0.5.0 and the weapon/collision setup is unchanged, but v0.5.1 flight was not re-tested in a Woodlands mission.
- **Space / Left Ctrl** still climb/descend at the selected flight speed (fast at 8×–15×); use lower presets for fine vertical movement. Jump is suppressed while flying and normal jump returns on OFF.
- All v0.5.0 limitations remain: co-op Self Revive untested live (no freeze; keyboard Y/N only), unavailable Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing, End Game LOSE/Reset Save File/Open Shader Map omitted, Woodlands-only mission testing, other maps/multiplayer untested, English only.

## 0.5.0 — 2026-12-28

Adds the **Self Revive** feature set from Nexus mod 151 to Outlaw Menu (COMBAT tab) for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**.

### New features

- **Self Revive toggle (COMBAT tab, off by default):** intercepts lethal hits when the game switches your pawn to `BP_PlayerGhost_C` (before the mission-end DEFEAT leaderboard, a ~5–6 s window) and shows a centered **YES/NO prompt** overlay:
  - `[Y] YES - Revive now (3 seconds protection)`
  - `[N] NO - Stay dead`
  - Works with the menu open or closed; Y/N keys take priority over Noclip/Teleport hotkeys while a prompt is open.
- **Solo time freeze:** when the game reports 1 player (`BP_GameState_C.PlayerArray` length 1), sets `GameplayStatics.SetGlobalTimeDilation` to `0.0001` while the prompt is open, freezing movement and the ghost countdown until you choose. Time dilation is restored to its previous value (1.0 or active Slow Motion) on Y/N, disable, reset, or mission end.
- **YES revive:** calls `BP_PlayerGhost_C.F_Revive_Server()` (verified working before leaderboard), restores `playerHeal` to `playerMaxHeal` and shield to max (the game leaves 25/130), grants **3 seconds of real-time protection** via `BP_PlayerState_C.invincible = true` (cleared after 3 s unless God Mode is on), restores time dilation on the new pawn, and continues the mission. Works repeatedly in one mission; no revive after the leaderboard has opened.
- **NO decline:** closes the prompt, restores time dilation, and lets the normal ghost timeout open the DEFEAT leaderboard. New `ignoredPawn` tracking prevents the same death from re-opening the prompt/re-freezing time.
- **Co-op path:** with more than one player time is not frozen; Y attempts `F_Revive_Server()` on your ghost and N leaves you for teammates (co-op client/server behavior not live-tested — only single offline client available).
- **Prompt overlay:** new passive `CanvasView` prompt renderer (z-order above menu and ESP) with Solo/Co-op note; no input capture/mouse interference.
- **Safe cleanup:** disabling Self Revive, RESET ALL CHEATS, mission end, or external revive closes the prompt and restores time dilation; protection expiry preserves God Mode.

### Fixes in this release

- `SelfRevive.lua` (found in live QA): after pressing N (decline), the next tick saw the same ghost pawn and immediately re-opened the prompt/re-froze time. Added `ignoredPawn` tracking (set on decline/disable/reset/failed confirm; cleared on pawn change, revive, mission end) so the same lethal pawn is not re-prompted. Retested live: N leaves prompt closed, TD 1.00, ghost times out to leaderboard; reset/disable during prompt also stays closed.

### Known limitations in 0.5.0

- Co-op Self Revive path (no freeze, `F_Revive_Server` on ghost) was not live-tested against a second client; if the game rejects client revive authority in co-op it may not revive remotely. Teammate revive fields are untouched.
- Prompt uses keyboard **Y/N** (no mouse buttons); Y/N may briefly also hit the game's Quick Chat (Y) / Push-to-Talk (N) bindings.
- If the DEFEAT leaderboard has already opened (`hasFinishedMission=true`), revive is no longer possible by design; the prompt closes safely.
- All v0.4.0 limitations remain (see below): unavailable Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing, End Game LOSE/Reset Save File/Open Shader Map omitted, property-write-only evidence for crit/ricochet/damage/rainbow, FOV mission readback, Woodlands-only tests, 760×560 layout visually untested, co-op/multiplayer untested.

## 0.4.0 — 2026-12-28

Professional reorganization, built-in cheat-menu feature integration, Combat Noclip jump fix, No Spell CD spam hardening, and a one-click installer for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**.

### New features

- **Reorganized 12-tab menu (FUN removed):** **RESOURCES, PROGRESS, JOKERS, COMBAT, AIM & ESP, MOVEMENT, CHARACTER, WORLD, MISSION, PROPS, TELEPORT, SETTINGS**.
  - **AIMBOT** renamed **AIM & ESP**.
  - **CHARACTER** (new): THIRD PERSON toggle + Third Person Dist, Field of View, Damage, Player Size, Giant Heads (honest N/A), Rainbow Trail (bullet tint).
  - **WORLD** (new): Time of Day, Weather, Restore Original Sky, Reveal Map, Start/Stop Storm Event.
  - **MISSION** (new): Finish Objective, Call Extraction, Spawn Boss, Spawn Modifier, End Mission (Win), Add 10 Uranium, Add Disturbance Level, Return to Saloon.
  - **MOVEMENT:** Noclip + speed presets + Combat Noclip; Run Speed, Jump Height, Low Gravity, Slow Motion, You at Normal Speed. Player Size moved to CHARACTER; 3rd Person moved to CHARACTER; Stats Cap +60 moved to PROGRESS.
  - **COMBAT:** God Mode, Infinite Dash, No Reload, No Recoil, No Spell Cooldown, Freeze Enemies; actions now Kill All Enemies, Heal to Full, Refill Ammo, Reset Spell Cooldowns. Reveal Map moved to WORLD.
  - **PROGRESS:** added STATS CAP +60 and SAVE UNLOCKS (Unlock All Challenges, Unlock All Difficulties via the live game cheat bridge + `F_ForceSave`).
- **Built-in cheat-menu features reimplemented** in new `CheatMenu.lua` (no debug menu needed): Finish Objective (`F_FinishMainObjective`), Call Extraction (`BP_TrainExtraction_C.F_ForceTrainExtraction`), Spawn Boss (`BP_BossSpawner_C.F_Activate`), Spawn Modifier (`F_SpawnModifier(FName)`; `modifierMirage` verified, dynamic `BP_Modifier_*` discovery), Add 10 Uranium (`F_AddUranium(10)`), Add Disturbance Level (`F_AddDisturbanceLevel_Server`, honest no visible offline effect), End Mission WIN (`F_EndGame_Server`), Return to Saloon (`F_GoToLobby_Server`), Start/Stop Storm Event (`BP_Event_Storm_C` spawn + `F_AppearStorm` / `F_DisappearStorm` + `F_Child_StopEvent`), Reveal Map (`mapRevealed=true`), Unlock All Challenges/Difficulties. Existing equivalents: God Mode, Freeze Enemies, Kill All, Refill Ammo, Reset Spell Cooldowns, No Spell Cooldown, Teleport Objective/Boss, Freecam, Gold/Souls/Tickets/QuestTokens/XP/Max Level.
- **One-click automated installer** (`INSTALL-OUTLAW-MENU.bat` + `install-outlaw-menu.ps1`) included in both release archives and the desktop folder: auto-finds Far Far West via Steam registry/libraryfolders, self-elevates, backs up existing `ue4ss`/`dwmapi.dll` to `Win64\OutlawMenu-Backups\<timestamp>\`, installs full or mod-only package depending on the zip, preserves existing `config.txt`, verifies files, prints SUCCESS and offers to launch the game.
- **Screenshots of all 12 tabs** captured live at 2560×1440 and packaged (`tab-resources.jpg` … `tab-settings.jpg`).

### Fixes in this release

- **Combat Noclip jump/fall-through fixed:** enabling Combat Noclip now saves and zeroes `CharacterMovement.JumpZVelocity`, `GravityScale` and `A.JumpMaxCount` (and clears `bPressedJump`), preventing the game's jump key from switching to Falling while collision is off. If a Falling transition still occurs, the runtime calls `StopMovementImmediately()` and restores Flying within one tick. Space still climbs via the direct Z offset. Disabling restores collision first, then JumpZVelocity (840), GravityScale (1.25), JumpMaxCount (1), MaxFlySpeed, BrakingDecelerationFlying and Walking — normal jumping verified working again in saloon and Woodlands. Rapid/held Space tests produced zero drop and MovementMode stayed 5.
- **No Spell Cooldown hardening:** cooldown zeroing now also runs in the 16 ms `fastTick` (in addition to the 150 ms cheat tick), making rapid Q/E/C spell spam reliable (verified: rapid casts spawned new spell actors with all three cooldowns at 0.0; OFF sets normal ~89 s cooldown).
- **CheatMenu streamed-sublevel actors:** `sameWorld` now accepts live worlds in the offline single-world session (BossSpawner / TrainExtraction report streamed sublevels), so Spawn Boss and Call Extraction work in Woodlands.
- **Stop Storm cleanup:** now calls both `F_DisappearStorm` and `F_Child_StopEvent`; storm actor removed and event stopped (previously `eventRunning` stayed true).

### Known limitations in 0.4.0

- **Built-in cheat menu:** End Game LOSE has no verified loss function/flag (only WIN exposed); Reset Save File (destructive) and Open Shader Map (developer tool) are deliberately omitted; Add Disturbance Level is callable but showed no visible offline effect; Spawn Modifier discovers loaded `BP_Modifier_*` classes (only `modifierMirage` loaded/verified on this build); lobby shop/journal/list/recording/debug buttons are not gameplay cheats.
- **Combat Noclip:** a brief Falling→Flying restore can still be logged once when the game jump path runs, but zero gravity/JumpZVelocity prevents any fall and it recovers next tick; vertical speed equals fly speed (fast at high presets). Use offline/own-hosted sessions.
- **Unchanged from v0.3.0:** Stat Points/Joker Slots/Prestige/Giant Heads/Bow Homing unavailable honestly; All Crits/Ricochet/Damage/Rainbow Trail property writes verified but actual crit damage/in-flight bounce/damage numbers/visual trail not independently observed; FOV mission readback 94.5° at 3.4 s (saloon held 90–92°); Woodlands (Easy) offline only; 12 tabs verified at 2560×1440 (760×560 not visually resized); aimbot HOLD target lock not re-observed; God Mode controlled hit, Stats Cap +60 live upgrade widget, Joker ground pickup, prop 30-cap untested.
- **Language:** English only.

## 0.3.0 — 2026-12-28

Feature expansion for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**. Preserves every v0.1.0/v0.2.0 feature and expands the menu to ten tabs: **RESOURCES, PROGRESS, JOKERS, COMBAT, AIMBOT, MOVEMENT, FUN, PROPS, TELEPORT, SETTINGS**. Combines the Nexus 145/149/150 feature sets where this game build exposes working mechanics, and adds user-requested Combat Noclip and Teleport.

### New features

- **Noclip speed presets (up to 15×)** — selectable default flight speeds **5× (default), 6×, 8×, 10×, 12×, 15×** as multiples of normal walking speed, shared by free-camera Noclip and Combat Noclip, applied live while active, persisted in `config.txt` as `noclipSpeed=`, shown in the MOVEMENT tab, with **R** 2× boost preserved. Invalid presets are rejected.
- **Combat Noclip** — a separate MOVEMENT-tab toggle that flies your real character (`CharacterMovement` Flying mode 5, `MaxFlySpeed` = walk speed × preset × R boost, flight braking 2048, capsule and actor collision disabled) so weapons, spells, ammo, HUD and mouse look keep working. **W A S D** fly, **Space** up, **Left Ctrl** down, **R** 2× boost; game jump briefly switches to Falling and the 33 ms runtime restores Flying; collision is restored before Walking on exit; leaving the level clears state; switching between free-camera and Combat Noclip is automatic. Verified in saloon and Woodlands (LMB fire, Q spell, R boost, vertical movement, teleport while flying, clean OFF).
- **FUN tab** — **Time of Day** (Day/Dusk/Night/Default) and **Weather** (Normal/Rain/Storm/Fog/Clear) via live `BP_BlendableAtmosphere_C` fields + `F_Update`/`F_UpdateFog`, non-accumulating presets with original snapshot restore; **RESTORE ORIGINAL SKY**; **Third Person Dist** 1.5–8.0 m (`emoteArmLenght`); **You at Normal Speed** toggle (`CustomTimeDilation = 1 / slowMotion`); **Damage** x1–x10 on live bullet `damageBonusPercent`; **Field of View** 60–140° on both player cameras re-applied every 16 ms; **Giant Heads** honest-unavailable; **Rainbow Trail** bullet-color tint approximation.
- **PROPS tab** — 14-prop catalog (Chair, Rocking Chair, Stool, Mug, Bottle, Skull, Candle, Scarecrow, Book, Bucket, Shovel, Toolbox, Metal Bowl, Clock Train), spinner with `<`/`>`/`<<`/`>>`, **Spawn in Front** (150 cm ahead, +20 Z via `F_SpawnActor_Server` with `F_SpawnActorForLocalClient` fallback, up to 30 tracked), quick-spawn grid, and **Clear Spawned Props** (`K2_DestroyActor` only on menu-spawned actors). Verified in saloon and Woodlands.
- **TELEPORT tab** — **Teleport to Look** via camera line trace with capsule-safe floor/slope/wall/ceiling landing and 15 m sky fallback; **Teleport to Objective** and **Teleport to Boss** resolved from `BP_GameState_C.activeMission` `objective_*`/`boss_*` class refs to live `BP_Area_*` actors with floor-safe landings; honest no-active-mission messages; works in normal play, Combat Noclip, and free-camera Noclip (moves freecam then exits to land the character). Added rebindable **Teleport-to-Look hotkey**, default **J**, saved as `teleportKey=` in `config.txt` and mutually exclusive with the Noclip key (conflicts rejected).
- **AIMBOT additions (Nexus 149)** — **Shoot Smoothing** 20–100%, **Switch Delay** 0.00–0.50 s, **Breakaway** 1.5–8.0°, working **All Crits** (enemy hit-critical bone list union with all mesh bones; live mission enemy 6 → 54 → restored; arrows marked `isCritical`), working **Ricochet Auto-Aim** (`ricochetsLeft` enforcement on live bullets 0 → 2 → restored + game nearest-enemy ricochet call when `isRicocheting`), **Bow Homing** honest-unavailable (no writable arrow velocity property on this build), **Ricochets** reset with `aimreset`.
- **COMBAT/FUN extras (Nexus 150)** — **You at Normal Speed**, **Damage**, **FOV**, **Third Person Dist**, plus existing v0.2.0 toggles and actions. Stat Points, Joker Slots, Prestige and Giant Heads remain honest-unavailable (no verified field/key/setter).
- **Dev helper** — local-only `tools\DevTest.lua` extended with teleport/combat/world/noclip/config state and commands; never shipped.

### Fixes in this release

- **World bullet-class discovery** — `FindAllOf('Class')` returns nil on this build; Rainbow Trail now falls back to discovering pooled `BP_PlayerBullet_*` classes from live actors (was reporting ON while tinting 0 bullets). Verified 178 bullets tinted/restored.
- **Cheats bullet-class discovery** — Damage multiplier now uses the same actor-scan fallback (was messaging "no live bullets" while doing nothing). Verified `damageBonusPercent` 1.0 → 1.5 → 1.0.
- **All Crits bone list** — now unions authored entries with mesh bone names, so short training-target skeletons no longer shrink the list (6 → 9 instead of 6 → 3).
- **Aimbot reset** — `aimreset` now also resets `ricochets` to default 2.
- **FOV reapply** — cheat fast tick changed from 50 ms to 16 ms so FOV holds near the setting against the game's ease back to 110 (saloon readback 90–92° for 90°).
- **Combat Noclip enable crash** — fixed zero-value `tostring(U.field(...))` call and collision log now uses `GetCollisionEnabled()`.
- **Teleport saloon mission detection** — empty lobby `activeMission` no longer reports `inMission=true`.
- **Teleport mission struct resolution** — iterates `struct:ForEachProperty` and reads class-ref full names without wrapper rejection; resolves randomized Woodlands objective/boss refs.
- **Teleport trace guard** — rejected failed/zero `LineTraceSingle` hits so sky view uses the 15 m fallback instead of teleporting to the origin.

### Known limitations in 0.3.0

- **Stat Points / Joker Slots / Prestige / Giant Heads** — unavailable (no verified save field/key or bone-scale setter); reported honestly.
- **Bow Homing** — unavailable on 0.4.0.2 (no writable arrow velocity/direction property found by runtime probe).
- **All Crits** — bone-list expansion and arrow `isCritical` write verified; actual crit damage effect not damage-tested. **Ricochet Auto-Aim** — bullet property enforcement verified; in-flight bounce on an enemy not observed.
- **Damage** multiplier — live bullet `damageBonusPercent` verified; actual damage numbers not measured. **Rainbow Trail** — `bulletColor` tint approximation only, visual trail appearance not confirmed.
- **FOV** — mission readback at +3.4 s showed 94.5° for a 90° setting (saloon held 90–92°); visual zoom confirmed. **Combat Noclip** Space briefly flips to Falling and vertical speed equals flight speed (fast at high presets). **Teleport** objective/boss tested in Woodlands only; other maps untested. Free-camera Noclip exit in the saloon can swap `BP_Player_Lobby_C` → `BP_Player_C`; re-enter/relaunch if the mission prompt fails.
- **Aimbot** no line-of-sight check; no live enemy was in the aim FOV at objective/boss areas in the latest mission run, so HOLD `targetName` stayed nil (previous v0.2.0 HOLD/ALWAYS mission behavior retained). 760×560 minimum layout not visually resized (10 tabs verified at 2560×1440).
- **Other untested:** other mission maps outside Woodlands, multiplayer clients, prop 30-cap, ground pickup, God Mode damage negation, Stats Cap +60 live upgrade widget.
- **Language:** English only (no RU toggle).

## 0.2.0 — 2026-12-28

Major feature release for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**. The v0.1.0 feature set (Gold/Souls presets, Noclip with 5× speed, R boost, rebindable N hotkey, exit-at-camera and no-zoom camera) is preserved in a new 980×740 tabbed menu with seven tabs: **RESOURCES, PROGRESS, JOKERS, COMBAT, AIMBOT, MOVEMENT, SETTINGS**.

### New features

- **Tabbed menu layout** — 7 tabs, 980×740 centered (clamped to smaller viewports), rendered with the CanvasView/MousePanel overlay. The Noclip key rebind button moved to the SETTINGS tab; behavior and `config.txt` format are unchanged.
- **RESOURCES tab** — Gold and Souls presets unchanged (10K / 100K / 1M / 999M, immediate apply, HUD refresh, save). Added **other resources** with **+100 / +1K / +100K / MAX** buttons: Blueprints (`moneyBlueprint`), Quest Tokens (`moneyQuestToken`), XP Tickets (`moneyTicket`), Fishcoins (`moneyFishCoin`), and Jingle Bells (`moneyJingleBell`). MAX sets 9,999,999. Missing rows are appended; permanent writes are saloon-only.
- **Native save verification** — resource/progress writes are verified with the native inventory getter, `F_ForceSave`, and save-object read-back. Save-object read-back and HUD refresh were verified live in the saloon.
- **HUD refresh extended** — `Hud.lua` now calls `BPFL_PlayerDatas_C.F_RefreshInventoryCache` and the HUD widget's `F_UpdateGold/Souls/Tickets/Fishcoins/QuestTokens/Blueprints/EventCurrency/Level/Prestige/Visibilities` + `F_Refresh`. Verified live for Gold, Souls, XP Tickets, Fishcoins and Hero Level.
- **PROGRESS tab** — Hero Level **MAX LEVEL** (level 100 = 99,000 XP); equipped weapon **MAX LEVEL**, **+1K XP**, **+10K XP**; **MAX ALL WEAPONS** (14 weapon rows); **MAX ALL MAGIC** (6 magic rows). Max-all actions add missing inventory rows (e.g. an unowned weapon or Frost magic) at 99,000 XP. Stat Points (+1/+10) and Joker Slots (+1/MAX) show clear unavailable messages on this build.
- **JOKERS tab** — browse 153 collectible jokers with `<< < > >>`; mode **DIRECT** (`F_AddJokerRuntime_Server`, adds to the current run's runtime joker list) or **GROUND** (`F_SpawnJoker_Server`, drops a pickup 150 cm ahead, 10-drop guard, 2-second cooldown). Spawning is mission-only; browsing and mode selection work in the saloon. Catalog generated from FFWTrainer's 0.3.0.7 card data (credit in `THIRD-PARTY-NOTICES.md`).
- **COMBAT tab** — toggles: **God Mode** (`invincible` + health/shield top-up), **Infinite Dash** (`jumpsLeft`/`currentDashLeft`/`maxDash` = 9), **No Reload** (`F_RefillAllAmmo_OwningClient`), **No Recoil** (`weaponRecoil` and the recoil timeline zeroed), **No Spell CD** (`cooldownSpellA/B/C` zeroed), **Freeze AI** (enemy `CustomTimeDilation` = 0.0001, restored to 1.0), **3rd Person** (`F_SetThirdPersonMode`), **Stats Cap +60** (saloon-only; `amountAvailableUpgrades = -1` + upgrade label; live UI widget patch not exercised). Actions: **Kill All Enemies** (`F_DestroyEnemy`, skips saloon training dummies), **Heal to Full**, **Reveal Map** (`BP_GameState.mapRevealed`).
- **AIMBOT tab** — aim assist in **HOLD AIM** or **ALWAYS** mode (`SetControlRotation`), target priority **SMART / BOSS / SPECIALS / CROSSHAIR**, **FOV 5–45°**, **Smoothing 15–100%**, **Heal Bell HP 20–100/ALWAYS**, **Ricochets 0–6** setting, target filters **ENEMIES / PIGS+BELLS / GIFTS**, passive **ESP** overlay (names + distance, no input capture), and **Auto-Pause** (default on). Aiming requires a mission/usable weapon; the saloon has no usable weapon. **ALL CRITS**, **BOW HOMING**, and **RICOCHET AUTO-AIM** report "Not available on this game build." (no verified mechanism; Blueprint-function hooks do not fire on the tested 0.4.0.2 UE4SS).
- **MOVEMENT tab** — Noclip section unchanged (5× speed, R 2× boost, exit-at-camera, no-zoom camera, N hotkey). Added **FUN** controls: **Run Speed** x1–x5 (0.5 steps), **Jump Height** x0.5–x3 (0.25 steps), **Low Gravity** toggle, **Player Size** x0.5–x3 (0.25 steps), **Slow Motion** 20–100% (10% steps). Each has a RESET button.
- **SETTINGS tab** — Noclip key rebind button (moved from the Noclip panel), **RESET ALL CHEATS**, controls/client-side notes, version line.
- **Dev helper** — `tools/DevTest.lua` extended with local-only commands for cheats, aimbot, progress, resources and jokers; never shipped in release archives.

### Fixes in this release

- **Z-order/layering (CanvasView.lua, MousePanel.lua)** — canvas child order now uses the scene command index (`SetZOrder`), fixing panel bars painting over text/buttons on the PROGRESS tab and other tabs.
- **Aimbot label formatting (main.lua)** — `fmtTrim` no longer strips trailing zeros from integers (`FOV: 20°` no longer rendered as `FOV: 2°`).
- **Aimbot sub-toggle ids (main.lua)** — sub-toggles now pass the real setting key (`aim-esp` → `esp`, etc.), fixing AUTO-PAUSE state display.
- **Jokers tab navigation (main.lua)** — browsing and mode cycling work in the saloon; only spawning is mission-gated.
- **Reflected UFunction detection (Cheats.lua)** — UE4SS exposes UFunctions as callable `userdata`; `isCallable` now finds them. Fixes No Reload availability, 3rd Person, `GameplayStatics` time dilation, and Player Size.
- **Movement function args (Cheats.lua)** — `F_UpdateSpeed`/`F_UpdateGravity` are called with the required numeric argument (`0`), so GravityScale and MaxWalkSpeed refresh/reset correctly.
- **Run Speed scaling (Cheats.lua)** — `buffMoveSpeed` is an additive raw delta; the mod now writes `baseWalk * (multiplier - 1)` so Run Speed x1.5 gives `MaxWalkSpeed` 605 → 907.5 and resets to 605.
- **ESP overlay (CanvasView.lua, main.lua)** — viewport lookup falls back before the renderer's first create; 1×1 viewports are treated as invalid, so the passive ESP overlay attaches and draws in missions.

### Known limitations in 0.2.0

- Stats Cap +60's live `UI_Equipment_Item_C` patch/label was not exercised (the saloon upgrade menu was not opened); the toggle and hook registration were verified.
- God Mode damage negation was not tested with a controlled enemy hit (`invincible=true` was verified).
- Joker GROUND pickup was not performed (the dropped `BP_Pickable_Joker_Dropped_C` actor was verified).
- Stat Points, Joker Slots, and Prestige are not editable on 0.4.0.2 (no verified field/key); the Progress tab hides prestige rows and reports unavailable for these actions.
- All Crits, Bow Homing and Ricochet Auto-Aim are unavailable; the Ricochets setting is stored/displayed only.
- Aimbot has no line-of-sight check; special-class target filters (pigs/bells/gifts) were not observed live in the saloon; weakspot bones were verified for saloon training targets only (fallback +50 cm).
- Mission testing covered Woodlands (Easy) offline only; ground-pickup, other maps, and multiplayer clients are untested.
- Mod 145 weather/time-of-day/props/cosmetics features are not implemented.
- Menu language is English only (no Russian toggle).
- A transient benign log line `[Aimbot] class discovery failed: nil` can appear while ESP is enabled during mission travel; it self-corrects on the next class refresh.
- Screenshots in this release were captured from the tabbed test build before the version bump; their menu header shows v0.1.0.

## 0.1.0 — 2026-12-28

Initial release for Far Far West **0.4.0.2 (CL 5353, Steam build 27610343, Unreal Engine 5.8.4)**.

- In-game overlay menu, opened with **Insert** or **F8**.
- Gold and Souls preset buttons with live current values: 10K, 100K, 1M and 999M. Clicking a preset applies and saves it immediately; there are no text fields or Set buttons.
- HUD refresh after each change and save through the game's save API, with save-object verification.
- Noclip toggle using the game's `BP_Freecam_C` pawn.
- Direct **Noclip hotkey**, bound to **N** by default; toggles Noclip without opening the menu.
- Noclip hotkey rebinding in the menu via the **Noclip key** button (click it, then press the new key). Supported choices are letters A–Z except W/A/S/D/R, F1–F7, Delete, Home, End, Page Up and Page Down. The binding is saved to `ue4ss\Mods\OutlawMenu\config.txt` as `noclipKey=<key>` and loaded at startup.
- Mouse look, WASD flight, default speed **5× the character's normal walking speed** (character `MaxWalkSpeed`), and a **2× speed boost on R**.
- Clear freecam image: the camera's cinematic post-processing is disabled; spawn is offset forward from the character.
- Noclip no longer zooms when toggled: the freecam adopts the player camera's current FOV (110° in the tested saloon), and the return transition is held at that FOV and focal length instead of easing from the game's 90° default.
- Native UMG overlay built on FFWTools' MIT-licensed `CanvasView`/`MousePanel` with game 0.4.0.2 compatibility changes.
- Button-click routing through a native UE4SS left-mouse key binding, with the mod's own cursor hit-testing; the legacy MousePanel Blueprint-click hook is not relied on (it does not fire on the tested 0.4.0.2 signature set).
- Noclip exit places the character at the freecam's current position and facing, so the character ends up where you flew the camera.
- Noclip active state follows the currently possessed freecam pawn, so the menu updates immediately on exit and Noclip can be re-enabled straight away.
- Speed boost moved from Shift to **R** (2× default speed): the game's freecam uses Shift as a descend key, so Shift+forward used to fly diagonally downward. The mod no longer reads Shift for boosting.
- UE4SS 0.4.0.2 signature set packaged in the WithUE4SS archive.
