# Outlaw Menu — developer handoff

**Handoff written:** 2026-12-29 (America/Guatemala)  
**Baseline:** Outlaw Menu **v0.5.20** — source on the public GitHub repo `jlaiii/far-far-west-outlaw-menu` `main` (packaged as GitHub Release `v0.5.20`: `OutlawMenu-v0.5.20-WithUE4SS.zip`, `OutlawMenu-v0.5.20-ModOnly.zip`, `SHA256SUMS.txt`); Nexus Mods still has **v0.5.7** (https://www.nexusmods.com/farfarwest/mods/153; newer releases not uploaded there) for **Far Far West 0.4.0.2**. Website: <https://jlaiii.github.io/far-far-west-outlaw-menu/> (GitHub Pages from `main` `/docs`).  
**Current phase:** v0.5.20 crash reduction after the user's 06:23 crash. Crash dump `crash_2026_12_29_06_23_56.1059478.dmp` = same `UE4SS.dll+0xc77550` Lua-table AV as 05:12; preceding log: `giftAll auto waiting: 506 pickup actors`, DropLoop spawned 810 pickups in 8 s (all 3 items × 10 / 0.30 s), Self Revive fired #69–#85 every ~0.5 s on a ghost, Combat Noclip on `BP_PlayerGhost_C`, 7 Movement `cheatAdjust` clicks. Fix: `DropLoop.lua` 300-pickup world cap (auto-stops at 300+, blocks restart at cap), `SelfRevive.lua` pause after 3 same-ghost attempts or 5 revives in 3 s; `cheatAdjust` logs key/delta. Live-verified L_Map_Desert: DropLoop reached 299 then `loop auto-stopped: 321 pickup actors in world (limit 300)`, restart blocked with 321, game alive; test pickups destroyed with destroyclass (99 each). Crash journal correctly reported the 06:23 dump's last 25 actions at next startup. Not live-tested: SelfRevive ghost-loop pause, exact heavy combo, host case. Previous v0.5.19 status: v0.5.19 adds saloon gun/spell freedom + persistent freeze + repeating gift-20 toggles. **Weapons & Spells Anywhere** (COMBAT, default ON) forces `BP_Player_Lobby_C.canUseWeapons=true`, `AC_PlayerItems.isInShootingRange=true`, `canUseSpells/canUseWepA/canUseWepB/canUseGrenades=true` (saved/restored per pawn). **KEEP FROZEN** (selected friend) and **FREEZE ALL** are ON/OFF toggles re-applying `UO_Buff_PlayerFrozen_C` every 2.4 s and calling `F_RemoveBuff_Server` on OFF. **GIFT 20 EACH: ON/OFF** team toggle: amount 10→20, immediate drop + auto-repeat every 5 s under the 300-pickup cap, OFF stops. Live-verified guest 06:10–06:17: saloon default ON fields true, Q spell actor 0→1, Winchester equipped (manual-field test had muzzle flash), OFF/ON restores; freezeHold BuffList Items n=1 at ~8 s → OFF n=0; freezeAll n=1 at ~8 s → OFF n=0; giftAll start friends=2 each 20 → spawned=120 failed=0, auto-repeat +5 s spawned=60, OFF stops; one auto attempt failed cleanly during host lobby→mission transition. UI screenshots `%TEMP%\ffw-v0519-players.png` / `ffw-v0519-combat.png`. Not live-tested: 300-pickup cap refusal, host saloon, friend-side freeze visuals. Previous v0.5.18 status: v0.5.18 fixes the menu staying open/glitching when the host starts a mission. Root cause: PlayerController survives level travel and UMG host created on it stayed attached because `CanvasView.Renderer:hide(abandon=true)` skipped `SetVisibility(2)`/`RemoveFromParent`; close hid only the new host. Fix: always hide/remove valid host even when abandoning stale world, `MousePanel:hide(abandon)` hides valid buttons, `main.lua updateVisible` checks `renderer:isCurrent()`, logs `world/controller changed while menu open: menu closed`, clears visible/capture and calls `renderer:discard(true)` (releases cursor/UI input). Live-verified guest 05:37:56 host mission start with menu open → no overlay (`%TEMP%\ffw-v0518-transition.png`), reopened/closed fresh menu (`ffw-v0518-open.png`/`closed.png`); 5 s gift cooldown also confirmed (`05:38:42` blocked, `05:38:44` started). Previous v0.5.17 status: v0.5.17 stability + crash journal after the user's 05:12 crash while toggling features/using PLAYERS. Adds `Util.lua` `U.setJournal` + `OutlawMenu/actions.log` (rotated to `actions-prev.log` each launch), startup `CRASH:` report of a newer `ue4ss/crash_*.dmp` with last 25 journal lines (`last-crash.txt`), fixes `playerAction` table logging, raises `giftAll` cooldown to 5 s and adds a 300-pickup world cap, and cuts idle polling (menu 500 ms, cheats fast tick 33 ms, ESP/boost/drop-loop skip when off, active-only combat/attach frame calls). Live-verified solo dev build (05:20–05:23): crash report, journal rotation, action lines, simulated newer dump tail, cooldown 5 s, pickup counter clean; not re-tested live in co-op for 300 cap/loop changes. Previous v0.5.16 status: v0.5.16 changes PLAYERS team gift `GIFT 500 EACH ALL` → **`GIFT 10 EACH ALL`** (10 Gold + 10 Souls + 10 Uranium per friend; 30 per friend; batched 8/type/tick → finishes in 2 ticks ~0.6 s). Live-verified guest with 2 friends (Nev, PeterB): `giftAll start friends=2 each gold=10 souls=10 uranium=10`, `giftAll complete spawned=60 failed=0 elapsed=0.6s Nev g=10 s=10 u=10; PeterB g=10 s=10 u=10`; screenshot `%TEMP%\ffw-v0516-gift10.png`. ATTACH TO PLAYER / DETACH remains in PLAYERS row 7. **Never-released v0.5.15 status:** **v0.5.15 AUTO SMART AIM / AUTO SHOOT / SENTRY TURRET were removed before release at the user's request** (the 16 ms Aimbot tick + continuous auto-aim/auto-fire scanning made the game sluggish). Workspace code/docs and the live `OutlawMenu` install were restored to clean **v0.5.14** (Aimbot tick back to 50 ms; no auto smart/auto shoot/sentry toggles, UI, sentry hotkey or `sentryKey` config). GitHub was already at v0.5.14 — no v0.5.15 release exists. Game was restarted with clean v0.5.14 and left running. Do not re-add these auto features without explicit user approval.  
**v0.5.14 baseline summary:** v0.5.14 adds **ATTACH TO PLAYER / DETACH** to the PLAYERS tab (`Players.lua` + `main.lua`): select a friend and click ATTACH TO PLAYER to put your character on top of their head and follow them every frame (Flying mode + collision off + gravity/jump zeroed; local `K2_SetActorLocation` each rendered frame at target location + both capsule half-heights + 4 cm; rotation untouched so look/shoot works). DETACH restores walking/collision; resetAll/Noclip detach; target re-checked every 0.3 s and auto-detaches if gone/down >1 s. Live-verified as guest in `L_Map_Desert` (target Ryder4Dead): `attach ON ... mode=5 headOffset=164.0`, dist 5861→164 cm; stayed 164 after target launch +280 cm; ammo 10/113→6/75 on look+shoot; held W stayed 164; friend confirmed seeing attached player on head; detach → dist 522 cm; screenshot `%TEMP%\ffw-v0514-attach.png` shows buttons fit. Not live-tested: target leaving/dying auto-detach, switching targets, Noclip conflict paths, RESET ALL detach.  
**v0.5.13 baseline summary:** v0.5.13 changes the PLAYERS team action GIFT GOLD TO ALL into **GIFT 500 EACH ALL** (`Players.lua` `actionGiftAll`): **500 Gold + 500 Souls + 500 Uranium pickups at every friend** (1500 per friend), batched at 8 per type per friend per 300 ms tick (~19 s per friend) on a golden-angle spiral (80–170 cm radius) so no single-frame spawn flood; progress line in left panel; re-click rejected; RESET ALL cancels; forward-reference constants fixed. Live-verified as guest in `L_Map_Redwood` (host Ces1lly0, local 41): `giftAll start friends=1 ...`, `giftAll complete spawned=1500 failed=0 elapsed=19.3s Ces1lly0 g=500 s=500 u=500 failed=0`; actor scan Gold=537/Souls=51/Fuel=500; screenshot `%TEMP%\ffw-v0513-gift.png` shows `GIFT 500 EACH ALL` fits. Not live-tested: 3 friends / 4500 pickups in one click.  
**v0.5.12 baseline summary:** v0.5.12 expands the **PLAYERS** tab (14th tab, `OutlawMenu/Scripts/Players.lua`): player buffs via own-PS `F_AddBuff_Server`/`F_RemoveBuff_Server` (FREEZE 3s `UO_Buff_PlayerFrozen_C`, LOW GRAVITY 3.5s, SPEED BOOST 1s, VOODOO CURSE 10s, SHROOM TRIP 1s, CLEAR BUFFS); BIG BONK -50, SPIN 180 (`F_SetActorRot_Server`), DROP URANIUM, GIFT PACK, SPAWN BOSS ON PLAYER (`F_Activate_Location_Server` + `BP_BossSpawner_C`, mission), EXPLOSION FX (`F_Explosion_Server explosionIce2_BreakFreeze_Large`); team FREEZE ALL / GIFT GOLD TO ALL / CLEAR BUFFS ALL; 3-column × 8-row action grid; `locationOf` origin guard (rejects `(0,0,*)`); removed PUSH, KNOCK OUT and LAUNCH ALL after live tests. Live-verified as a guest in `L_Map_Desert` (4 players, host xBLACKxFEETx) and `L_Lobby` (3 players, host Mifidron) 2026-12-29 04:14–04:20 local; BuffList.Items n=0→1 after freeze; see CHANGELOG/TEST-EVIDENCE v0.5.12. Live `OutlawMenu` folder left clean v0.5.12 (18 scripts, no DevTest/test-command/config); clean v0.5.11 backup at `%TEMP%\ffw-mod-clean-v0511`; saves backup `%TEMP%\ffw-save-pre-v0512` left as played. New local work starts from this baseline; do not publish a new version online without explicit user approval.  
**v0.5.20 (GitHub source):** Pushed to `main` as `02a176f` (`02a176f94e8ded3e55a965df8210d0327bfde1d5`); packaged as GitHub Release `v0.5.20` (release id 502360489, tag `v0.5.20` at `02a176f`, <https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.20>): `OutlawMenu-v0.5.20-WithUE4SS.zip` 21,805,636 B SHA-256 `9D131AEA…`, `OutlawMenu-v0.5.20-ModOnly.zip` 13,065,185 B SHA-256 `1FA8C1EE…`, `SHA256SUMS.txt` 198 B — all HTTP 200; API `/releases/latest` = v0.5.20; Pages `built` for `02a176f` (site shows v0.5.20; README 0.5.20). Live `OutlawMenu` folder = clean v0.5.20 (18 scripts, no DevTest/test-command; runtime actions.log/last-crash.txt only; game running clean build; hashes match workspace). Live evidence 06:25–06:30: startup reported 06:23 crash + last 25 actions; DropLoop 3×10/0.30s auto-stopped at 321 actors, restart blocked with 321, game alive; test pickups destroyed 99 each.  
**v0.5.19 (GitHub source):** Pushed to `main` as `218e458` (`218e458c83adc7b3defc32d7df1fe340fd70dc2f`); packaged as GitHub Release `v0.5.19` (release id 502345281, tag `v0.5.19` at `218e458`, <https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.19>): `OutlawMenu-v0.5.19-WithUE4SS.zip` 21,802,326 B SHA-256 `C8C57EA1…`, `OutlawMenu-v0.5.19-ModOnly.zip` 13,061,875 B SHA-256 `B175A6CB…`, `SHA256SUMS.txt` 198 B — all HTTP 200; API `/releases/latest` = v0.5.19; Pages `built` for `218e458` (site shows v0.5.19; README 0.5.19). Live `OutlawMenu` folder = clean v0.5.19 (18 scripts, no DevTest/test-command; runtime actions.log/last-crash.txt only; game running clean build; hashes match workspace). Live evidence 06:10–06:17: weaponsAnywhere default ON in L_Lobby (`canUseWeapons=true`, `isInShootingRange=true`, Q spell actor 0→1, Winchester equipped, OFF→false+Empty, ON→true); freezeHold/freezeAll Items n=1 past 3 s, OFF n=0; giftAll 20 each spawned=120 at 2 friends, auto-repeat +5 s spawned=60, OFF stops.  
**v0.5.18 (GitHub source):** Pushed to `main` as `fb887ef` (`fb887ef63a6cff84e3f7447545b873a0b6c6ca63`); packaged as GitHub Release `v0.5.18` (release id 502301246, tag `v0.5.18` at `fb887ef`, <https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.18>): `OutlawMenu-v0.5.18-WithUE4SS.zip` 21,796,380 B SHA-256 `E37B7AF3…`, `OutlawMenu-v0.5.18-ModOnly.zip` 13,055,929 B SHA-256 `A674D313…`, `SHA256SUMS.txt` 198 B — all HTTP 200; API `/releases/latest` = v0.5.18; Pages `built` for `fb887ef` (site shows v0.5.18; README 0.5.18). Live `OutlawMenu` folder = clean v0.5.18 (18 scripts, no DevTest/test-command; runtime actions.log/last-crash.txt only; game running clean build; hashes match workspace). Live evidence 05:37:56 `world/controller changed while menu open: menu closed`; screenshots ffw-v0518-transition/open/closed; giftAll cooldown 05:38:42 blocked / 05:38:44 started.  
**v0.5.17 (GitHub source):** Pushed to `main` as `f5b65a0` (`f5b65a02ebecc729eb5cc94fa7240c94ef82f7e7`); packaged as GitHub Release `v0.5.17` (release id 502283912, tag `v0.5.17` at `f5b65a0`, <https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.17>): `OutlawMenu-v0.5.17-WithUE4SS.zip` 21,793,650 B SHA-256 `67D8C3B4…`, `OutlawMenu-v0.5.17-ModOnly.zip` 13,053,199 B SHA-256 `61F5808F…`, `SHA256SUMS.txt` 198 B — all HTTP 200; API `/releases/latest` = v0.5.17; Pages `built` for `f5b65a0` (site shows v0.5.17 / Stability v0.5.17; README Version 0.5.17). Live `OutlawMenu` folder = clean v0.5.17 (18 scripts, no DevTest/test-command/config; runtime `actions.log` + `last-crash.txt` only; game running clean build; hashes match workspace). LIVE EVIDENCE 05:20–05:26: session start + crash report of `crash_2026_12_29_05_12_38.3569781.dmp`; `journal: no new UE4SS crash dump since previous launch` on next launch + after clean install; simulated newer dump printed last 25 `CRASH:` journal lines; `playerteam:giftAll` solo cooldown `Please wait 2.9 s`; pickup counter clean. Crash analyzed: `crash_2026_12_29_05_12_38.3569781.dmp` = AV `0xc0000005` at `UE4SS.dll+0xc77550` (Lua table lookup, corrupt table pointer) 1.4 s after spawning a Joker at a friend; session had 14 gift-all clicks (~840 pickups), 2 boss spawns, gift pack, noclip, multiple COMBAT toggles active.  
**v0.5.16 (GitHub source):** Pushed to `main` as `551f319`; packaged as GitHub Release `v0.5.16` (release id 502257637, tag `v0.5.16` at `551f319`, <https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.16>): `OutlawMenu-v0.5.16-WithUE4SS.zip` 21,788,095 B SHA-256 `BAEC05EF…`, `OutlawMenu-v0.5.16-ModOnly.zip` 13,047,644 B SHA-256 `C4082533…`, `SHA256SUMS.txt` 198 B — all HTTP 200; API `/releases/latest` = v0.5.16; Pages `built` for `551f319` (site shows v0.5.16 / Gift 10 Each to All; README Version 0.5.16). Live `OutlawMenu` folder = clean v0.5.16 (18 scripts, no DevTest/test-command; game left running with test build in memory — restart to load clean v0.5.16). LIVE EVIDENCE 05:01: `giftAll start friends=2 each gold=10 souls=10 uranium=10 batch=8/type/tick`; `giftAll complete spawned=60 failed=0 elapsed=0.6s Nev g=10 s=10 u=10 failed=0; PeterB g=10 s=10 u=10 failed=0`; v0.5.15 auto features absent (0 code references, 50 ms Aimbot tick).  
**v0.5.15 (reverted, never released):** Local dev build added AUTO SMART AIM / AUTO SHOOT / SENTRY TURRET and changed Aimbot tick 50 ms → 16 ms; user reported the game became very laggy/sluggish and asked to remove them. All v0.5.15 code/docs/hotkey/config/live files were reverted to v0.5.14; GitHub always remained v0.5.14.  
**v0.5.14 (GitHub source):** Pushed to `main` as `58779e2`; packaged as GitHub Release `v0.5.14` (release id 502229713, tag `v0.5.14` at `58779e2`, <https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.14>): `OutlawMenu-v0.5.14-WithUE4SS.zip` 21,787,040 B SHA-256 `D76B5959…`, `OutlawMenu-v0.5.14-ModOnly.zip` 13,046,589 B SHA-256 `4422C66C…`, `SHA256SUMS.txt` 198 B — all HTTP 200; API `/releases/latest` = v0.5.14; Pages `built` for `58779e2` (site shows v0.5.14 / attach to player; README Version 0.5.14). Live `OutlawMenu` folder = clean v0.5.14 (18 scripts, no DevTest/test-command; game left running with test build in memory — restart to load clean v0.5.14). LIVE EVIDENCE 04:35–04:37: `attach ON ... mode=5 headOffset=164.0`; dist 5861→164→(after launch +280) 164→(after W+shoot) 164; ammo 10/113→6/75; `attach detach from Ryder4Dead (manual)`; dist 522; user confirmed friend sees attached player.  
**v0.5.13 (GitHub source):** Pushed to `main` as `27da1ea`; packaged as GitHub Release `v0.5.13` (release id 502220010, tag `v0.5.13` at `27da1ea`, <https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.13>): `OutlawMenu-v0.5.13-WithUE4SS.zip` 21,780,904 B SHA-256 `B5F00331…`, `OutlawMenu-v0.5.13-ModOnly.zip` 13,040,453 B SHA-256 `04602C4E…`, `SHA256SUMS.txt` 198 B — all HTTP 200; API `/releases/latest` = v0.5.13; Pages `built` for `27da1ea` (site shows v0.5.13 / Gift 500 Each to All; README Version 0.5.13). Live `OutlawMenu` folder = clean v0.5.13 (18 scripts, no DevTest/test-command/config; game left running in a session with the test build in memory — restart to load the clean v0.5.13). LIVE EVIDENCE: `L_Map_Redwood` 04:27:51–04:28:10: `giftAll start friends=1 each gold=500 souls=500 uranium=500 batch=8/type/tick`; `giftAll complete spawned=1500 failed=0 elapsed=19.3s Ces1lly0 g=500 s=500 u=500 failed=0`; actors Gold=537/Souls=51/Fuel=500 (liveActors=3667); first attempt 04:25:25 failed (`attempt to index a nil value`) from forward-referenced constants → fixed and re-tested.  
**v0.5.12 (GitHub source):** Pushed to `main` as `c12fd44`; packaged as GitHub Release `v0.5.12` (release id 502211414, tag `v0.5.12` at `c12fd44`, <https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.12>): `OutlawMenu-v0.5.12-WithUE4SS.zip` 21,776,807 B SHA-256 `FDEF496A…`, `OutlawMenu-v0.5.12-ModOnly.zip` 13,036,356 B SHA-256 `C1D3DA3E…`, `SHA256SUMS.txt` 198 B — all HTTP 200; API `/releases/latest` = v0.5.12; Pages `built` for `c12fd44` (site shows v0.5.12/PLAYERS buffs; README Version 0.5.12). Live `OutlawMenu` folder = clean v0.5.12 (18 scripts, no DevTest/test-command/config); game closed. PLAYERS tab expansion live evidence: `buff frozen/lowGravity/speedBoost/voodoo/shroom applied to ... via F_AddBuff_Server (pawn:ok)`; `instinfo:BP_Manager_Buffs_C|BuffList` Items `n=0 -> n=1` (freeze) and `n=2`; `clear buffs ... removed=5 errors=none`; `explosion FX explosionIce2_BreakFreeze_Large at ...`; `boss spawner activated on Cucumis via location:ok`; `spin Cucumis yaw=335`; `gift pack at ...: gold=2 souls=2 uranium=2` (+ `Joker "ACID MASTERY"` in mission); `dropped 3 Uranium`; `move bringAll Masimus/Mifidron at valid coords`; negative tests: PUSH no movement, 9999 dmg capped ~25, LAUNCH ALL origin bug → removed + guard. Screenshot `%TEMP%\ffw-v0512-players.png` shows the 3×8 action grid + 8 team buttons at 2560×1440.  
**v0.5.11 (GitHub source):** Pushed to `main` as `ad4aff4`; packaged as GitHub Release `v0.5.11` (release id 502194442, tag `v0.5.11` at `ad4aff4`, <https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.11>): `OutlawMenu-v0.5.11-WithUE4SS.zip` 21,768,022 B SHA-256 `D5177EF3…`, `OutlawMenu-v0.5.11-ModOnly.zip` 13,027,571 B SHA-256 `B6E66A43…`, `SHA256SUMS.txt` 198 B — all HTTP 200; API `/releases/latest` = v0.5.11; Pages `built` for `ad4aff4` (site shows 14-tab/PLAYERS/v0.5.11). Live `OutlawMenu` folder = clean v0.5.11 (18 scripts, no DevTest/test-command/config). PLAYERS tab live verification summary: `players`/`playersprobe` listed 2–3 players with names; `[Players] move bring ... via F_SetActorLocRot_Server`; `[Players] heal Vant_vortex +20/+76 via F_HealPlayer_Server`; `auto-heal sent to Vant_vortex` (130/130); `revive attempt Vant_vortex (auto) via ps:ok,ghost:ok` → `revive confirmed Vant_vortex (auto) revives=1` (0.3 s); `bonk Vant_vortex -10 hp via F_DamageActor_Server`; `spawned Chair on Clover`; `dropped 3 Gold/Souls at ...`; `spawned joker jokerCdrAcid at Vant_vortex`; `teleport player Clover -> ...`. Engine warning `No owning connection for actor BP_PlayerState_C_...: Function F_RevivePlayer will not be processed` confirmed F_RevivePlayer is a Server RPC — call it only on your own PS (target-PS call removed). Host-side PLAYERS use not separately live-tested.  
**Website simplified (2026-12-29):** `docs/index.html` is now one self-contained static page (~7.5 KB, inline CSS, system fonts, **no JS**, no animations/transitions/shadows/gradients, no external fonts); `docs/styles.css`, `docs/script.js` and 7 unused WebP copies deleted. First view ~104 KB total (HTML + hero + 3 lazy thumbs). Verified in headless Chromium desktop 1365×768 (DOMContentLoaded ~16 ms, no overflow) and mobile 390×844. Docs updated: `AGENTS.md`, `docs/DEVELOPING.md`, `CHANGELOG.md`, `TEST-EVIDENCE.md`. **Pushed as `e74653b`; Pages build `built`; live check: 7,501 bytes HTML, 0 scripts, 0 stylesheet links, 4 images (~97 KB), DCL 83 ms, no overflow.**  
**v0.5.10 (GitHub source):** co-op host/guest support (removed `isHostPlayer` gate from `DropLoop.missionReady`/`toggleLoop` and `Cheats` god toggle/apply/tick; `DropLoop.state()` returns `friendsOnly=true, isHost`; `Cheats.isGodModeOn()`; `SelfRevive.tick` also runs with God Mode ON and `state().godSafety`; `VERSION='0.5.10'`; DevTest `dropstate` logs `friendsOnly=`, `selfrevive` logs `godSafety=`). README simplified, `docs/REFERENCE.md` created from old README details, `AGENTS.md`/`docs/DEVELOPING.md`/`docs/TESTING.md`/`docs/index.html` updated. Live Woodlands test: God Mode ON + Self Revive OFF -> `godSafety=true`, forced death -> `auto revived #1`; Drop Loop ON 16 dropped / 15 pulled / 0 failed; Self Revive toggle -> `auto revived #2`; `resetcheats` clean; live install restored clean v0.5.7 + saves restored. **Pushed to GitHub `main` as commit `80d79ee` (2026-12-29); Pages build `built` for `80d79ee`; live site verified: co-op wording present, 0 keyframes/backdrop-filter, 0 setInterval/setTimeout; live README 5,852 bytes / 82 lines, `docs/REFERENCE.md` 63,083 bytes / 409 lines.** **Packaged as GitHub Release `v0.5.10` on 2026-12-29 (release id 502163352, tag `v0.5.10` at commit `0cd10b5`, <https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.10>): assets `OutlawMenu-v0.5.10-WithUE4SS.zip` (21,748,129 B, SHA-256 `0EAF9DC3…`), `OutlawMenu-v0.5.10-ModOnly.zip` (13,007,678 B, SHA-256 `7CBCA172…`), `SHA256SUMS.txt`; API `/releases/latest` = v0.5.10, all assets HTTP 200; Nexus stays v0.5.7.**  
**Baseline status (v0.5.7):** adds the **Mission Item Drop Loop** on the MISSION tab
(`OutlawMenu\Scripts\DropLoop.lua`, 17th mod script) — drops the three in-mission HUD
pickups as real world pickup actors around the player and lets the game collect them:
Gold `BP_Pickable_Gold_C` (`pickedUpGolds`), Souls `BP_Pickable_Soul_C` (`pickedUpSouls`),
Uranium `BP_Pickable_Fuel_C` (`pickedUpUranium`, internally "Fuel"). Select any of
GOLD / SOULS / URANIUM (default Gold only), DROP LOOP ON/OFF, Drop every 0.10–2.00 s
(0.05 steps, default 0.30 s), Amount per drop 1–10 (default 1; presets 1/2/5/10).
Spawns via `BP_PlayerState_C.F_SpawnActor_Server` on a 105 cm ring at Z −50; new actors
are tracked (`FindAllOf` diff) and any that drift >110 cm from the player are set back to
the player's feet with `K2_SetActorLocation` (≤3 s) so the game's ~185 cm pickup magnet
collects them. Mission-only; auto-stops on mission end; `RESET ALL CHEATS` resets it.
Verified Woodlands: Gold 67 dropped → 67 collected; all three at 0.30 s / 5 per drop:
682 dropped → HUD 272/205/205; all three at 0.10 s / 1: 910 → 348/281/281; auto-stop on
Return to Saloon; `docs\screenshots\tab-mission.jpg` refreshed from the clean v0.5.7
build (other 11 tab screenshots unchanged). Pre-change scripts preserved in
`backups\v0.5.6-pre-drop-loop\Scripts\`. Full record: `research/test-round-8.md` and
`TEST-EVIDENCE.md` v0.5.7 section.
**v0.5.6 published state (previous published release — superseded by v0.5.7 on Nexus Mods and GitHub):** v0.5.6 is a presentation / screenshots release — no gameplay
changes from v0.5.5. The menu header now shows only `FAR FAR WEST 0.4.0.2` (no mod
version) and the SETTINGS footer no longer shows a version, so tab screenshots stay valid
across releases; all 12 tab screenshots were re-captured fresh from the clean v0.5.6
build; COMBAT tab note reworded (Rapid Fire / Infinite Ammo / No Spell CD / Self Revive).
Nexus title/summary/description were reworked so the mod is presented as the general
all-in-one 12-tab **Outlaw Menu** mod menu (Self Revive is just one COMBAT toggle, not in
the title/summary or a standalone headline section); new version-free header banner and
12 fresh tab screenshots in the gallery; v0.5.6 files uploaded (v0.5.2 archived under
Previous files). Source/docs/screenshots/installer pushed to public GitHub
`jlaiii/far-far-west-outlaw-menu` with a v0.5.6 GitHub Release.
**Live verification (2026-12-28 ~23:45):** canonical Nexus URL
`https://www.nexusmods.com/farfarwest/mods/153` (the `/games/farfarwest/...` form 404s)
shows title `Outlaw Menu - All-in-One Cheat Menu`, Version `0.5.6`, new version-free
header, `IMAGES 12` (fresh tab screenshots, RESOURCES tab = thumbnail), new short
description and description; Files tab: Main `Outlaw Menu v0.5.6 - With UE4SS
(Recommended)` 20.9 MB 0.5.6 downloadable, Optional `Outlaw Menu v0.5.6 - ModOnly (For
Existing UE4SS)` 12.5 MB 0.5.6 — Nexus reported "Virus scanning is in progress" for the
Optional file at verification time (becomes downloadable once Nexus finishes scanning);
v0.5.2 files archived under Previous files. GitHub: public repo
`https://github.com/jlaiii/far-far-west-outlaw-menu` (branch `main`, 2 commits) + release
`https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.6` carrying both
zips and `SHA256SUMS.txt`.
**v0.5.5 adds Infinite Ammo:** COMBAT
gains a 9th toggle **Infinite Ammo** (`Cheats.lua` `infiniteAmmo`) that pins both weapon
slots' magazine and reserve ammo to their max in `S_PlayerRuntimeStats.datasWepA/B`
(`S_ItemDatas` `currentMagazineAmmos`/`currentTotalAmmos`) on the ~16 ms fast tick and
calls `F_RefillAllAmmo_OwningClient` on the 150 ms tick, so ammo never runs out and
auto-reload never starts even while holding Rapid Fire; nothing is saved/restored. The
COMBAT tab was reflowed for 9 toggles (34 px toggles/actions, updated note line).
`Cheats.ammoState()` + DevTest `ammostate` added; `state` lists `infiniteAmmo`.
**v0.5.4 adds Rapid Fire and raises Jump
Height to x30:** COMBAT gains an 8th toggle **Rapid Fire** (`Cheats.lua` `rapidFire`) that
caps the equipped weapon's `fireRate` (shot interval) at 0.07 s (~14 shots/sec) and restores
the original per weapon actor on OFF/RESET/reset/weapon switch/world change; the game's own
hold-to-shoot loop reads `fireRate` live, so holding sprays and quick taps fire immediately,
with normal ammo use and reloads (pair with No Reload for endless spray). It only patches
when `canUseWeapons == true` (lobby `BP_Item_Empty` untouched; saloon ON auto-applies when
the mission weapon appears). Calling `F_Child_Shoot` directly from Lua bypassed the delay
(≈23 shots/sec) and is intentionally not used. MOVEMENT **Jump Height** range is now
**x0.5–x30** (0.25× steps to x3, then 1× steps; `JumpZVelocity` 840 → 25,200 at x30; reset
→ 840). `tools\DevTest.lua` (local-only) gained `rapidstate`; `state` lists `rapidFire`.
**v0.5.3 makes Combat Noclip flight smooth:** the
flight update runs on UE4SS's frame loop (`LoopInGameThreadAfterFrames(1, ...)`,
engine-tick hook) once per rendered frame and steps with the engine's real frame delta
(`UGameplayStatics.GetWorldDeltaSeconds`, `os.clock()` fallback, 0.1 s hitch cap), replacing
the v0.5.1/v0.5.2 16 ms wall-clock timer that skipped frames above ~62 FPS and made the
character snap forward in bursts. Falls back to the 16 ms timer when the frame loop is
unavailable (`frameLoop=0`). Enable log ends `cameraFlight=1 frameLoop=1`; disable log
reports `updates=N avgFrame=..ms maxFrame=..ms driver=frame|delay16`; startup logs
`combat noclip driver: per-frame engine tick loop`.
**v0.5.2 adds a rebindable Combat Noclip toggle hotkey:** default **H** toggles Combat
Noclip on/off in game (menu open or closed) via the same toggle path as the MOVEMENT
button. Rebind in **SETTINGS → NOCLIP & COMBAT HOTKEYS**; saved as `combatKey=H` in
`config.txt`, with conflict checks against Noclip/Teleport hotkeys. Movement keys remain
fixed W/S/A/D, Space/Left Ctrl and R (no movement-key rebinding in final scope).
v0.5.1 fixed **Combat Noclip camera-look flight:** `MaxFlySpeed=0` neutralizes the game's
yaw-only input and a 16 ms loop translates the real character along the full 3D camera
look vector with smoothed velocity (W/S follow pitch+yaw, A/D strafe, Space/Ctrl vertical,
presets + R boost apply, Teleport resets velocity). v0.5.0 added **Self Revive** from
Nexus mod 151 (`SelfRevive.lua` + COMBAT toggle + passive Y/N prompt overlay: solo time
freeze, Y revive with 3s protection, N decline, co-op no-freeze path untested live).
v0.4.0 reorganized the menu into 12 tabs, reimplemented built-in cheat-menu features,
fixed the Combat Noclip jump/fall-through bug, hardened No Spell Cooldown, and added the
one-click installer. `main.lua` declares `VERSION = '0.5.6'`; the v0.5.6 release was
built with `tools\build-release.ps1`, clean-installed from `release\build-full`, and
clean-launch smoke-tested. The **v0.1.0** through **v0.5.5** releases/backups remain
untouched as rollback points.

## Read this first

Work in this project:

```text
C:\Users\PC\OneDrive\Documents\deepseek-harness\default-workspace\ffw-menu-mod
```

Do **not** edit the DeepSeek Harness application checkout. It is unrelated to the mod.

This project is **not a git repository**. There is no undo history beyond files,
backups, and the known-good packages. Make backups before destructive or large
changes; do not delete `research/`, `vendor/`, or the release archives.

The v0.1.0 known-good snapshot is preserved and must **not** be overwritten:

- `backups\ffw-menu-mod-v0.1.0-known-good-2026-12-28\`
- `backups\OutlawMenu-v0.1.0-known-good-2026-12-28.zip`
- `backups\RESTORE-v0.1.0.ps1` (one-command restore; `-FullLoader` to replace loader)
- `backups\README-RESTORE.md`, `backups\SHA256SUMS.txt`
- off-project copy: `C:\Users\PC\OneDrive\Documents\ffw-menu-mod-backups\v0.1.0-known-good\`
- v0.2.0 snapshot: `backups\v0.2.0-known-good-2026-12-28\` (OutlawMenu, docs, release zips, SHA256SUMS)

Read these next:

- `README.md` — user-facing behavior, tabs, controls, limitations.
- `CHANGELOG.md` — v0.5.6/v0.5.5/v0.5.4/v0.5.3/v0.5.2/v0.5.1/v0.5.0/v0.4.0/v0.3.0/v0.2.0/v0.1.0 feature/fix lists.
- `TEST-EVIDENCE.md` — v0.5.6 evidence (top), preserved v0.5.5–v0.1.0 sections below.
- `research/v03-probe.md`, `research/test-round-3.md`, `research/v04-probe.md`, `research/test-round-4.md`, `research/v05-probe.md`, `research/test-round-5.md`, `research/v06-selfrevive-probe.md`, `research/test-round-6.md`, `research/test-round-7.md` — detailed live probe/test records.
- `OutlawMenu\Scripts\main.lua` — 13-tab menu, actions, hotkeys (N/J/H + rebindable Noclip/Combat-toggle/Teleport), config (`noclipKey`, `noclipSpeed`, `teleportKey`, `combatKey`), startup.
- `OutlawMenu\Scripts\CheatMenu.lua` — built-in cheat-menu equivalents (Finish Objective, Call Extraction, Spawn Boss/Modifier, Uranium, Storm, End Mission Win, Return, Reveal Map, Disturbance, Unlock Challenges/Difficulties).
- `OutlawMenu\Scripts\SelfRevive.lua` — Self Revive (Nexus mod 151), automatic since v0.5.8: ghost/lethal detection, `F_Revive_Server`, health/shield restore, 3s protection, 0.5 s revive cooldown, failed-revive `ignoredPawn`/`lastError`, reset cleanup. (The v0.5.0–v0.5.7 Y/N prompt overlay, solo time freeze and key routing were removed.)
- `release\INSTALL-OUTLAW-MENU.bat` + `release\install-outlaw-menu.ps1` — one-click installer packaged in both archives.
- `OutlawMenu\Scripts\Cheats.lua` — combat toggles/actions and movement values (`youNormalSpeed`, `thirdPersonDistance`, `damage`, `fov`, `fastTick`).
- `OutlawMenu\Scripts\World.lua` — weather/time-of-day atmosphere presets, prop spawner/cleanup, Rainbow Trail tint, Giant Heads honest-unavailable.
- `OutlawMenu\Scripts\Teleport.lua` — teleport-to-look (trace + safe landing), objective/boss area teleport.
- `OutlawMenu\Scripts\Noclip.lua` — free-camera Noclip + speed presets + Combat Noclip (camera-look 3D flight: `MaxFlySpeed=0`, 16 ms smoothed direct translation along camera pitch+yaw; W/S follow look, A/D strafe, Space/Ctrl vertical, collision off, presets/boost, teleport motion reset; movement keys fixed).
- `OutlawMenu\Scripts\Aimbot.lua` — aim assist, shoot smooth/switch delay/breakaway, All Crits, Ricochet Auto-Aim, Bow Homing probe, filters, ESP.
- `OutlawMenu\Scripts\PlayerProgress.lua` — resources, hero/weapon/magic levels.
- `OutlawMenu\Scripts\Jokers.lua` + `JokerData.lua` — 153-Joker catalog/browser/spawner.
- `OutlawMenu\Scripts\Hud.lua` — HUD refresh (inventory cache + widget updates).
- `tools\DevTest.lua` — local test helper; **never ship it**.

At final handoff the game was closed (no `FarFarWest-Win64-Shipping` process). The
user tests on the same PC; check `Get-Process FarFarWest-Win64-Shipping` before
restarting or modifying the live install.

## Game and install

| Item | Value |
| --- | --- |
| Game | Far Far West 0.4.0.2, Steam build 27610343 |
| Engine | Unreal Engine 5.8.4, executable CL 5353 |
| Steam AppID | `3124540` |
| Win64 folder | `C:\Program Files (x86)\Steam\steamapps\common\FarFarWest\FarFarWest\Binaries\Win64` |
| Live mod folder | `...\Win64\ue4ss\Mods\OutlawMenu` |
| Live log | `...\Win64\ue4ss\UE4SS.log` |
| Loader | UE4SS v3.0.1-1183, Git SHA `cdbc0b66` |
| Loader settings/signatures | halu103/farfarwest-frostburn-modkit v1.2.8 |

Launch with:

```powershell
Start-Process 'steam://rungameid/3124540'
```

Title-screen flow (client coordinates on the tested 2560x1440 display; background
`PostMessage` clicks worked for these, e.g. `Temp\ffw-click.ps1`):

1. EULA/notice "OK, NOW LET ME PLAY PLEASE": `(1281, 1157)`
2. `CREATE SESSION`: `(475, 575)`
3. `OFFLINE/LAN`: `(1282, 967)`
4. Wait about 22 seconds to reach the saloon.

Press **Insert** or **F8** for the menu, and **N** for Noclip. The title buttons
were also reachable via the foreground key helper (`SetForegroundWindow` +
`keybd_event`) for F8/N in the clean smoke test. DevTest with `autoOpened`
auto-opens the menu once the player pawn exists.

The release does not auto-open the menu. Press **Insert** or **F8**. The menu is
980×740 centered (clamped to 760×560 minimum on smaller viewports), 10 tabs.

### Live install state

The current local release build (v0.5.7) is clean-installed from `release\build-full` (live
state verified 2026-12-29; see "v0.5.7 local release state" below). A clean live `OutlawMenu` folder
contains **20 files**:

- `enabled.txt`
- `licenses\FFWTools-MIT.txt`
- `licenses\FFWTrainer-MIT.txt`
- `Scripts\Aimbot.lua`, `CanvasView.lua`, `CheatMenu.lua`, `Cheats.lua`, `DropLoop.lua`, `Economy.lua`, `Hud.lua`,
  `JokerData.lua`, `Jokers.lua`, `MousePanel.lua`, `Noclip.lua`,
  `PlayerProgress.lua`, `SelfRevive.lua`, `Teleport.lua`, `Util.lua`, `World.lua`, `main.lua`

No `config.txt`, `test-command.txt`, `Scripts\DevTest.lua`, logs, or crash dumps.

## Current feature set (v0.5.7)

Tabs (13): **RESOURCES, PROGRESS, JOKERS, COMBAT, AIM & ESP, MOVEMENT, CHARACTER, WORLD, MISSION, PROPS, TELEPORT, SETTINGS, ABOUT**.
All v0.1.0–v0.5.6 features are preserved. **v0.5.7 Mission Item Drop Loop (MISSION tab,
bottom panel, `DropLoop.lua`):** GOLD / SOULS / URANIUM toggles (default Gold only),
DROP LOOP ON/OFF (mission only), Drop every 0.10–2.00 s (0.05 steps, default 0.30 s),
Amount per drop 1–10 (default 1; 1/2/5/10 presets). Drops the real pickup actors
`BP_Pickable_Gold_C` / `BP_Pickable_Soul_C` / `BP_Pickable_Fuel_C` (Uranium) around the
player via `BP_PlayerState_C.F_SpawnActor_Server` on a 105 cm ring at Z −50; spawned actors
are tracked (`FindAllOf` diff) and any >110 cm from the player are set back to the player's
feet (`K2_SetActorLocation`, ≤3 s) so the game's ~185 cm pickup magnet collects them
(`pickedUpGolds/Souls/Uranium`). Auto-stops when leaving the mission; `RESET ALL CHEATS`
stops and resets it. See `research/test-round-8.md`.
**v0.5.1 Combat Noclip flight fix:** W/S move
smoothly along the full 3D camera look direction (pitch + yaw incl. up/down), A/D strafe
horizontally, Space/Left Ctrl explicit vertical, velocity smoothed (30/s accelerate,
36/s stop), 16 ms update loop, MaxFlySpeed=0 neutralizes native yaw-only input, presets +
R boost apply to camera-flight speed, Teleport resets velocity, enable log has
`cameraFlight=1`. v0.5.0 additions (see README/CHANGELOG for details):

- **Self Revive (Nexus mod 151), COMBAT toggle:** intercepts lethal hits when the game replaces the pawn with `BP_PlayerGhost_C` (before legacy leaderboard), shows a centered passive YES/NO prompt overlay (`Y` = revive, `N` = die) above menu/ESP, freezes solo time via `SetGlobalTimeDilation(0.0001)` (restores previous TD on answer/disable/reset/mission end), on Y calls `BP_PlayerGhost_C.F_Revive_Server()`, restores `playerHeal` to max + shield, grants 3 s protection via `ps.invincible=true` (keeps God Mode if on), restores TD on new pawn, mission continues; N sets `ignoredPawn` tracking so the same death does not re-prompt and reaches the normal leaderboard. Works with menu open/closed; Y/N keys take priority over Noclip/Teleport hotkeys. Co-op path skips time freeze when `PlayerArray` > 1 and attempts `F_Revive_Server` on the ghost (co-op not live-tested).

### Feature set below (preserved v0.4.0/v0.3.0/v0.2.0/v0.1.0)

- **12-tab reorganization:** AIMBOT renamed **AIM & ESP**; **CHARACTER** = Third Person/Dist, FOV, Damage, Player Size, Giant Heads, Rainbow Trail; **WORLD** = Time/Weather/Restore Sky + Reveal Map + Start/Stop Storm Event; **MISSION** = Finish Objective, Call Extraction, Spawn Boss, Spawn Modifier, End Mission (Win), Add 10 Uranium, Add Disturbance, Return to Saloon; **MOVEMENT** = Noclip/presets/Combat Noclip + Run/Jump/Low Gravity/Slow Motion/You at Normal Speed; **COMBAT** = 6 toggles + Kill All/Heal/Refill Ammo/Reset Spell Cooldowns; **PROGRESS** adds Stats Cap +60 and Save Unlocks (Unlock All Challenges/Difficulties).
- **Built-in cheat-menu equivalents (`CheatMenu.lua`)** verified live in Woodlands (Finish Objective, Extraction, Spawn Boss via `BP_BossSpawner_C.F_Activate`, Spawn Modifier, Uranium, Storm start/stop, End Mission Win, Return, Reveal Map, Unlock challenges/difficulties). Honest gaps: End Game LOSE, Reset Save File, Open Shader Map, lobby shop/debug buttons; Add Disturbance has no visible offline effect.
- **Combat Noclip jump fix:** zeroes `JumpZVelocity`, `GravityScale`, `JumpMaxCount` while flying (restores 840/1.25/1 on off), `StopMovementImmediately` on mode change; Space climbs without falling through the ground.
- **No Spell Cooldown:** 16 ms `fastTick` keeps cooldowns 0 (spam verified); new one-shot Reset Spell Cooldowns + Refill Ammo actions.
- **One-click installer:** `release\INSTALL-OUTLAW-MENU.bat` + `release\install-outlaw-menu.ps1` packaged in both archives and desktop folder (auto-find via Steam registry/libraryfolders, UAC self-elevation, backup to `Win64\OutlawMenu-Backups\<timestamp>\`, full/mod-only install, config preservation, verification, optional launch). Tested on temp folders.
- **Screenshots of all 12 tabs:** `docs\screenshots\tab-resources.jpg` … `tab-settings.jpg`.

### Feature set below (preserved v0.3.0/v0.2.0/v0.1.0)

- **MOVEMENT:** Noclip speed presets **5× (default), 6×, 8×, 10×, 12×, 15×**, applied live and saved as `noclipSpeed=`; **COMBAT NOCLIP** toggle flying the real character (`MovementMode=5`, collision off, weapons/spells/HUD active; W A S D flight, Space/Left Ctrl vertical, R boost, shared speed presets; restores collision then Walking on off).
- **FUN:** Time of Day (Day/Dusk/Night/Default), Weather (Normal/Rain/Storm/Fog/Clear), Restore Original Sky, Third Person Dist, You at Normal Speed, Damage, Field of View, Giant Heads (honest-unavailable), Rainbow Trail (bulletColor tint approximation).
- **PROPS:** 14-prop catalog, navigation, spawn 150 cm ahead, quick spawn, clear tracked props (cap 30).
- **TELEPORT:** Teleport to Look (rebindable key, default **J**), Teleport to Objective, Teleport to Boss (Woodlands mission area classes). Freecam Noclip + teleport exits freecam at destination; Combat Noclip stays flying.
- **AIMBOT:** Shoot Smoothing 20–100%, Switch Delay 0–0.5 s, Breakaway 1.5–8°, All Crits (bone-list union + arrow `isCritical`), Ricochet Auto-Aim (`ricochetsLeft` + nearest-enemy call), Bow Homing honest-unavailable.
- **CONFIG:** `config.txt` now stores `noclipKey=`, `noclipSpeed=`, `teleportKey=`; conflicting Noclip/Teleport keys are rejected; old configs without `teleportKey` default to J (or K if Noclip is J).

### Feature set below (preserved v0.2.0/v0.1.0)

### RESOURCES

- Gold & Souls presets unchanged: **10K / 100K / 1M / 999M**, immediate apply,
  HUD refresh, save through the game. No text entry.
- Other resources with **+100 / +1K / +100K / MAX** (MAX = 9,999,999):
  - Blueprints (`moneyBlueprint`)
  - Quest Tokens (`moneyQuestToken`)
  - XP Tickets (`moneyTicket`)
  - Fishcoins (`moneyFishCoin`)
  - Jingle Bells (`moneyJingleBell`)
- Saloon-only permanent writes; missing rows are appended; verified with the native
  inventory getter + `F_ForceSave` + save-object read-back.
- HUD refresh via `BPFL_PlayerDatas_C.F_RefreshInventoryCache` + `UI_Equipment_PlayerStats_C`
  `F_Update*` + `F_Refresh`; verified live for tickets, fishcoins, level and currencies.
- Gold/Souls were verified in the saloon; not re-tested in a mission.

### PROGRESS

- Hero Level **MAX LEVEL** → level 100 = 99,000 XP (`itemHero`).
- Equipped weapon **MAX LEVEL**, **+1K XP**, **+10K XP**.
- **MAX ALL WEAPONS** → 14 weapon rows at 99,000 XP (`itemPistol`,
  `itemQuadCylinder`, `itemShotgun`, `itemLongRanger`, `itemMinigun`,
  `itemWinchester`, `itemKnuckles`, `itemLasso`, `itemBanjo`, `itemBow`,
  `itemDualRevolver`, `itemBoomerang`, `itemSheriffStar`, `itemJetpack`).
- **MAX ALL MAGIC** → 6 magic rows at 99,000 XP (`itemAcid`, `itemElec`,
  `itemFire`, `itemVoodoo`, `itemCactus`, `itemIce`).
- Max-all actions append missing rows for unowned items (observed 118→129 rows
  during tests).
- Stat Points / Joker Slots buttons show clear unavailable messages (no verified
  editable field/key on 0.4.0.2). Prestige is not stored in `S_PlayerProgress`;
  prestige rows are hidden and actions report unavailable.
- Saloon-only (`canApply=false` in missions: "Return to the saloon to edit permanent progress.").

### JOKERS

- 153 collectible Jokers in `JokerData.lua`, generated from FFWTrainer's
  0.3.0.7 card data (`Cards.lua` + `CardText.lua`).
- Browse `<< < > >>` (name, rarity, slots, index/total). Browsing and mode work in
  the saloon; spawning is mission-only (`canSpawn` requires non-lobby pawn and valid
  `refChallengeManager`).
- **DIRECT** → `F_AddJokerRuntime_Server(FName(id), true, true)`; verified in
  Woodlands: adds to `AC_PlayerStateJoker.playerLocalJokers` (persistent
  `itemHeroJokers` unchanged).
- **GROUND** → `F_SpawnJoker_Server(location, rarityByte, FName(id), true)` 150 cm
  ahead, 150 cm horizontal forward, Z-30; 10 nearby-drop guard (`BP_Pickable_Joker_C`
  within 2000); 2-second cooldown reserved before the native call. Verified in
  Woodlands: created `BP_Pickable_Joker_Dropped_C`. **Ground pickup not tested.**

### COMBAT

- Toggles (2-column grid):
  - **God Mode** — `playerState.invincible=true` + tops up `playerHeal`/shield, re-applied every 150 ms tick. **Offline / own hosted session only (v0.5.8):** guest sessions (`BP_PlayerState_C.isHost == false`) disable the toggle with a reason, refuse `applyGod`, and the tick auto-disables it if you join someone else's lobby.
  - **Infinite Dash** — `jumpsLeft`/`currentDashLeft`/`maxDash=9`; restores maxDash.
  - **No Reload** — `F_RefillAllAmmo_OwningClient` while on (mission-verified).
  - **No Recoil** — zeroes `weaponRecoil` and item `T_RecoilAlpha_Alpha` timeline.
  - **No Spell CD** — zeroes `cooldownSpellA/B/C`.
  - **Freeze AI** — enemy `CustomTimeDilation=0.0001`, restores 1.0 (verified 19
    mission enemies + training targets).
  - **3rd Person** — `F_SetThirdPersonMode(Enabled)`.
  - **Stats Cap +60** — saloon-only; `UI_Equipment_Item_C.amountAvailableUpgrades=-1`
    + upgrade label refresh; hook registers. **Live UI widget patch untested**
    (upgrade menu was not opened).
- Actions:
  - **Kill All Enemies** — `F_DestroyEnemy`; 24 destroyed in Woodlands; skips saloon
    training dummies.
  - **Heal to Full** — restores health and shield.
  - **Reveal Map** — `BP_GameState_C.mapRevealed=true`.
- Toggles re-apply on pawn/playerState changes; cheats tick while the menu is closed.
- Note: UE4SS exposes reflected UFunctions as callable `userdata`; `Cheats.lua` has
  `isCallable()` and uses `F_UpdateSpeed(0)`/`F_UpdateGravity(0)` (one numeric arg).

### AIMBOT

- Master **AIM ASSIST**; requires mission/usable weapon (`canUseWeapons` is false in
  the saloon lobby).
- **MODE** HOLD AIM / ALWAYS (`SetControlRotation`); **PRIORITY** SMART / BOSS /
  SPECIALS / CROSSHAIR.
- **FOV** 5–45° (step 5, default 20); **Smoothing** 15–100% (step 5, default 70);
  **Heal Bell HP** 20–100 / ALWAYS (step 5, default 75); **Ricochets** 0–6 (step 1,
  default 2 — stored/displayed setting only).
- Target filters **ENEMIES / PIGS+BELLS / GIFTS** (name-based heuristics).
- **ESP** — passive UMG overlay (names + distance); no MousePanel/input capture;
  verified saloon dummies + mission enemies.
- **AUTO-PAUSE** default on (pauses on menu open, active cursor unless aiming,
  reloading, unusable weapon).
- **ALL CRITS / BOW HOMING / RICOCHET AUTO-AIM** → "Not available on this game build."
  (no verified mechanism; Blueprint-function hooks do not fire on 0.4.0.2 UE4SS).
- No line-of-sight check. Special-class target heuristics (pigs/bells/gifts) were not
  observed live in the saloon. Weakspot bones verified for saloon training targets
  only (`DEF_Head`/`Head`/etc., fallback +50 cm).
- Transient benign log `[Aimbot] class discovery failed: nil` can appear once while
  ESP is enabled during mission travel; self-corrects at the next class refresh.

### MOVEMENT

- **Noclip** preserved exactly (see camera/FOV details below): 5× speed, R 2× boost,
  exit-at-camera (100 cm forward spawn), clear view, no-zoom entry/exit FOV guard,
  rebindable N hotkey (`config.txt` `noclipKey=<id>`), Insert/F8 menu.
- **FUN** controls:
  - **Run Speed** x1–x5 (0.5 steps): `buffMoveSpeed = baseWalk * (mult - 1)`,
    `F_UpdateSpeed(0)`; x1.5 verified `MaxWalkSpeed` 605 → 907.5.
  - **Jump Height** x0.5–x3 (0.25 steps): `JumpZVelocity` 840 → 1260 at 1.5×.
  - **Low Gravity** toggle: `buffGravity=-0.65`, `F_UpdateGravity(0)`,
    `GravityScale` 1.25 → 0.6.
  - **Player Size** x0.5–x3 (0.25 steps): `SetActorScale3D`; 1.5× verified.
  - **Slow Motion** 20–100% (10 steps): `GameplayStatics` time dilation; 0.8
    verified (1.0 → 0.8 → 1.0).
  - Each row has `-`, `+`, `RESET`.

### SETTINGS

- Noclip key rebind button (moved from Noclip panel; behavior/config unchanged).
- **RESET ALL CHEATS** (toggles off, movement values restored).
- Offline/client-side notes, menu keys, version line.

### Runtime loading

Startup loads `main.lua` and its modules: `Util.lua`, `Economy.lua`, `Hud.lua`,
`Noclip.lua`, `CanvasView.lua`, `MousePanel.lua`, `Cheats.lua`, `PlayerProgress.lua`,
`Jokers.lua` (loads `JokerData.lua`), `Aimbot.lua`. If `Scripts\DevTest.lua` exists
it is loaded and auto-opens the menu — local development only, never shipped.
`CanvasView.lua`/`MousePanel.lua` have the z-order fix (`SetZOrder`); `Hud.lua` has
the extended `refreshProgress` path.

## Code map

| File | Purpose |
| --- | --- |
| `OutlawMenu\Scripts\main.lua` | Menu state, 13-tab rendering (980×740, 760×560 min), actions, click routing, Noclip/Teleport hotkeys + rebinding/config, startup, ESP overlay, loops (boost, combat noclip per-frame `LoopInGameThreadAfterFrames(1, ...)` engine-tick loop with 16 ms fallback, cheat fastTick 16 ms, world tick 150 ms). |
| `OutlawMenu\Scripts\CheatMenu.lua` | Built-in cheat-menu equivalents: Finish Objective, Call Extraction, Spawn Boss, Spawn Modifier, Add Uranium, Add Disturbance, End Mission Win, Return to Saloon, Start/Stop Storm Event, Reveal Map, Unlock All Challenges/Difficulties, state/reset. |
| `OutlawMenu\Scripts\SelfRevive.lua` | Self Revive (Nexus mod 151), automatic since v0.5.8: ghost/lethal detection, `F_Revive_Server`, health/shield restore, 3s protection, 0.5 s revive cooldown, failed-revive `ignoredPawn`/`lastError`, reset cleanup. (v0.5.0–v0.5.7 prompt/solo-freeze removed.) |
| `OutlawMenu\Scripts\Cheats.lua` | Combat toggles/actions (incl. refillAmmo/resetSpellCd, v0.5.4 Rapid Fire `rapidFire` capping weapon `fireRate` at 0.07 s with saved/restored originals; `rapidState()` diagnostic; v0.5.5 Infinite Ammo `infiniteAmmo` pinning both weapon slots' mag/reserve ammo to max on the fast tick + native refill on the 150 ms tick; `ammoState()` diagnostic), movement values + thirdPersonDistance/damage/fov/youNormalSpeed (Jump Height now x0.5–x30 with 0.25× steps to x3 then 1× steps), `fastTick` FOV/time-dilation/noSpellCd/infiniteAmmo reapply, Stats Cap +60 hook/patch, reset/reapply, availability/state. |
| `OutlawMenu\Scripts\World.lua` | Weather/time-of-day atmosphere presets + snapshot restore, 14-prop spawner/cleanup, Rainbow Trail bulletColor tint, Giant Heads honest-unavailable, `resetAll`. |
| `OutlawMenu\Scripts\Teleport.lua` | Teleport-to-look (line trace + capsule-safe landing/sky fallback), objective/boss area resolution via `BP_GameState_C.activeMission`, freecam/combat handling, state. |
| `OutlawMenu\Scripts\PlayerProgress.lua` | Resource add/set with row append + native verify/save read-back; hero/weapon/magic levels; unavailable stat/joker/prestige messages. |
| `OutlawMenu\Scripts\Jokers.lua` | Joker catalog load, browse/mode, mission-gated DIRECT/GROUND spawn, cooldown/drop guard. |
| `OutlawMenu\Scripts\JokerData.lua` | 153 collectible Joker entries (id, name, rarity byte, slots) from FFWTrainer 0.3.0.7 data. |
| `OutlawMenu\Scripts\Aimbot.lua` | Aim assist (HOLD/ALWAYS, priority, FOV, smooth, shootSmooth, switchDelay, breakaway, heal-bell), target filters/class discovery, ESP, All Crits, Ricochet Auto-Aim, Bow Homing probe. |
| `OutlawMenu\Scripts\Noclip.lua` | Free-camera spawn/remove, speed presets 5–15× shared via `setSpeedMultiplier`, R boost, camera FOV entry/exit guard; Combat Noclip (Flying mode, collision off, JumpZVelocity/GravityScale/JumpMaxCount zeroed while active and restored on off, vertical Space/Ctrl, R boost, restore; v0.5.3 frame-synced camera-look translation with `GetWorldDeltaSeconds` dt, `setFrameLoop`/`isFrameLoop`, update/dt stats in `getCombatDebug`). |
| `OutlawMenu\Scripts\Economy.lua` | Finds inventory rows, reads/writes Gold and Souls, calls game save. |
| `OutlawMenu\Scripts\Hud.lua` | HUD refresh: `F_RefreshInventoryCache` + `F_Update*` + `F_Refresh`; `refreshProgress`. |
| `OutlawMenu\Scripts\CanvasView.lua` | UMG canvas rendering, z-order (`SetZOrder`), passive overlay support, viewport fallback. |
| `OutlawMenu\Scripts\MousePanel.lua` | Custom mouse-panel hit-testing (legacy Blueprint click hook disabled), z passed through. |
| `OutlawMenu\Scripts\Util.lua` | Reflection/object helpers. |
| `OutlawMenu\enabled.txt` | UE4SS mod enable file. |
| `OutlawMenu\licenses\FFWTools-MIT.txt` | FFWTools license (CanvasView/MousePanel). |
| `OutlawMenu\licenses\FFWTrainer-MIT.txt` | FFWTrainer license (JokerData + adapted patterns). |
| `tools\DevTest.lua` | Local-only command-file test helper and diagnostics. **Never ship.** |
| `tools\check_lua.py` | Lua syntax checker using bundled `tools\pylibs`. |
| `tools\build-release.ps1` | Builds both archives, includes + verifies one-click installer scripts (`release\INSTALL-OUTLAW-MENU.bat`, `release\install-outlaw-menu.ps1`), verifies docs/screenshots, optionally refreshes the desktop package. |
| `release\INSTALL-OUTLAW-MENU.bat` + `release\install-outlaw-menu.ps1` | One-click installer: finds Far Far West via Steam registry/libraryfolders, self-elevates, backs up existing files, installs full/mod-only package, preserves config.txt, verifies, offers launch. |

Lua syntax check:

```powershell
$proj = 'C:\Users\PC\OneDrive\Documents\deepseek-harness\default-workspace\ffw-menu-mod'
$py = 'C:\Users\PC\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe'
$env:PYTHONPATH = "$proj\tools\pylibs"
& $py "$proj\tools\check_lua.py" "$proj\OutlawMenu"
& $py "$proj\tools\check_lua.py" "$proj\tools"
```

## Windows/CUA notes

- The user often tests on the same PC. **Do not steal focus repeatedly.**
  `app.activate()` can return `FOREGROUND_DENIED` / `USER_ACTIVE`; stop and use
  background/test-command routes instead.
- Background window clicks work for the title sequence and can be used for read-only
  or menu tests. System input (physical keys, menu clicks) needs foreground permission.
- Do not minimize, resize, close, or restart the user's game while they are actively
  testing unless they asked you to. If a restart is required, say so and wait.
- Logs are the primary verification channel when foreground input is unavailable.

## Development test workflow

Only use this when the user is not mid-session or has agreed to a restart. The helper
auto-opens the menu and reads a command file.

1. Stop the game if permitted:

   ```powershell
   Get-Process -Name 'FarFarWest-Win64-Shipping' -ErrorAction SilentlyContinue |
       ForEach-Object { Stop-Process -Id $_.Id -Force }
   ```

2. Copy the changed mod scripts and the local helper into the live mod folder:

   ```powershell
   $proj = 'C:\Users\PC\OneDrive\Documents\deepseek-harness\default-workspace\ffw-menu-mod'
   $dest = 'C:\Program Files (x86)\Steam\steamapps\common\FarFarWest\FarFarWest\Binaries\Win64\ue4ss\Mods\OutlawMenu'
   Copy-Item -Path "$proj\OutlawMenu\Scripts\*" -Destination "$dest\Scripts" -Force
   Copy-Item -LiteralPath "$proj\tools\DevTest.lua" -Destination "$dest\Scripts\DevTest.lua" -Force
   ```

3. Remove the helper/input/config files for a fresh test:

   ```powershell
   Remove-Item -LiteralPath "$dest\test-command.txt","$dest\config.txt" -ErrorAction SilentlyContinue
   ```

4. Clear the log, launch through Steam, enter the saloon, and wait for the menu to
   auto-open:

   ```powershell
   $win = 'C:\Program Files (x86)\Steam\steamapps\common\FarFarWest\FarFarWest\Binaries\Win64'
   Remove-Item -LiteralPath "$win\ue4ss\UE4SS.log" -ErrorAction SilentlyContinue
   Start-Process 'steam://rungameid/3124540'
   ```

5. Send commands by overwriting `...\ue4ss\Mods\OutlawMenu\test-command.txt`. The
   helper polls every **400 ms**. Leave **more than 500 ms** between writes; a command
   overwritten too early is missed. Identical consecutive text is ignored — interleave
   another command (for example `speed`) when repeating the same command.

6. Inspect the log with:

   ```powershell
   $log = 'C:\Program Files (x86)\Steam\steamapps\common\FarFarWest\FarFarWest\Binaries\Win64\ue4ss\UE4SS.log'
   Select-String -Path $log -Pattern 'OutlawMenu\]|\[Cheats\]|\[Aimbot\]|CAMWATCH t=|PCAM t=' |
       Select-Object -Last 120 | ForEach-Object { $_.Line }
   ```

7. Before finishing, remove `DevTest.lua`, `test-command.txt`, and any test
   `config.txt`, then restore the clean mod from the release (see below).

### Useful DevTest commands

| Command | Effect |
| --- | --- |
| `open` / `close` | Show/hide the menu. |
| `tab:<id>` | Switch to a tab (`resources`, `progress`, `jokers`, `combat`, `aimbot`, `movement`, `character`, `world`, `mission`, `props`, `teleport`, `settings`, `about`). |
| `cheatmenu:<fn>` | Built-in cheat action: `finishObjective`, `callExtraction`, `spawnBoss`, `spawnModifier`, `addUranium`, `addDisturbance`, `endGameWin`, `returnToLobby`, `startStorm`, `stopStorm`, `revealMap`, `unlockAllChallenges`, `unlockAllDifficulties`. |
| `selfrevive` | Toggle Self Revive (automatic since v0.5.8: no prompt; `selfreviveyes`/`selfreviveno` only log that it is automatic). `callfn:BP_Player_C:F_RequestDeath_Client` in a mission triggers the ghost window (forced death bypasses God Mode's `invincible`). |
| `cheatact:refillAmmo` / `cheatact:resetSpellCd` | One-shot Refill Ammo / Reset Spell Cooldowns (also present as `cheat:noSpellCd` toggle). |
| `state` | Dump menu/noclip (incl. combat)+cheats/progress/jokers/aimbot/world/teleport state (large; useful for verification). |
| `espstate` | Dump ESP entries, viewport and attachment state. |
| `noclip`, `speed` | Toggle Noclip via the action path; log freecam `MoveSpeed`. |
| `noclipspeed:<n>` | Set Noclip speed preset (5, 6, 8, 10, 12, 15); writes config. |
| `noclipcombat`, `combatup:true/false`, `combatdown:true/false` | Toggle Combat Noclip; force vertical test flags (set both false after testing). |
| `teleportlook`, `teleportobj`, `teleportboss`, `rebindteleport`, `rebindnoclip` | Teleport actions and key-capture UI actions (send keys via foreground helper). |
| `worldtime:<day\|dusk\|night\|default>`, `worldweather:<normal\|rain\|storm\|fog\|clear>`, `worldreset`, `worldtoggle:<giantHeads\|rainbowTrail>` | World atmosphere and toggle actions. |
| `propnav:<n>`, `propspawn`, `propspawn:<id>`, `propclear` | Props selector/spawn/clear actions. |
| `cheatadj:<key>:<delta>` | Also accepts `thirdPersonDistance`, `damage`, `fov`; `cheat:youNormalSpeed` toggles normal speed in slow motion. |
| `aimadj:<key>:<delta>` | Also accepts `shootSmooth`, `switchDelay`, `breakaway`; `aimtoggle:autoCrit\|ricochetAutoAim\|bowHoming`. |
| `v04*` probe commands | Local-only teleport/flight/cheat-menu/keys diagnostics from ProbeV04 (`v04view`, `v04movestate`, `v04combat`, `v04trace`, etc.) — may still be in DevTest; never ship. |
| `read` | Log current Gold/Souls. |
| `presetGold:<n>` / `presetSouls:<n>` | Apply a Gold/Souls preset programmatically. |
| `cheat:<id>` | Toggle a cheat (`god`, `infiniteDash`, `noReload`, `noRecoil`, `noSpellCd`, `freezeAi`, `thirdPerson`, `stats60`, `lowGravity`). |
| `cheatact:<id>` | Run a cheat action (`killAll`, `heal`, `revealMap`). |
| `cheatadj:<key>:<delta>` / `cheatreset:<key>` | Adjust/reset a FUN value (`runSpeed`, `jump`, `size`, `slowMotion`). |
| `resetcheats` | Reset all cheat toggles and movement values. |
| `aimtoggle:<id>` / `aimcycle:<key>` / `aimadj:<key>:<delta>` / `aimreset` | Toggle aimbot/ESP/filters, cycle mode/priority, adjust FOV/smoothing/heal/ricochets, reset aimbot. |
| `resource:<id>:<set\|add>:<amount>` | Edit a resource (`blueprints`, `questTokens`, `xpTickets`, `fishcoins`, `jingleBells`). |
| `progress:<id>` | Progress action (`maxHero`, `maxWeapon`, `weaponXp1000`, `weaponXp10000`, `maxAllWeapons`, `maxAllMagic`, `statPoints1`, `statPoints10`, `jokerSlots1`, `jokerSlotsMax`). |
| `jokerstep:<n>`, `jokermode`, `jokerspawn` | Browse Jokers, cycle DIRECT/GROUND, spawn selected (mission only). |
| `devsetrow:<key>:<amount>` | Diagnostic direct row write/append (local helper; use only to restore originals). |
| `invrefresh` | Call `F_RefreshInventoryCache` + HUD update functions. |
| `invdump` | Dump the runtime inventory rows. |
| `instinfo:<class>:<fields>`, `arradump:<path>`, `setprop:<path>=<value>`, `callfn:<class>:<fn>[:args]`, `fntype:<path>` | Reflection/call probes. |
| `click:<id>`, `trigger:<tab>` | Simulate menu button/tab actions. |
| `forceShift:true` / `forceShift:false` | Force the 2× boost hook on/off (name is historical; production boost key is R). |
| `camwatch:<seconds>` | 30 ms trace of camera manager, view target, freecam FOV/focal/PP, player-state fields. |
| `guardoff` / `guardon` | Test-only: disable/enable the Noclip exit FOV guard (a restart restores default on). |
| `pcmfov`, `pcmdefault`, `playercamfov`, `forceplayerfov`, `camcomponents`, `pcminfo`, `playerclass`, `pcmclass` | Camera diagnostics (restore defaults after use). |

Do not leave the helper's debug flags (`guardoff`, forced boost, modified camera
defaults) in a final state. Baseline values: normal walk speed 605, Noclip default 5× = 3025 (presets 6×=3630, 8×=4840, 10×=6050, 12×=7260, 15×=9075), boost 2× during R, normal FOV 110. Combat Noclip max fly speeds match the same preset values × normal walk speed. Do not leave `testForceShift`, `testForceUp`, `testForceDown` true after tests.

### Restoring the clean live install

After a clean release build, stop the game and replace the live loader/mod with the
staged clean package:

```powershell
$proj = 'C:\Users\PC\OneDrive\Documents\deepseek-harness\default-workspace\ffw-menu-mod'
$win = 'C:\Program Files (x86)\Steam\steamapps\common\FarFarWest\FarFarWest\Binaries\Win64'
Get-Process -Name 'FarFarWest-Win64-Shipping' -ErrorAction SilentlyContinue |
    ForEach-Object { Stop-Process -Id $_.Id -Force }
Start-Sleep -Seconds 2
Remove-Item -LiteralPath "$win\ue4ss" -Recurse -Force
Copy-Item -LiteralPath "$proj\release\build-full\ue4ss" -Destination $win -Recurse -Force
Copy-Item -LiteralPath "$proj\release\build-full\dwmapi.dll" -Destination "$win\dwmapi.dll" -Force
```

Confirm `ue4ss\Mods\OutlawMenu\config.txt`, `Scripts\DevTest.lua`, and
`test-command.txt` do not exist. Launch once and check the startup log:
`Outlaw Menu v0.3.0 loaded: categories, cheats, progress, jokers, aimbot, world, teleport, combat noclip ready.`
This replaces the whole loader; if the user has other UE4SS mods they care about,
coordinate first or replace only `OutlawMenu`.

## Save/currency safety

- Original values in this save (**118 rows**): **Gold 9,999,999**, **Souls 9,999,999**,
  Blueprints **3**, Quest Tokens **4**, Jingle Bells **116**, Hero level **50**
  (`itemHero` 49,250), `itemPistol` 10,602 (level 11), `itemQuadCylinder` 20,000
  (21), `itemWinchester` 18,000 (19), `itemSheriffStar` 7,000 (8), `itemAcid` 1,550,
  `itemElec` 5,295, `itemFire` 7,622, `itemVoodoo` 25,083, `itemCactus` 50,175.
  No `moneyTicket`, `moneyFishCoin`, `itemIce`, or extra weapon rows.
  (Older v0.1.0 handoff notes said 999,999,999 Gold; that is not this save's value.)
- Pre-test save backup used during v0.2.0 testing:
  `C:\Users\PC\AppData\Local\Temp\ffw-save-backup-20261228-132746\`
  (`76561198077441119.save` + `.bak`); it was restored after testing.
- Back up `%LOCALAPPDATA%\FarFarWest\Saved\SaveGames` before destructive tests.
  Restore the originals after testing, then verify with `invdump`/`read`.
- Do not use currency changes to disrupt other players; intended scope is offline play
  or the user's own hosted session.

## Camera/FOV implementation details

- Normal player camera FOV in the saloon is **110.00°**; the freecam CineCamera's
  out-of-box FOV is **90°** and starts around **40°** when spawned.
- On enable, `Noclip.lua` reads `PlayerCameraManager:GetFOVAngle()` and the player
  camera's `CurrentFocalLength`, stores them in `normalFov` / `normalFocal`, and
  configures the freecam CineCamera immediately. It disables the freecam's
  `PostProcessBlendWeight` for a clear view.
- On disable, it starts a guard **before** `F_RemoveFreecam_Server`, applies the saved
  FOV/focal length immediately after the call if control has already returned, and
  repeats every 5 ms for 3 seconds. `CancelDelayedAction` stops the loop. Do not leave
  the guard running indefinitely or hard-code 110°; other maps/settings can differ.
- Hooks on `ReceiveTick` and the native `SetCurrentFocalLength` registered but recorded
  zero calls during the exit transition on this build. They are not part of the
  shipped fix; the timer guard is.
- The measured residual after the fix is one ~30 ms sample at 105.73°, then ~110.27°
  briefly, settling exactly to 110.00°. Keep `camwatch` traces in `TEST-EVIDENCE.md`
  if this is changed.
- v0.2.0 regression: exit guard logged `exit camera held at player FOV 110.00 across
  the game transition (19 corrections)`; Noclip speed 3025 and behavior unchanged.

## Build and release

`VERSION` in `OutlawMenu\Scripts\main.lua` is `0.5.6` for the release. The build
script reads `local VERSION` from `main.lua` and names archives/desktop folder with it.
Verify `main.lua` says `VERSION = '0.5.6'` before building; never build with an older
version (that would overwrite preserved artifact names such as the published v0.5.2 or
v0.5.5 zips).

The build script:

- `release\build-full` and `release\dist\OutlawMenu-v0.5.6-WithUE4SS.zip`
- `release\build-modonly` and `release\dist\OutlawMenu-v0.5.6-ModOnly.zip`
- `release\verify` extracted-archive verification
- desktop folder `Far Far West - Outlaw Menu v0.5.6` (unless `-SkipDesktop`)
- `README-FIRST.txt` copied into archives from `release\README-FIRST.txt`
- one-click installer `INSTALL-OUTLAW-MENU.bat` + `install-outlaw-menu.ps1` copied
  into both archive roots, desktop folder and verified against release source
- `OutlawMenu-Docs` with `README.md`, `CHANGELOG.md`, `TEST-EVIDENCE.md`,
  `THIRD-PARTY-NOTICES.md`, `LICENSE`, `licenses\*` (including FFWTrainer-MIT.txt),
  `screenshots\*` (including all 12 `tab-*.jpg` and feature screenshots)

It verifies extracted archives against `OutlawMenu` source, rejects `DevTest.lua` /
`config.txt` / `test-command.txt` / logs / crash dumps, verifies docs, and compares
the loader core with the vendor UE4SS source. It writes `SHA256SUMS.txt` in
`release\dist` and the desktop folder.

Windows may block `.ps1` execution under the default policy. This invocation was
tested:

```powershell
$proj = 'C:\Users\PC\OneDrive\Documents\deepseek-harness\default-workspace\ffw-menu-mod'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$proj\tools\build-release.ps1"
```

For experiments without touching the desktop package:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$proj\tools\build-release.ps1" `
    -ReleaseDir "$env:TEMP\ffw-release-test" `
    -DesktopDir "$env:TEMP\ffw-desktop-test"
```

## Release identity

### v0.5.9 — ABOUT tab + GitHub Pages website (source on GitHub main only)

- **ABOUT tab** (`OutlawMenu\Scripts\main.lua`): `TAB_ORDER` now ends with
  `{ id = 'about', label = 'ABOUT' }` (13 tabs; tab width auto-sizes to 69 px at
  980 px with font 11 and still fits the bar). New `elseif activeTab == 'about'`
  layout with five panels:
  - `OUTLAW MENU` — 13-tab mod menu summary ("A free fan project, made for fun
    and to test what AI can build.");
  - `MADE WITH AI` — "Everything here - the mod code, docs and this menu - was
    built with AI:" / **DeepSeek** (DeepSeek Harness, DeepSeek V4.1-Flash) /
    **OMP** (coding agent harness) / "Genuinely a test + fun project. Use it,
    fork it, improve it.";
  - `LINKS` — GitHub `github.com/jlaiii/far-far-west-outlaw-menu`, website
    `jlaiii.github.io/far-far-west-outlaw-menu`, author `jlaiii - github.com/jlaiii`;
  - `PROJECT` — GitHub/MIT source, GitHub Pages site, 13 tabs, latest packaged
    release pointer;
  - `FAN PROJECT / DISCLAIMER` — not affiliated with Evil Raptor, Fireshine
    Games, Nexus Mods or DeepSeek; offline / own hosted session only.
  - SETTINGS footer text adds `About`; `VERSION = '0.5.9'`; startup log says
    `13 tabs`.
- **Website** (`docs/index.html`, `docs/styles.css`, `docs/script.js`,
  `docs/site-img/*.jpg`, `docs/.nojekyll`): GitHub Pages single page in the
  menu palette — animated hero (shimmering gradient title, floating menu
  screenshot, particles, pointer tilt), scrolling feature marquee, 13 feature
  cards (scroll reveal + spotlight hover), auto-rotating screenshot gallery with
  thumbnails, 3-step install section (GitHub Releases / Nexus / README links),
  "Made with AI — DeepSeek + OMP" section, footer, scroll-progress bar,
  back-to-top button, sticky nav with section highlight, mobile menu,
  `prefers-reduced-motion` support; no external JS/CSS.
  Site images are WebP copies of the repo screenshots (`tab-about`,
  `tab-combat`, `tab-mission`, `mission-esp`, `tab-jokers`, `tab-resources`,
  plus `menu-aimbot` for the README: 1400×788 display copies 32–91 KB +
  420×236 thumbs 4–10 KB, gallery loaded on demand; total 435 KB vs 2.5 MB
  originals). Performance pass 1 ("very laggy slow sluggish"): removed all
  `backdrop-filter` blurs, blurred animated orbs, spinning conic gradient, h1
  shimmer repaint and the fixed masked grid background. Performance pass 2
  ("still very like unoptimized"): **static-first — zero continuous
  animations and zero JS timers** (no scrolling marquee/particles/floaty
  frame/pulse/sheen/glow pulse/auto-rotating gallery); static tab strip;
  manual gallery via thumbnails/click (`data-src` on demand); only one-shot
  reveals/counters + pointer hover/tilt/spotlight remain (rAF-throttled);
  README embeds the small WebP files (`docs/site-img/...`) instead of big
  JPGs; CSS/JS `?v=2`. `screenshots/tab-about.jpg` added to the repo
  (captured live from the v0.5.9 dev build, 213,590 bytes).
- **Repo metadata:** GitHub About/description + homepage point to
  <https://jlaiii.github.io/far-far-west-outlaw-menu/>; Pages source = `main`
  `/docs` (`.nojekyll`); README top has the Website link + a "Made with AI"
  credit. GitHub: commit `4822ef5` ("Outlaw Menu v0.5.9: ABOUT tab and GitHub
  Pages website") pushed to `jlaiii/far-far-west-outlaw-menu` `main` (previous
  `46f8ebd`), then `444ca7d` ("Site: cut page weight and remove heavy effects")
  and `4b57552` ("Site: static-first pass - no continuous animations or
  timers, lighter README images") after user feedback that the site was still
  unoptimized; live checks (cache-bypassed): `Outlaw Menu — Far Far West mod
  menu`, CSS **0 keyframes / 0 animations / 0 backdrop-filter**, JS **0
  setInterval / 0 setTimeout**, `document.getAnimations().length == 0` at
  rest, initial transfer ~235 KB (3 big WebPs + 6 thumbs + CSS/JS), manual
  gallery works, README embeds `docs/site-img/*.webp` (all 200 on raw).
  Note: GitHub Pages sends `Cache-Control: max-age=600`, so a page loaded
  inside 10 min of a deploy can be the cached old version — hard-refresh
  (Ctrl+F5) to see a new deploy. No release/tag created, Nexus untouched.
- **Docs/evidence:** README (v0.5.9, website link, 13-tab list, ABOUT section,
  screenshots table, credits), CHANGELOG 0.5.9, TEST-EVIDENCE v0.5.9,
  AGENTS.md / public `AGENTS.md` / `docs\DEVELOPING.md` / `docs\TESTING.md`
  (13 tabs, `about` DevTest tab id, website section).
- **Verified live (dev build + headless Chromium, 2026-12-29 02:50–03:05):**
  Lua syntax all pass; log `Outlaw Menu v0.5.9 loaded: 13 tabs...`; saloon
  `tab:about` → `STATE menu activeTab=about visible=true moduleLoadErrors=none`;
  ABOUT tab screenshot captured at 2560×1440 with the game focused; website
  checked at 1365×768 and 390×844 (all sections, 13/13 images, no mobile
  horizontal overflow). Live mod folder restored to clean v0.5.7 (20 files);
  game closed; no saves written.
- **Local live install state:** unchanged — clean v0.5.7 release (20 files, 17
  scripts); v0.5.8/v0.5.9 are GitHub source only.

### v0.5.8 — source fix on GitHub main (not packaged, not on Nexus)

**GitHub:** commit `46f8ebd` ("Outlaw Menu v0.5.8: host-only drop loop and God Mode, automatic Self Revive") pushed to `jlaiii/far-far-west-outlaw-menu` `main` (previous `cf69cbd`); no release/tag created, Nexus untouched.

**Also in v0.5.8 (2026-12-29 ~01:52–02:21, after the drop-loop fix above):**
- **God Mode offline / own hosted session only** (`OutlawMenu\Scripts\Cheats.lua`,
  `main.lua` COMBAT tab): new `GOD_GUEST_REASON` + `isHostPlayer(ctx)` (same
  `BP_PlayerState_C.isHost` test as `DropLoop.lua`, `PlayerController.NetConnection`
  fallback). `toggleAvailability('god')` returns the guest reason; `applyGod(true)`
  refuses a guest (no local invincible write, no health/shield top-up); the cheat
  tick auto-disables an already-ON God Mode and clears local `invincible` when the
  local player becomes a guest (`[Cheats] God Mode OFF: ...`). The COMBAT tab prints
  the reason under the note when the button is disabled (`godEntry.reason`).
  Why: the user's 01:17–01:35 session was a **guest** in matchmade EOS lobbies
  (`[MP_Join] Client shadow session`, old Self Revive `solo=false`), so local
  `playerHeal` top-ups looked like health regen while the host still killed the
  player. Offline/host play unchanged (`invincible=true`, `playerHeal/shield` max).
- **Self Revive automatic toggle** (`OutlawMenu\Scripts\SelfRevive.lua`, `main.lua`,
  `tools\DevTest.lua`): removed the v0.5.0–v0.5.7 YES/NO prompt overlay
  (`promptLayout`, `promptRenderer`, `updateSelfRevivePrompt`, Y/N key handling),
  `hasPrompt`/`promptState`/`confirm`/`decline`, the solo time-dilation freeze
  (`FREEZE_DILATION`, `setTimeDilation`, `readTimeDilation`, `isSolo`) and the
  `solo`/`frozen`/`promptActive` state fields. While COMBAT → Self Revive is ON,
  `R.tick()` detects a lethal state (controller pawn is `BP_PlayerGhost_C`, or
  `playerHeal <= 0` with `findGhost()` fallback) and calls `performAutoRevive()`:
  ghost `F_Revive_Server()`, health/shield to max, 3 s `invincible` protection
  (skipped when God Mode holds it), 0.5 s `REVIVE_COOLDOWN`, `autoRevives` counter,
  `lastReviveAt`/`lastError`; a failed revive sets `ignoredPawn` and is not retried
  every tick. `state()` returns `available, reason, enabled, auto=true, revives,
  lastReviveAt, lastError, protectionRemaining, inMission`. Toggle ON message:
  `Self Revive: ON. You are revived automatically when you would die (3 seconds
  protection).` DevTest `state` logs `auto=`, `revives=`, `lastError=`;
  `selfreviveyes`/`selfreviveno` now log that Self Revive is automatic.
- **Docs/cleanup:** README (God Mode host-only row + troubleshooting, Self Revive
  auto toggle row/details/limits/troubleshooting, removed Y/N hotkey row and
  `selfrevive-prompt.jpg` screenshot row), CHANGELOG 0.5.8, TEST-EVIDENCE v0.5.8,
  this HANDOFF, public `AGENTS.md`/`docs\DEVELOPING.md`/`docs\TESTING.md`.
  `screenshots/selfrevive-prompt.jpg` deleted from the GitHub repo (prompt removed).
  Local live install restored to the clean v0.5.7 release after testing; saves
  restored hash-verified from `%TEMP%\ffw-save-pre-v058`.
- **Live-verified (v0.5.8 dev build, 2026-12-29 01:54–02:21 local, offline Woodlands):**
  Lua syntax all pass. God Mode ON → `invincible=true`/130-130; OFF → `false`.
  With `cheatmenu:spawnBoss` and enemies actively attacking, God Mode ON kept the
  player `BP_Player_C` with `playerHeal=130.00` for 47 s (02:19:47–02:20:34); after
  `resetcheats` the same enemies killed the player within ~13 s (leaderboard,
  `playerHeal=0`). Self Revive ON: forced death → `[SelfRevive] auto revived #1;
  health restored; protection=true` in 40 ms, new `BP_Player_C`, health 130/130,
  `invincible=true` → `[SelfRevive] 3s protection ended` at 3.0 s → false; a real
  enemy kill at 02:19:16 was auto-revived `#2`; `resetcheats` → disabled, revives 0.
  God Mode's forced-death RPC `BP_Player_C:F_RequestDeath_Client` still swaps to
  the ghost even with `invincible=true` (raw field or `F_SetGodmode(true)`) — not
  a normal-damage test. Guest gating for God Mode/Drop Loop was not live-reproduced
  (single offline client; `isHost=true` observed); full log lines in `TEST-EVIDENCE.md`.
- **Testing shortcut discovered:** on the mission map, background click selects the
  marker, then `callfn:UI_StartMission_C:F_ClickStartButton` starts the mission
  without needing a foreground click on START MISSION (game mouse capture warps the
  OS cursor to screen centre, so the old foreground click helper can miss).

**Incident (2026-12-29 ~01:16, user report "game crashed while dropping items"):**
the user launched the clean v0.5.7 at 01:12:13, joined an online matchmade
lobby as a **client** (`[MP_Join] ... ConnectString=[EOS:0002fe98...]`,
`LoadMap: EOS:.../L_Map_FarWest` at 01:13:50) and at 01:16:22 the game log
(`%LOCALAPPDATA%\FarFarWest\Saved\Logs\FarFarWest-backup-2026.12.29-07.16.40.log`,
archived `%TEMP%\ffw-crash-prep.log`) shows
`LogFFWNet: net client kick_received: ST_UI_Menu_KickReason The ban hammer has spoken!`
→ `UEngine::BroadcastNetworkFailure: FailureType = ConnectionLost` →
`L_Disconnected`. Not a crash: the log ends with a normal
`RequestExit(0, UGameEngine::Tick.ViewportClosed)` / `Log file closed`;
no crash dump, no `Saved\Crashes`, no Windows Application Error/WER event.
The 01:12 session's `ue4ss\UE4SS.log` was overwritten by the 01:17:12
relaunch. The relaunch joined another matchmade lobby as client
(`ConnectString=[EOS:0002f381...]`, `L_Map_Area41` at 01:17:58) and left at
01:20:27 (`EOS_Lobby_NotOwner` / `session_not_found`, no kick line).

**Fix (v0.5.8, GitHub `main` only):**
- `OutlawMenu\Scripts\DropLoop.lua`: new `GUEST_REASON` and `isHostPlayer(c)`
  (`BP_PlayerState_C.isHost` via `U.field`; accepts `true`/`1` as host and
  `false`/`0` as guest; fallback when the field is unreadable: a valid
  `PlayerController.NetConnection` means guest, otherwise host).
  `missionReady(c)` returns `false, GUEST_REASON` for guests, so
  `toggleLoop` refuses (and logs `[DropLoop] loop blocked: guest in another
  host's online session (offline / own hosted session only)`), `dropOnce`
  refuses, `tick` auto-stops an active loop, and `state()` reports
  `inMission=false`, `reason=GUEST_REASON`, `hostOnly=true`, `isHost`,
  `guestBlocked`. The MISSION panel already shows `drop.reason` and disables
  DROP LOOP when `inMission=false` (no main.lua logic change needed there).
- `main.lua`: `VERSION = '0.5.8'`.
- `tools\DevTest.lua`: `dropstate` now logs `isHost=` and `guestBlocked=`;
  new action-path commands `droptoggle`, `dropitem:<id>`,
  `dropamount:<n>`, `dropinterval:<delta>`, `dropamountadj:<delta>`
  (`runAfterAction` -> `S.action`).
- Docs: README (version line, Drop Loop host-only bullet, troubleshooting
  entry for *"The ban hammer has spoken!"*, log line v0.5.8), CHANGELOG
  0.5.8 section, TEST-EVIDENCE v0.5.8 section, public `AGENTS.md`,
  `docs\DEVELOPING.md`, `docs\TESTING.md` (project copies in `github\`).
- Not done on purpose: release zips were not rebuilt, Nexus was not touched,
  no GitHub release was created; other Server-RPC cheats (mission controls,
  Joker spawn, Self Revive) are not gated yet.

**Live verification (v0.5.8 dev build with DevTest, 2026-12-29 01:54–02:21 local):** PASS for the offline/host paths — see the "Also in v0.5.8" blocks above and `TEST-EVIDENCE.md` v0.5.8 (God Mode vs live boss/enemy damage, Self Revive automatic revive #1/#2, clean restore). Guest gating was not re-run live (single offline client; `isHost=true` observed offline).

### v0.5.7 — published release (Nexus Mods + public GitHub)

Produced by `tools\build-release.ps1` after the docs, `VERSION` bump and refreshed
MISSION tab screenshot (2026-12-29). Read `release\dist\SHA256SUMS.txt` after any rebuild
(zip hashes change with timestamps; docs/screenshots changes also change hashes). Final
v0.5.7 build identity (third build — the first two were `47CA43DC…`/`DCE3076B…` and
`97971D22…`/`031D3122…`; the third rebuild changed only publish-wording text in
`README.md`, `CHANGELOG.md`, `TEST-EVIDENCE.md` and `release\README-FIRST-local.txt`, no
mod script changed, and was re-uploaded to Nexus and GitHub):

| Item | Value |
| --- | --- |
| Version | `0.5.7` (published 2026-12-29 on Nexus Mods and GitHub) |
| `OutlawMenu-v0.5.7-ModOnly.zip` | 13,162,621 bytes — SHA-256 `BE425240BA8A2F0150506212F05559924AC17008BE8C612157C18B1E3196EFB4` |
| `OutlawMenu-v0.5.7-WithUE4SS.zip` | 21,903,072 bytes — SHA-256 `8156F0020552822D58E9E383B8147B401A91FD47137FEBB67F098754F7B20A26` |
| Desktop folder | `C:\Users\PC\OneDrive\Desktop\Far Far West - Outlaw Menu v0.5.7` (its `SHA256SUMS.txt` matches `release\dist\SHA256SUMS.txt`; includes both installer scripts) |
| Live mod files | 20 (`enabled.txt`, 2 licenses, 17 scripts incl. `DropLoop.lua`; no helper/config); byte-identical to `release\build-full\ue4ss\Mods\OutlawMenu` |
| `TEST-EVIDENCE.md` SHA-256 | `5a0b457d35fc9e11c08aef9106cbe67f0d1cb1dedd743245a8a187928d708c6b` (same in project, both archives, desktop) |
| Nexus Mods | **v0.5.7 published** — `https://www.nexusmods.com/farfarwest/mods/153` Version 0.5.7, new short + full description (Mission Item Drop Loop section), version-free header, 12 gallery images replaced (new `tab-mission.jpg` in position 9, IMAGES 12), Main `Outlaw Menu v0.5.7 - With UE4SS (Recommended)` + Optional `Outlaw Menu v0.5.7 - ModOnly (For Existing UE4SS)` uploaded via Update existing file + Archive existing file (v0.5.6 archived under Previous files), then both re-uploaded once (same version 0.5.7, Archive existing) to replace the pre-fix docs build; both showed Nexus virus scan in progress right after the final upload |
| GitHub | **Public repo** `https://github.com/jlaiii/far-far-west-outlaw-menu` — `main` at `3242334` "Outlaw Menu v0.5.7: Mission Item Drop Loop" (previous `d9bd543`, `dd6116a`); GitHub Release `v0.5.7` (`https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.7`, latest, not draft/prerelease) with both zips (asset digests match the third-build SHA-256 above) and `SHA256SUMS.txt` |

### v0.5.6 — published release (Nexus Mods + public GitHub)

Produced by `tools\build-release.ps1` after the docs, `VERSION` bump and fresh
screenshots (2026-12-28). Read `release\dist\SHA256SUMS.txt` after any rebuild (zip
hashes change with timestamps; docs/screenshots changes also change hashes). Final
v0.5.6 build identity:

| Item | Value |
| --- | --- |
| Version | `0.5.6` |
| `OutlawMenu-v0.5.6-ModOnly.zip` | 13,127,822 bytes — SHA-256 `BFB1071466240235BF61E3E78738FD77020AAB7403E5BDF6B51177C4DAC862F6` |
| `OutlawMenu-v0.5.6-WithUE4SS.zip` | 21,868,273 bytes — SHA-256 `1857432E2379680D7CE39ABCF1D40A4ADC95F3CAF035F38E560142D5D6E37A55` |
| Desktop folder | `C:\Users\PC\OneDrive\Desktop\Far Far West - Outlaw Menu v0.5.6` (its `SHA256SUMS.txt` matches `release\dist\SHA256SUMS.txt`; includes both installer scripts) |
| Live mod files | 19 (`enabled.txt`, 2 licenses, 16 scripts incl. `SelfRevive.lua`; no helper/config); byte-identical to `release\build-full\ue4ss\Mods\OutlawMenu` |
| `TEST-EVIDENCE.md` SHA-256 | `507A3D67A7913A1C46BCDDDFFADC86F79B79F90D34EC7FDB2F1A68134151A8D2` (same in project, both archives, desktop) |
| Nexus Mods | **v0.5.6 published** — `https://www.nexusmods.com/farfarwest/mods/153` retitled `Outlaw Menu - All-in-One Cheat Menu` (Self Revive only a COMBAT toggle), Version 0.5.6, main + optional v0.5.6 files uploaded via Update existing file + Archive existing file (v0.5.2 archived under Previous files), new version-free header + 12 fresh tab gallery images (IMAGES 12); Optional ModOnly file showed Nexus virus scan in progress at verification time |
| GitHub | **Public repo** `https://github.com/jlaiii/far-far-west-outlaw-menu` (branch `main`, 2 commits: `dd6116a` initial v0.5.6 source/docs/screenshots/installer, `d9bd543` README download links; topics far-far-west, ue4ss, mod-menu, lua, cheat-menu) + GitHub Release `v0.5.6` (`https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.6`) with both zips and `SHA256SUMS.txt` |

### v0.5.5 — local iteration build (identity preserved; previous local release)

Produced by `tools\build-release.ps1` after the docs and `VERSION` bump (2026-12-28).
Read `release\dist\SHA256SUMS.txt` after any rebuild (zip hashes change with timestamps;
docs/screenshots changes also change hashes). Final v0.5.5 build identity:

| Item | Value |
| --- | --- |
| Version | `0.5.5` (local only; not uploaded to Nexus) |
| `OutlawMenu-v0.5.5-ModOnly.zip` | 13,117,354 bytes — SHA-256 `AC32D6B3D452D15E7BE6AFC2456BE4AAAF361FC70BCCE64862CD3922CC3B604A` |
| `OutlawMenu-v0.5.5-WithUE4SS.zip` | 21,857,805 bytes — SHA-256 `5E91210604F4AD8C10D5D39BEBCBB0C4499663E76779E68C146A5726C5090A87` |
| Desktop folder | `C:\Users\PC\OneDrive\Desktop\Far Far West - Outlaw Menu v0.5.5` (its `SHA256SUMS.txt` matches `release\dist\SHA256SUMS.txt`; includes both installer scripts) |
| Live mod files | 19 (`enabled.txt`, 2 licenses, 16 scripts incl. `SelfRevive.lua`; no helper/config); byte-identical to `release\build-full\ue4ss\Mods\OutlawMenu` |
| `TEST-EVIDENCE.md` SHA-256 | `F845BCBB13D48AA0166B41B7CCD79894A2ABFF8B1934E90E38DBFCE59EC36587` (same in project, both archives, desktop) |
| Nexus | **Untouched** — v0.5.2 remains the last published online release. |

### v0.5.4 — local iteration build (identity preserved; previous local release)

Produced by `tools\build-release.ps1` after the docs and `VERSION` bump (2026-12-28).
Read `release\dist\SHA256SUMS.txt` after any rebuild (zip hashes change with timestamps;
docs/screenshots changes also change hashes). Final v0.5.4 build identity:

| Item | Value |
| --- | --- |
| Version | `0.5.4` (local only; not uploaded to Nexus) |
| `OutlawMenu-v0.5.4-ModOnly.zip` | 13,111,255 bytes — SHA-256 `6CAEA01C02A869791F322247415D2D18517D4D272DE5B0C258154AD27A9C2C3F` |
| `OutlawMenu-v0.5.4-WithUE4SS.zip` | 21,851,706 bytes — SHA-256 `39F008C4C25A3C651AD591ED2668793555BED4DF2901CCDD58CB6B22044E37EB` |
| Desktop folder | `C:\Users\PC\OneDrive\Desktop\Far Far West - Outlaw Menu v0.5.4` (its `SHA256SUMS.txt` matches `release\dist\SHA256SUMS.txt`; includes both installer scripts) |
| Live mod files | 19 (`enabled.txt`, 2 licenses, 16 scripts incl. `SelfRevive.lua`; no helper/config); byte-identical to `release\build-full\ue4ss\Mods\OutlawMenu` |
| `TEST-EVIDENCE.md` SHA-256 | `4F7A7058DE35639DB7323D3F2680C7887ACF5FD22A583F800BA4C05F717FFACA` (same in project, both archives, desktop) |
| Nexus | **Untouched** — v0.5.2 remains the last published online release. |

### v0.5.3 — local iteration build (identity preserved; previous local release)

Produced by `tools\build-release.ps1` after the docs and `VERSION` bump (2026-12-28).
Read `release\dist\SHA256SUMS.txt` after any rebuild (zip hashes change with timestamps;
docs changes also change hashes). Final v0.5.3 build identity:

| Item | Value |
| --- | --- |
| Version | `0.5.3` (local only; not uploaded to Nexus) |
| `OutlawMenu-v0.5.3-ModOnly.zip` | 13,101,090 bytes — SHA-256 `CAEC76D244585FB3312DAB01189847DD89A6E692F4589363C4D437BEEB20AC71` |
| `OutlawMenu-v0.5.3-WithUE4SS.zip` | 21,841,541 bytes — SHA-256 `342FA8ED38C799DD02B47AA68AE98159F1EA3A21A1B14C8B98BD0D46CC6D7908` |
| Desktop folder | `C:\Users\PC\OneDrive\Desktop\Far Far West - Outlaw Menu v0.5.3` (its `SHA256SUMS.txt` matches `release\dist\SHA256SUMS.txt`; includes both installer scripts) |
| Live mod files | 19 (`enabled.txt`, 2 licenses, 16 scripts incl. `SelfRevive.lua`; no helper/config); byte-identical to `release\build-full\ue4ss\Mods\OutlawMenu` |
| `TEST-EVIDENCE.md` SHA-256 | `2E6A091E94AAD4BF9F709383FF73CAEF56CE45F5157EBFF058E6D366ACFEF7D0` (same in project, both archives, desktop) |
| Nexus | **Untouched** — v0.5.2 remains the last published online release. |

### v0.5.2 — last published online release (identity preserved)

The v0.5.2 archives and desktop package were produced by `tools\build-release.ps1`
after the docs and `VERSION` bump. Final build identity (from the final v0.5.2 build):

| Item | Value |
| --- | --- |
| Version | `0.5.2` |
| `OutlawMenu-v0.5.2-ModOnly.zip` | 13,095,377 bytes — SHA-256 `8175B93CB13C22E24ACAF46511CF5E0A308B4C7878AE729C63EDA82C974CB62C` |
| `OutlawMenu-v0.5.2-WithUE4SS.zip` | 21,835,828 bytes — SHA-256 `5B2A308C91B47AEE882447B85578D3C5CCA895A94B58DEEE4AE62B1D44DFDB2C` |
| Desktop folder | `C:\Users\PC\OneDrive\Desktop\Far Far West - Outlaw Menu v0.5.2` (its `SHA256SUMS.txt` matches `release\dist\SHA256SUMS.txt`; includes both installer scripts) |
| Live mod files | 19 (`enabled.txt`, 2 licenses, 16 scripts incl. `SelfRevive.lua`; no helper/config); byte-identical to `release\build-full\ue4ss\Mods\OutlawMenu` |
| `TEST-EVIDENCE.md` SHA-256 | `0D2CBF3C9CCF155439510325CB577CE5131D47294EEAC79DECCDF2BD703AB2C2` (same in project, both archives, desktop) |
| Nexus upload package | **v0.5.2 PUBLISHED** — https://www.nexusmods.com/farfarwest/mods/153 by **jlaiii** (main `Outlaw Menu v0.5.2 - With UE4SS (Recommended)` 20.8 MB + optional `Outlaw Menu v0.5.2 - ModOnly (For Existing UE4SS)` 12.5 MB; v0.5.1 archived under Previous files; 13 gallery images = Self Revive prompt + 12 v0.5.2 tabs; new v0.5.2 header banner; updated Version 0.5.2, short + rich description, file changelogs). Local source copy in `nexus-upload\`. |

The preserved v0.1.0–v0.5.1 releases remain at
`release\dist\OutlawMenu-v0.1.0-*.zip` (611,598 / 9,352,049 bytes),
`release\dist\OutlawMenu-v0.2.0-*.zip` (3,879,526 / 12,619,977 bytes),
`release\dist\OutlawMenu-v0.3.0-*.zip` (8,130,920 / 16,871,371 bytes),
`release\dist\OutlawMenu-v0.4.0-*.zip` (11,938,667 / 20,679,118 bytes) and
`release\dist\OutlawMenu-v0.5.0-*.zip` (12,299,462 / 21,039,913 bytes) and
`release\dist\OutlawMenu-v0.5.1-*.zip` (13,080,454 / 21,820,905 bytes), with their
desktop folders untouched by the v0.5.2 and v0.5.3 builds; the published v0.5.2 zips
(`13,095,377` / `21,835,828` bytes) and desktop folder `Far Far West - Outlaw Menu v0.5.2`
are likewise preserved; backups remain untouched.

### v0.5.7 release state (2026-12-29)

- **Feature:** MISSION tab bottom panel **Mission Item Drop Loop** (`OutlawMenu\Scripts\DropLoop.lua`,
  17th mod script): drops Gold / Souls / Uranium pickup actors (`BP_Pickable_Gold_C` /
  `BP_Pickable_Soul_C` / `BP_Pickable_Fuel_C`) around the player via
  `BP_PlayerState_C.F_SpawnActor_Server` on a 105 cm ring at Z −50; GOLD / SOULS / URANIUM
  toggles (default Gold only), DROP LOOP ON/OFF, Drop every 0.10–2.00 s (0.05 steps,
  default 0.30 s), Amount per drop 1–10 (default 1; presets 1/2/5/10). New actors tracked
  (`FindAllOf` diff); if >110 cm from the player within 3 s they are set back to the
  player's feet (`K2_SetActorLocation`) so the game's ~185 cm pickup magnet collects them.
  Mission-only; tick auto-stops on leaving the mission; reset-all stops/resets.
- **main.lua:** `VERSION = '0.5.7'`; model `dropLoop`; actions `dropLoopToggle`,
  `dropItemToggle`, `dropAdjust`, `dropAmountPreset`; 50 ms tick loop; reset-all hook.
  `DevTest.lua` (local-only): `dropstate`, `droponce`, `dropadjust:<key>:<delta>`.
- **Live dev verification (Woodlands + Canyon, solo Offline/LAN, 2026-12-29 00:06–00:24):**
  see `research/test-round-8.md` + TEST-EVIDENCE v0.5.7. Final geometry with assist:
  Gold only 0.30 s / 1 → 67 dropped = 67 collected; all three 0.30 s / 5 → 682 dropped =
  HUD 272 / 205 / 205; all three 0.10 s / 1 → 910 dropped = 348 / 281 / 281; auto-stop on
  Return to Saloon (`dropped=1009`); `resetcheats` → defaults; 0 errors. Rejected earlier
  no-assist geometries (ring 60: 46/63 collected; ring 105: 16/27).
- **Screenshot:** `docs\screenshots\tab-mission.jpg` re-captured from the clean v0.5.7
  build (2026-12-29 00:26, foreground Insert + MISSION tab click; version-free header;
  449,060 bytes). Other 11 tab screenshots unchanged from v0.5.6.
- **Build/clean smoke:** `tools\build-release.ps1` all 7 PASS lines; three builds were
  run (first `47CA43DC…` / `DCE3076B…`; second `97971D22…` / `031D3122…` after fixing the
  README Nexus URL to the canonical `https://www.nexusmods.com/farfarwest/mods/153`;
  third/final `BE425240…` / `8156F002…` after changing the "local build / not published"
  wording in README/CHANGELOG/TEST-EVIDENCE to the published state — docs text only, all
  17 mod scripts byte-identical to the smoke-tested build).
  First package clean-installed and clean-smoke-tested (`Verified Outlaw Menu v0.5.7`,
  backup `Win64\OutlawMenu-Backups\20261229-002918`; log `%TEMP%\ffw-r14-clean-UE4SS.log`:
  `Outlaw Menu v0.5.7 loaded...` ×2, 0 DevTest lines, 0 `[OutlawMenu] ERROR`, Insert
  opened the menu, foreground MISSION tab click logged `action tab value=mission`).
  Second package clean-installed with `-SkipLaunch` (backup
  `Win64\OutlawMenu-Backups\20261229-003239`; live 20 files byte-identical to
  `release\build-full`, no config/DevTest/test-command/log/crash dumps) and clean-launched
  for a final smoke (log `%TEMP%\ffw-r14-final-clean-UE4SS.log`: `Outlaw Menu v0.5.7
  loaded...` ×2, 0 DevTest lines, 0 `[OutlawMenu] ERROR`, Insert opened the menu,
  foreground MISSION tab click logged `action tab value=mission`); game stopped; saves
  restored from `%TEMP%\ffw-save-pre-drop-20261228-235344\` (`cb108872…` / `291c7869…`,
  hash-verified). Third build: build script again reported all 7 PASS lines and mod
  scripts are unchanged, so the live install still matches `release\build-full` scripts.
- **Backup:** pre-change v0.5.6 scripts in `backups\v0.5.6-pre-drop-loop\Scripts\`.
- **Nexus / GitHub:** published 2026-12-29. Nexus Mods page updated (General: version
  0.5.7, new short + full description with the MISSION ITEM DROP LOOP section; Media: all
  12 gallery images replaced, new `tab-mission.jpg` at position 9, header unchanged;
  Files: v0.5.6 WithUE4SS + ModOnly archived and replaced by v0.5.7 entries, then each
  v0.5.7 file re-uploaded once with the third-build zip, same version 0.5.7, Archive
  existing, with the v0.5.7 changelog). GitHub: commit `3242334` pushed to `main`
  (README, CHANGELOG, TEST-EVIDENCE, README-FIRST, main.lua, new DropLoop.lua,
  screenshots/tab-mission.jpg) and release `v0.5.7` created with both zips and
  SHA256SUMS.txt (asset digests verified equal to the third-build hashes). Public pages
  verified: GitHub release page/assets 200; Nexus public Version 0.5.7, IMAGES 12,
  FILES 2 (both v0.5.7 entries). Right after the final re-upload both files showed
  "This file is not yet available for download. Virus scanning is in progress."; the
  Nexus scan cleared on its own — Optional ModOnly went green first, then Main
  WithUE4SS; final check (~01:20 2026-12-29, crop `%TEMP%\ff-n3-36-crop.png`) shows both
  files green with "Mod manager download" + "Manual download" active (Main 20.9 MB
  0.5.7 uploaded 12:57AM, Optional 12.6 MB 0.5.7 uploaded 12:59AM).

### v0.5.6 release state (2026-12-28)

- **Changes:** presentation/screenshots only — menu header now `FAR FAR WEST 0.4.0.2` (no
  mod version), SETTINGS footer without version, COMBAT note reordered (Rapid Fire /
  Infinite Ammo / No Spell CD / Self Revive). No gameplay changes from v0.5.5.
- **Screenshots:** all 12 `docs\screenshots\tab-*.jpg` re-captured fresh from the clean
  v0.5.6 build with real foreground tab clicks (`action tab` logged for all 12); header has
  no mod version so they stay valid across releases. One-off native crash during the first
  capture pass (after PROGRESS tab, dump archived `%TEMP%\ffw-r13-crash-231956.dmp`, removed
  from live ue4ss) was not reproduced on relaunch — recorded in TEST-EVIDENCE.
- **Build/clean smoke:** first build all 7 PASS lines (`F4C69B8C…` / `B94A942E…`);
  clean install `Verified Outlaw Menu v0.5.6` (backup `20261228-231824`); clean launch 0
  DevTest lines / 0 `[OutlawMenu] ERROR`; all 12 tabs captured; game closed; saves restored
  from `%TEMP%\ffw-save-pre-shots-20261228-231823\` (`cb108872…` / `291c7869…`). Final build
  after evidence/screenshot update again all 7 PASS lines; final package clean-installed
  with `-SkipLaunch` (live 19 files byte-identical to `release\build-full`).
- **Nexus:** page 153 (`https://www.nexusmods.com/farfarwest/mods/153`, canonical — no
  `/games` prefix) title `Outlaw Menu - All-in-One Cheat Menu`, summary and description
  rewritten as the general 12-tab Outlaw Menu (Self Revive listed as one COMBAT toggle;
  description pasted as HTML into the rich editor — inline centering/h1 are not kept by
  the editor, title uses h2), version `0.5.6`, both zips uploaded via "Update existing
  file" + "Archive existing file" (old v0.5.2 archived under Previous files; v0.5.1/v0.5.0
  entries remain archived too), version-free header `nexus-upload\screenshots\header.png`
  and 12 fresh tab gallery images (old 13 images deleted); both file changelogs added.
  Live verified: Title, Version 0.5.6, header, IMAGES 12, new description; Files tab Main
  v0.5.6 available (Mod manager + Manual download), Optional v0.5.6 listed with Nexus
  "Virus scanning is in progress" note right after upload. Local copy/checklist in
  `nexus-upload\` (v0.5.2 package archived in `nexus-upload\archive-v0.5.2\`).
- **GitHub:** public repository `jlaiii/far-far-west-outlaw-menu` (README, CHANGELOG,
  TEST-EVIDENCE, LICENSE, THIRD-PARTY-NOTICES, licenses, screenshots, `OutlawMenu/` source,
  installer scripts, README-FIRST; excludes local-only tools/DevTest, research, backups,
  nexus-upload, HANDOFF/AGENTS) with GitHub Release `v0.5.6` assets (both zips +
  `SHA256SUMS.txt`); verified public via API.

### v0.5.5 local release state (2026-12-28)

- **Feature:** COMBAT gains a 9th toggle **Infinite Ammo** (`Cheats.lua` `infiniteAmmo`):
  pins both weapon slots' magazine and reserve ammo to max in
  `S_PlayerRuntimeStats.datasWepA/B` (`S_ItemDatas` `currentMagazineAmmos`/`currentTotalAmmos`)
  on the ~16 ms fast tick and also calls `F_RefillAllAmmo_OwningClient` on the 150 ms tick;
  nothing is saved/restored (refilling is non-destructive). COMBAT tab reflowed for 9
  toggles (34 px toggles/actions at y=122+38n / 336+38n, updated note line).
  `Cheats.ammoState()` + DevTest `ammostate` added; `state` lists `infiniteAmmo`.
- **Development verification (Woodlands mission + saloon):** saloon `ammostate` shows
  `fields=true`, both slots 0/0, ON/OFF clean. Mission (Winchester): baseline 1.2 s hold
  `mag 10/10 → 7/10`; Infinite Ammo ON → `10/10 113/113`; two more 1.2 s holds stayed
  `10/10 113/113`; **Rapid Fire + Infinite Ammo** 1.6 s hold: mid-hold and post-hold
  `10/10 113/113`, `isReloading=false`; both OFF → 1.2 s hold drained `10 → 7`; No Reload
  regression refilled `7 → 10`; `resetcheats` OK; 0 `[OutlawMenu] ERROR`/action failures.
  Dev log archived `%TEMP%\ffw-r11-dev-UE4SS.log`; dev COMBAT screenshot
  `%TEMP%\ffw-r11-combat-dev.png`. Pre-change v0.5.4 scripts backed up in
  `backups\v0.5.4-pre-infinite-ammo\`.
- **Build:** first build all 7 PASS lines (`996BE0EF…` / `767921C1…`), clean-installed and
  smoke-tested; after adding clean-smoke evidence and the refreshed COMBAT screenshot
  (`docs\screenshots\tab-combat.jpg`, v0.5.5 capture, 414,583 bytes) the final build again
  produced all 7 PASS lines — final zips/hashes in the v0.5.5 identity table above; desktop
  folder `Far Far West - Outlaw Menu v0.5.5` refreshed. Final package clean-installed with
  `-SkipLaunch` (live `OutlawMenu` 19 files, byte-identical to final
  `release\build-full\ue4ss\Mods\OutlawMenu`).
- **Clean smoke (first build, same scripts):** clean install verified `Outlaw Menu v0.5.5`
  (backup `Win64\OutlawMenu-Backups\20261228-231205`); launch log `combat noclip driver:
  per-frame engine tick loop`, `Outlaw Menu v0.5.5 loaded...`, 0 DevTest lines, 0
  `[OutlawMenu] ERROR`; foreground F8 opened header `FAR FAR WEST 0.4.0.2 | v0.5.5`;
  COMBAT tab rendered 9 toggles (incl. `Infinite Ammo: OFF`) + 4 actions with no overlap,
  captured as `docs\screenshots\tab-combat.jpg`; second F8 closed. Clean log archived
  `%TEMP%\ffw-r12-clean-UE4SS.log`.
- **Game/save state:** game closed; saves restored from `%TEMP%\ffw-save-pre-infinite-20261228-230733\`
  and hash-verified (`.save` `cb108872…`, `.save.bak` `291c7869…`); live `UE4SS.log`
  removed; live `OutlawMenu` 19 files, no `config.txt`/`test-command.txt`/`DevTest.lua`.
- **Nexus:** **not updated** (local iteration mode). v0.5.2 remains published online.

### v0.5.4 local release state (2026-12-28)

- **Features:** COMBAT gains an 8th toggle **Rapid Fire** (`Cheats.lua` `rapidFire`):
  caps the equipped weapon's `fireRate` at 0.07 s (~14 shots/sec); original saved per
  weapon actor and restored on OFF/RESET/reset/weapon switch/world change; only patches
  when `canUseWeapons == true` (lobby `BP_Item_Empty` untouched; saloon ON auto-applies on
  mission arrival). `DevTest.lua` (local-only) gained `rapidstate`; `state` lists
  `rapidFire`. MOVEMENT **Jump Height** range is now x0.5–x30 (0.25× steps to x3, then 1×
  steps; `JumpZVelocity` 840 → 25,200 at x30; reset 840). COMBAT tab now shows 8 toggles.
- **Development verification (Woodlands Woodlands mission + saloon):** Rapid Fire ON in
  mission: `fireRate 0.5 → 0.07`, `original=0.5`; 350 ms LMB hold = 5 shots vs 1 shot
  baseline; two quick 40 ms taps = 2 shots; 600 ms hold emptied the magazine and
  auto-reloaded normally; No Reload + Rapid Fire 500 ms hold kept `mag=10/10 total=113/113`;
  OFF/reset restored `fireRate=0.5`; saloon ON → mission arrival auto-applied
  (`fireRate=0.07 original=0.5`). Calling `F_Child_Shoot()` directly bypassed the delay
  (≈23 shots/s) and was removed from the design. Jump Height stepped 1.25…3 then 4…30;
  `JumpZVelocity=840.0 → 25200.0 → 840.0` after reset; down-step 4→3→2.75 verified.
  Final dev run: 0 `[OutlawMenu] ERROR`/action failures. Dev logs archived
  `%TEMP%\ffw-rapid-dev-UE4SS.log`. Pre-change v0.5.3 scripts backed up in
  `backups\v0.5.3-pre-rapid-fire\`.
- **Build:** first build all 7 PASS lines (`3BCE734C…` / `CCB56810…`), clean-installed and
  smoke-tested; after adding clean-smoke evidence and the refreshed COMBAT screenshot
  (`docs\screenshots\tab-combat.jpg`, v0.5.4 capture) the final build again produced all
  7 PASS lines — final zips/hashes in the v0.5.4 identity table above; desktop folder
  `Far Far West - Outlaw Menu v0.5.4` refreshed. Final package clean-installed with
  `-SkipLaunch` (live `OutlawMenu` 19 files, byte-identical to final
  `release\build-full\ue4ss\Mods\OutlawMenu`).
- **Clean smoke (first build, same scripts):** clean install verified `Outlaw Menu v0.5.4`
  (backup `Win64\OutlawMenu-Backups\20261228-230238`); launch log `combat noclip driver:
  per-frame engine tick loop`, `Outlaw Menu v0.5.4 loaded...`, 0 DevTest lines, 0
  `[OutlawMenu] ERROR`; foreground F8 opened header `FAR FAR WEST 0.4.0.2 | v0.5.4`;
  COMBAT tab rendered 8 toggles (incl. `Rapid Fire: OFF`) + 4 actions with no overlap,
  captured as `docs\screenshots\tab-combat.jpg`; second F8 closed. Clean log archived
  `%TEMP%\ffw-r10-clean-UE4SS.log`.
- **Game/save state:** game closed; saves restored from `%TEMP%\ffw-save-pre-rapid-20261228-224331\`
  (the user's own pre-test session state) and hash-verified (`.save` `cb108872…`,
  `.save.bak` `291c7869…`); live `UE4SS.log` removed; live `OutlawMenu` 19 files, no
  `config.txt`/`test-command.txt`/`DevTest.lua`.
- **Nexus:** **not updated** (local iteration mode). v0.5.2 remains published online.

### v0.5.3 local release state (2026-12-28)

- **Feature/fix:** Combat Noclip flight is frame-synchronized. `main.lua` drives
  `Noclip.updateCombat` with `LoopInGameThreadAfterFrames(1, ...)` (engine-tick hook, once
  per rendered frame) instead of `LoopInGameThreadWithDelay(16, ...)` (which ran at most once
  per 16 ms wall-clock and skipped frames above ~62 FPS, causing burst/snap movement). `Noclip.lua`
  steps with `UGameplayStatics.GetWorldDeltaSeconds` (os.clock fallback, 0.1 s hitch cap);
  `N.setFrameLoop`/`N.isFrameLoop` and `getCombatDebug` fields `driver`/`dtSource`/`updates`/
  `avgDt`/`maxDt`. Enable log ends `cameraFlight=1 frameLoop=1`; OFF log reports
  `updates=N avgFrame=..ms maxFrame=..ms driver=frame|delay16`; startup logs
  `combat noclip driver: per-frame engine tick loop` (or 16 ms fallback). No UI/control/
  speed/smoothing changes. `tools\DevTest.lua` (local-only) gained `combatcadence:<ms>`,
  `driver=`/`dt=` fields and `combatDriver=` in `STATE noclip`.
- **Development verification (saloon, ~75 FPS):** cadence 151 updates/2.01 s = 75.3/s vs
  75.6 FPS (`ratio=1.00`), repeat 114/1.50 s = 75.9/s, menu closed 113/1.51 s = 75.0/s;
  `driver=frame dt=engine`; forward 3.68 s at 3025 cm/s = +11,115.7 cm X, Y/Z unchanged,
  velocity `(3025,0,0)`; boost/preset 3025→6050→9680→4840→3025; teleport while flying OK;
  OFF restored MovementMode 1 / MaxFlySpeed 600 / Braking 0 / GravityScale 1.25 / collision;
  0 `[OutlawMenu] ERROR`. `check_lua.py` passed all 16 scripts + DevTest. Dev log archived
  `%TEMP%\ffw-smooth-dev-UE4SS.log`. Pre-change scripts backed up in
  `backups\v0.5.2-pre-combat-smoothing\`.
- **Build:** first build all 7 PASS lines (zips `54310CE5…` / `097C43D0…`), clean-installed and
  smoke-tested; after adding clean-smoke evidence to TEST-EVIDENCE the final build again
  produced all 7 PASS lines — final zips/hashes in the v0.5.3 identity table above; desktop
  folder `Far Far West - Outlaw Menu v0.5.3` refreshed. Final package clean-installed with
  `-SkipLaunch` (see installer output in TEST-EVIDENCE; live `OutlawMenu` 19 files,
  byte-identical to final `release\build-full\ue4ss\Mods\OutlawMenu`).
- **Clean smoke (first build, same scripts):** clean install verified `Outlaw Menu v0.5.3`;
  launch log `noclip hotkey: N (default)`, `teleport hotkey: J (default)`, `combat noclip
  hotkey: H (default)`, `combat noclip driver: per-frame engine tick loop`, `Outlaw Menu v0.5.3
  loaded...`, 0 DevTest lines, 0 `[OutlawMenu] ERROR`; saloon reached via background title
  clicks with original HUD values; foreground F8 menu header `FAR FAR WEST 0.4.0.2 | v0.5.3`
  with 12 tabs; second F8 closed. Clean log archived `%TEMP%\ffw-smooth-clean-UE4SS.log`.
- **Game/save state:** game closed; saves restored from `%TEMP%\ffw-save-pre-smooth-20261228-221955\`
  and hash-verified (`.save` `291c7869…`, `.save.bak` `3ee242e3…`); live `UE4SS.log` removed;
  live `OutlawMenu` 19 files, no `config.txt`/`test-command.txt`/`DevTest.lua`.
- **Nexus:** **not updated** (local iteration mode). v0.5.2 remains published online.

### v0.5.2 final release state (2026-12-28)

- **Feature:** Combat Noclip toggle hotkey default **H** (rebindable in SETTINGS → NOCLIP &
  COMBAT HOTKEYS; saved as `combatKey=` in config.txt; conflict checks against Noclip and
  Teleport keys). Movement keys stay fixed W/S/A/D, Space/Left Ctrl, R. Final scope removed
  the earlier movement-key rebinding expansion attempted during this round.
- **Development verification:** rebound H→G via SETTINGS button; conflict with N rejected;
  foreground G toggled Combat Noclip ON (`[Noclip] combat noclip ON ... cameraFlight=1`) and
  OFF; H ignored after rebind; restart loaded `combat noclip hotkey: G (from config.txt)`;
  reset to H and foreground H toggled ON/OFF; no Lua/module/action errors. `check_lua.py`
  passed all 16 scripts + DevTest.
- **Build:** `tools\build-release.ps1` all 7 PASS lines; final zips above; desktop folder
  refreshed; TEST-EVIDENCE SHA above.
- **Clean install + smoke:** final package clean-installed with `-SkipLaunch` (latest backup
  `Win64\OutlawMenu-Backups\20261228-215239`, `Verified Outlaw Menu v0.5.2`, SUCCESS, installer
  prints `Default keys: Noclip N, Combat Noclip toggle H, Teleport-to-Look J`). Live mod =
  19 files, byte-identical to final `release\build-full\ue4ss\Mods\OutlawMenu`; no
  config/test-command/DevTest. Clean launch log: `noclip hotkey: N (default)`, `teleport
  hotkey: J (default)`, `combat noclip hotkey: H (default)`, `Outlaw Menu v0.5.2 loaded...`,
  0 DevTest lines, 0 `[OutlawMenu] ERROR` lines. F8 header `FAR FAR WEST 0.4.0.2 | v0.5.2`;
  all 12 tabs clicked + captured (`%TEMP%\ffw-kb-tab-*.png` → `docs\screenshots\tab-*.jpg` →
  `nexus-upload\screenshots`); SETTINGS shows the new hotkey UI, MOVEMENT shows toggle H;
  foreground H toggled Combat Noclip ON then OFF. Clean log archived
  `%TEMP%\ffw-kb-clean-UE4SS.log`.
- **Game/save state:** game closed; saves restored from pre-test copy
  `%TEMP%\ffw-save-pre-kb-20261228-213948\` (`.save` SHA-256 `291c7869…`, `.save.bak`
  `3ee242e3…`; original baseline backup `ca96ea12…` remains in
  `%TEMP%\ffw-save-backup-20261228-145720\`).
- **Nexus:** **v0.5.2 published** at https://www.nexusmods.com/farfarwest/mods/153 by
  **jlaiii**: both v0.5.2 files uploaded/updated (v0.5.1 archived under Previous files),
  Version 0.5.2, short + rich descriptions, v0.5.2 header, 13 new gallery images (Self Revive
  prompt + 12 v0.5.2 tabs), file changelogs. Verified live on the Files tab: both v0.5.2 rows
  show the green check and active Mod Manager / Manual download buttons. The aggregate page
  badge still read `Some files not scanned` at verification (likely archived/older files).

### v0.5.1 final release state (2026-12-28)

- **Build:** `tools\build-release.ps1` exit 0 with all 7 PASS lines (`full mod files
  match project source (19 files)`, `no helper/config/log/crash artifacts in full`,
  `full installer scripts match release source`, `modonly mod files match project
  source (19 files)`, `no helper/config/log/crash artifacts in modonly`, `modonly
  installer scripts match release source`, `WithUE4SS loader core matches vendor
  UE4SS core (18 files)`). `tools\check_lua.py` passed all 16 `OutlawMenu\Scripts\*.lua`
  files and `tools\DevTest.lua`. Final zips: `OutlawMenu-v0.5.1-ModOnly.zip`
  13,080,454 bytes `57A4AD66…`; `OutlawMenu-v0.5.1-WithUE4SS.zip` 21,820,905 bytes
  `FA5E0284…`; `TEST-EVIDENCE.md` SHA-256 `6217FC1F…`. Desktop folder
  `Far Far West - Outlaw Menu v0.5.1` refreshed with both zips, docs, licenses,
  screenshots, installer scripts and source.
- **Development verification:** `research/test-round-7.md` records live saloon QA of
  the v0.5.1 camera-look combat flight: pitch +45° and −45° matched horizontal/Z
  deltas; foreground W at pitch 30°/yaw 90° moved exactly `(0, cos30°, sin30°)`;
  foreground D/A strafed ±Y with X unchanged; Space climbed with Falling→Flying
  restore; boost/preset 3025/6050/4840/9680 read back; teleport reset velocity and
  stayed flying; OFF restored `MaxFlySpeed=600/Braking=0/GravityScale=1.25/collision
  3/Walking`; `cameraFlight=1` logged on enable. All v0.5.0 Self Revive evidence and
  mission weapon/spell tests remain preserved in TEST-EVIDENCE.md below.
- **Installer temp tests:** build-full clean 19 files + `Verified Outlaw Menu v0.5.1`
  + SUCCESS/no backup; overwrite install backed up + preserved config (`smoke5-marker=42`,
  20 files); build-modonly over existing UE4SS backed up + preserved config; build-modonly
  with no UE4SS failed cleanly (`Use the WithUE4SS package instead.`).
- **Live clean install:** first clean install backed up test build to
  `Win64\OutlawMenu-Backups\20261228-211016` (test build) and installed 19 files; final
  clean install after docs/screenshots rebuild backed up to
  `Win64\OutlawMenu-Backups\20261228-211552`, verified `Outlaw Menu v0.5.1`, SUCCESS;
  live `Win64\ue4ss\Mods\OutlawMenu` = **19 files**, `diff -rq` matches
  `release\build-full\ue4ss\Mods\OutlawMenu`; no `config.txt`, `test-command.txt`,
  `DevTest.lua`, logs or crash dumps.
- **Clean smoke test (no DevTest):** Steam → EULA → CREATE SESSION → OFFLINE/LAN →
  saloon. Log: `noclip speed preset: 5x (default)`, `noclip hotkey: N (default)`,
  `teleport hotkey: J (default)`, `menu key bound: Insert`, `menu key bound: F8`,
  `mouse click routing bound`, `Outlaw Menu v0.5.1 loaded. Insert or F8 opens the
  menu.`, `Outlaw Menu v0.5.1 loaded: 12 tabs, cheats, self revive, progress, jokers,
  aimbot, world, mission controls, teleport, combat noclip ready.`; **0 DevTest lines,
  0 `[OutlawMenu] ERROR` lines**. F8 opened header `FAR FAR WEST 0.4.0.2 | v0.5.1` over
  the saloon; all 12 tabs clicked with foreground clicks and captured
  (`%TEMP%\ffw-r7-tab-*.png` → `docs/screenshots/tab-*.jpg`, synced to
  `nexus-upload\screenshots`); MOVEMENT shows the new W-look copy. MOVEMENT →
  COMBAT NOCLIP logged `combat noclip ON ... mode=5 collision=0/true ... cameraFlight=1`;
  F8 closed menu; foreground W 1000 ms flew from inside the saloon through the wall to
  outside cliffs (collision off); F8 → MOVEMENT → COMBAT NOCLIP logged `combat noclip
  off` and footer `Combat noclip off. Back to your character.`. One discarded initial
  clean-smoke attempt accidentally opened the game's Esc pause while the menu was open
  and logged a CanvasView pooled-widget render error (`CanvasView.lua:222`); relaunched
  fresh without the pause, zero errors. Not a v0.5.1 regression; note recorded in
  TEST-EVIDENCE.
- **Game/save state:** game closed (no FarFarWest processes); clean smoke log archived
  to `%TEMP%\ffw-smoke6-UE4SS.log` and removed from live; saves restored from pre-test
  copy `%TEMP%\ffw-save-current-20261228-210050\`:
  `76561198077441119.save` SHA-256 `3ee242e3ac645e0090d4bfc35ae5dcc423c268ebecafee00b3dc9b929f6774bf`,
  `.save.bak` `aaeb55f525d663c34da77bb52609dff355cc62dabdf342cc21c429c7a1e69324`
  (pre-test state; baseline backup `ca96ea12…` / `0e8c267f…` remains in
  `%TEMP%\ffw-save-backup-20261228-145720\`). Installer backups `20261228-211016`
  (dev test) and `20261228-211552` (final clean) retained.
- **Nexus:** **v0.5.1 published** at https://www.nexusmods.com/farfarwest/mods/153
  by **jlaiii**: main file `Outlaw Menu v0.5.1 - With UE4SS (Recommended)` (20.8 MB,
  0.5.1) + optional `Outlaw Menu v0.5.1 - ModOnly (For Existing UE4SS)` (12.5 MB, 0.5.1),
  both green-checked and Virus scan Safe to use; v0.5.0 moved to Previous files with
  archived existing files; header replaced with v0.5.1 banner; gallery old v0.5.0 tab
  images removed and replaced with 12 v0.5.1 tab screenshots alongside selfrevive-prompt;
  mod Version 0.5.1, short description and rich description updated (What's New in v0.5.1
  - Combat Noclip Flies Where You Look); file changelog added for both files. Local
  source copy in `nexus-upload\` (DESCRIPTION.bbc, UPLOAD-CHECKLIST.md, final zips,
  SHA256SUMS.txt, 13 gallery images + `header-v0.5.1.png`).

### v0.5.0 final release state (2026-12-28, preserved)

- **Build:** `tools\build-release.ps1` exit 0 with 7 PASS lines (`full mod files match
  project source (19 files)`, `no helper/config/log/crash artifacts in full`, `full
  installer scripts match release source`, `modonly mod files match project source
  (19 files)`, `no helper/config/log/crash artifacts in modonly`, `modonly installer
  scripts match release source`, `WithUE4SS loader core matches vendor UE4SS core
  (18 files)`). `tools\check_lua.py` passed on all 16 `OutlawMenu\Scripts\*.lua` files
  (incl. `SelfRevive.lua`) and `tools\DevTest.lua` (local-only helper; not shipped).
- **Development verification:** `research/v06-selfrevive-probe.md` and
  `research/test-round-6.md` record the Self Revive probe and live QA (3 launches,
  Woodlands solo): probe verified `BP_PlayerGhost_C` window, working
  `F_Revive_Server()`, solo time freeze via `SetGlobalTimeDilation(0.0001)`, and 3 s
  protection via `ps.invincible`; QA verified prompt overlay (menu closed and above
  menu), 12.8 s frozen ghost, Y revive (new `BP_Player_C`, health 130/130,
  `invincible` true 3.02 s then false, mission continues, W/LMB work), God Mode kept
  after protection expiry, N decline after `ignoredPawn` fix (leaderboard ~8.5 s),
  reset during prompt restores TD/closes prompt, saloon toggle/reset, all 12 v0.5.0
  tab screenshots + prompt screenshot. All v0.4.0 evidence (`test-round-5.md`,
  `v05-probe.md`) remains preserved.
- **Installer:** tested on temp fake Win64 folders: build-full clean (19 files,
  verified, SUCCESS, no backup message), build-full over existing install (backup,
  config marker preserved), build-modonly over existing UE4SS (backup, config
  preserved), build-modonly without UE4SS (fails cleanly with WithUE4SS message).
  Real clean install logged `Backup saved to: ...\Win64\OutlawMenu-Backups\20261228-175051`,
  `Verified Outlaw Menu v0.5.0`, `SUCCESS!`. Fresh-install backup message only prints
  when a backup was made; backup names suffix `-2/-3` on same-second collisions;
  required files include `Scripts\SelfRevive.lua`.
- **Live clean install:** game closed; installer script placed `release\build-full` into
  Win64 (`dwmapi.dll` SHA-256 `f8bec398fcbb2e3e8d1ef2875cafcc15d09f82073402fc9879a9cbf78b8d9514`).
  Live `Win64\ue4ss\Mods\OutlawMenu` = **19 files**, byte-identical to
  `release\build-full\ue4ss\Mods\OutlawMenu` (diff -rq matches; docs-only rebuild after
  smoke did not touch mod files); no `config.txt`, `test-command.txt`, `DevTest.lua`,
  logs, or crash dumps.
- **Clean smoke test (no DevTest):** clean-installed from `release\build-full`, launched
  through Steam, title clicks reached Offline/LAN saloon. Log: defaults `noclip speed
  preset: 5x`, `noclip hotkey: N`, `teleport hotkey: J`, `menu key bound: Insert`,
  `menu key bound: F8`, `mouse click routing bound`, `Outlaw Menu v0.5.0 loaded.
  Insert or F8 opens the menu.`, `Outlaw Menu v0.5.0 loaded: 12 tabs, cheats, self
  revive, progress, jokers, aimbot, world, mission controls, teleport, combat noclip
  ready.`; 0 DevTest lines. Foreground F8 opened header `FAR FAR WEST 0.4.0.2 | v0.5.0`
  with 12 tabs; COMBAT showed 7 toggles (incl. Self Revive) + 4 actions; real click
  Self Revive OFF→ON (footer ON text + `[SelfRevive] enabled`, no saloon prompt) and
  ON→OFF (`[SelfRevive] disabled`); MISSION/WORLD/CHARACTER tabs rendered; F8 closed;
  N freecam ON (`MoveSpeed 600.0 -> 3025.0 (5.0x normal 605.0)`) and OFF; J teleport
  hit surface and moved player; no config created; screenshots in
  `%TEMP%\ffw-smoke5-*.png` (not packaged).
- **Game/save state:** game closed (no FarFarWest processes); live `UE4SS.log` archived
  to `%TEMP%\ffw-smoke5-UE4SS.log` and removed; saves restored from
  `%TEMP%\ffw-save-backup-20261228-145720\` and hash-verified:
  `76561198077441119.save` `ca96ea126ef689a474ac66fad4bb954d23f64d8450e8da1261785c5b4d88b42d`,
  `.save.bak` `0e8c267f6dd0d9a7224a15e9de1908d6bddbd177c8cafa2964315434d391f025`.
  Installer backup at `Win64\OutlawMenu-Backups\20261228-175051`. **Nexus upload published**
  at https://www.nexusmods.com/farfarwest/mods/153 by `jlaiii` (28 Dec 2026):
  main `Outlaw Menu v0.5.0 - With UE4SS (Recommended)` 20.1 MB, optional
  `Outlaw Menu v0.5.0 - ModOnly (For Existing UE4SS)` 11.7 MB, 13 gallery screenshots
  + custom 1300×372 header banner, formatted description (Self Revive + one-click
  install steps + 12-tab features + controls + requirements + limitations + credits),
  tags Gameplay / User Interface / AI-Generated Content, AI disclosure and third-party
  credits completed, virus scan Safe to use. Local source copy remains in `nexus-upload\`.

## Current limitations / untested

- **Built-in cheat facts (v0.4.0):** verified live — Finish Objective (`F_FinishMainObjective`), Call Extraction (`BP_TrainExtraction_C.F_ForceTrainExtraction`, streamed sublevel accepted), Spawn Boss (`BP_BossSpawner_C.F_Activate(0,0,pawn)`, enemies 12→13), Spawn Modifier (`modifierMirage`; only loaded modifier class on this build, dynamic discovery implemented), Add 10 Uranium (`F_AddUranium(10)`), Start Storm (`BP_Event_Storm_C` spawn + `F_AppearStorm`, eventRunning=true) / Stop Storm (`F_DisappearStorm` + `F_Child_StopEvent`, actor removed), Reveal Map, End Mission Win (`F_EndGame_Server` → leaderboard), Return to Saloon, Unlock All Challenges/Difficulties (save writes, backups restored), Refill Ammo (mag 8/10→10/10), Reset Spell Cooldowns (89→0), No Spell CD spam (+5 spell actors, cooldown 0). **Not exposed honestly:** End Game LOSE (no verified loss function/flag), Reset Save File (destructive), Open Shader Map (developer tool), lobby shop/journal/list/recording/debug buttons; Add Disturbance Level calls `F_AddDisturbanceLevel_Server(1.0)` but no visible offline effect (fields stayed 0).
- **Combat Noclip jump fix:** ON zeroes `JumpZVelocity=0`, `GravityScale=0`, `JumpMaxCount=0`; rapid/held Space tests in saloon and Woodlands gave zero drop, Z rose, MovementMode stayed 5 (a brief Falling→Flying restore may log once, with no fall); OFF restores 840/1.25/1, Walking, collision 3/true, and normal jumping verified. Vertical speed equals fly speed.
- **Stat Points / Joker Slots / Prestige / Giant Heads:** unavailable (no verified
  save field/key; no bone-scale setter for heads); reported honestly, never faked.
- **Bow Homing:** honest-unavailable on 0.4.0.2 (runtime probe found no writable arrow
  velocity/direction property).
- **All Crits / Ricochet Auto-Aim / Damage / Rainbow Trail:** property writes verified
  (bone-list union 6→9 saloon, 6→54 mission enemy, restored; `ricochetsLeft` 0→2→0;
  `damageBonusPercent` 1.0→1.5→1.0; 178 pooled bullet colors tinted/restored). Actual
  crit damage, in-flight bounce, damage numbers and visual trail appearance were not
  independently observed. Ricochet calls `F_MakeBulletRicochetOnNearestEnemy` only when
  `isRicocheting`; arrow `isCritical` is set but arrow damage not measured.
- **FOV:** 16 ms reapply holds 90–92° for 90° in saloon; mission readback at +3.4 s was
  94.5° (game easing) while visual zoom confirmed. Combat Noclip Space briefly flips to
  Falling and runtime restores Flying; vertical speed equals flight speed (fast at high
  presets). Teleport objective/boss tested in Woodlands (two randomized missions) only;
  other maps untested. Free-camera Noclip exit in the saloon can swap
  `BP_Player_Lobby_C` → `BP_Player_C`; re-enter/relaunch if mission prompt fails.
- **Aimbot:** no line-of-sight check; HOLD `targetName` stayed nil in the latest mission
  run (no enemy in FOV at objective/boss areas); previous v0.2.0 mission HOLD/ALWAYS
  verification is retained. Weakspot bones verified on saloon training targets only;
  Heal Bell threshold and pig/bell/gift targets not observed live.
- **Stats Cap +60:** toggle/hook verified, live upgrade-menu widget patch not exercised.
  **God Mode:** `invincible=true`/health top-up verified, controlled enemy-hit negation
  not tested. **Joker ground pickup:** drop actor verified, pickup not performed.
- **Window/layout:** 10 tabs verified at 2560×1440; 760×560 minimum layout was not
  visually resized (layout code fits panels ≤480 px and 11 pt tabs).
- **Other:** Woodlands (Easy) offline only; other maps, multiplayer/dedicated clients,
  prop 30-cap, 8× freecam preset in mission (saloon freecam 8× and mission Combat
  Noclip 8× verified) untested. Menu English only.
- **Transient log:** `[Aimbot] class discovery failed: nil` can appear with ESP enabled
  during mission travel; benign and self-correcting.
- **Screenshots:** v0.3.0 captures were taken during testing before the version bump;
  some headers show v0.2.0 while the shipped build declares v0.3.0.

## Suggested next steps

0. **Self Revive co-op test:** with a second player, verify no solo freeze occurs,
   Y's `F_Revive_Server()` revives locally/remotely, and N leaves the teammate path
   untouched; also confirm Y/N do not cause unwanted Quick Chat/PTT interference.
1. **Stats Cap +60 live test:** enter the saloon, open the game's upgrade menu with
   the toggle ON, confirm `UI_Equipment_Item_C.amountAvailableUpgrades=-1`, the `∞`
   label, purchase behavior, and OFF restore.
2. **God Mode hit test:** take a controlled enemy hit with God Mode ON/OFF.
3. **Joker ground pickup:** spawn in a mission, walk over the drop, confirm the Joker
   is added; also test DIRECT duplicates/limits and other mission maps.
4. **Aimbot extras:** verify pig/bell/gift filter targets and weakspot bone choice in
   a real mission; test Heal Bell HP near a heal bell; observe an in-flight Ricochet
   Auto-Aim bounce and All Crits damage; verify HOLD target lock with enemies in FOV.
5. **Teleport/weather/props other maps:** test objective/boss teleport in non-Woodlands
   missions, mission freecam 8× preset, prop 30-cap and 760×560 window layout.
6. **Optional unimplemented features:** Stat Points/Joker Slots via upgrade-budget
   mechanisms if a verified hook is found, Giant Heads only if a bone-scale setter is
   exposed, Bow Homing only if a writable arrow steering property appears, or an RU
   language toggle.
7. After any future change, rebuild with `tools\build-release.ps1`, reinstall the
   clean package, and re-run the clean smoke test.

## Copy-paste starter prompt

```text
You are taking over the Far Far West "Outlaw Menu" mod. Work only in:
C:\Users\PC\OneDrive\Documents\deepseek-harness\default-workspace\ffw-menu-mod

Read HANDOFF.md first, then README.md and TEST-EVIDENCE.md. The baseline is Outlaw
Menu v0.5.1 for Far Far West 0.4.0.2 with UE4SS v3.0.1-1183. It is not a git repo.
The v0.1.0/v0.2.0 known-good backups (backups\ffw-menu-mod-v0.1.0-known-good-2026-12-28\, backups\v0.2.0-known-good-2026-12-28\ and
backups\OutlawMenu-v0.1.0-known-good-2026-12-28.zip) must stay untouched.

The user is testing on the same PC. Do not repeatedly take focus, stop their game,
overwrite saves, or change the live install while they are in a session unless they
ask for it. Use the DevTest command-file workflow and logs for verification when
foreground input is unavailable.

The mod has 13 tabs: RESOURCES, PROGRESS, JOKERS, COMBAT, AIM & ESP, MOVEMENT,
CHARACTER, WORLD, MISSION, PROPS, TELEPORT, SETTINGS, ABOUT (added v0.5.9). Preserve v0.1.0–v0.4.0
features (preset-only Gold/Souls, Noclip 5x default with R boost, rebindable N/J
hotkeys, exit-at-camera, no-zoom camera, resource presets, progress levels, Joker
spawner, combat cheats, aim assist/ESP, Noclip speed presets 5/6/8/10/12/15x, Combat
Noclip with jump suppression, weather/time-of-day, props, teleport, built-in
cheat-menu equivalents, one-click installer, screenshots of every tab) and the
v0.5.1 Combat Noclip camera-look flight fix (W/S fly smoothly along full look
pitch+yaw incl. up/down, A/D strafe, Space/Ctrl vertical, presets/boost, teleport
reset) and the v0.5.0 Self Revive feature (COMBAT toggle, Y/N prompt overlay, solo
time freeze, Y revive with 3s protection, N decline). Keep
unavailable/omitted items honest (Stat Points, Joker Slots, Prestige, Giant Heads,
Bow Homing, End Game LOSE, Reset Save File, Open Shader Map). Never ship DevTest.lua,
test-command.txt, config.txt, logs, or crash dumps in the mod folder/archives (installer
scripts are intentional release files). Restore original save values (Gold 9,999,999 /
Souls 9,999,999, Blueprints 3, Quest Tokens 4, Jingle Bells 116, 118 rows) after tests.
Use tools\build-release.ps1 for releases; read release\dist\SHA256SUMS.txt after a build.

Start by summarizing the current mod, checking the live state, and asking me which
feature(s) or fix I want first.
```
