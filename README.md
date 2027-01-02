# Outlaw Menu

An in-game **14-tab mod menu** for **Far Far West 0.4.0.2** — resources, progress, Jokers, combat options, aim & ESP, movement, world, missions, a co-op player list with player actions, props, teleport and settings in one clean window. Free, open source, MIT.

![Outlaw Menu](docs/site-img/tab-resources.webp)

**Website:** [jlaiii.github.io/far-far-west-outlaw-menu](https://jlaiii.github.io/far-far-west-outlaw-menu/) · **Download:** [GitHub Releases](https://github.com/jlaiii/far-far-west-outlaw-menu/releases) · [Nexus Mods](https://www.nexusmods.com/farfarwest/mods/153)

- **Version:** 0.5.33 (published 2027-01-01: [GitHub Release v0.5.33](https://github.com/jlaiii/far-far-west-outlaw-menu/releases/tag/v0.5.33) + [Nexus Mods page 153](https://www.nexusmods.com/farfarwest/mods/153))
- **Game:** Far Far West 0.4.0.2 — CL 5353, Steam build 27610343 (UE 5.8.4)
- **Type:** UE4SS Lua mod (loader: UE4SS v3.0.1-1183 with the 0.4.0.2 signatures)
- **Made with AI:** fully built with **DeepSeek** (DeepSeek Harness, DeepSeek V4.1-Flash) and the **OMP** coding agent — a test and fun project.

## Features

| Tab | What it does |
| --- | --- |
| **RESOURCES** | Gold / Souls presets (10K → 999M); Blueprints, Quest Tokens, XP Tickets, Fishcoins, Jingle Bells. |
| **PROGRESS** | Hero / weapon / magic levels, Save Unlocks, **Max Upgrade Points** (unlimited weapon/character upgrade budget in the saloon upgrade screen); **SERVICES**: Weapon Shop anywhere (F2) and **Basically Free Titles**. |
| **JOKERS** | 153-Joker catalog with browser and spawner (direct or ground pickup); **Unrestricted Jokers** opens shop/Gamba/loot flags on all 188 Joker rows. |
| **COMBAT** | **Weapons & Spells Anywhere** (ON by default — use your gun and spells in the saloon and anywhere), God Mode, Infinite Dash, No Reload, Infinite Ammo, No Recoil, Rapid Fire, No Spell Cooldown, Freeze Enemies, **Enemies Ignore You** (clears enemy targets/detection types and detection radii so enemies stop detecting, chasing and attacking you; OFF restores them), automatic Self Revive, **No Friendly Fire** (host-side player-vs-player damage guard), **Exploding Hat** (OFF / SMALL ripple / NUKE on Battlecry hat throw), **Explosive Bullets** (OFF / SMALL / NUKE — your gunshots detonate on impact where you aim), **Unlimited Jump** (jump again and again while in mid-air); Kill All, Heal, Refill Ammo, Reset Spell Cooldowns. |
| **AIM & ESP** | Aim assist, **Magic Bullet** (silent shot redirection to the nearest enemy in the Aim FOV, without moving your crosshair), All Crits, Ricochet Auto-Aim, target filters, passive ESP overlay; **ADS FOV Boost** (OFF / -50% / -75% / -100% aim zoom-loss reduction). |
| **MOVEMENT** | Free-camera Noclip, Combat Noclip 3D flight, speed presets, Run Speed, Jump Height x0.5–x30, Low Gravity, Slow Motion, **Jetpack Deluxe** (infinite fuel, momentum kept, 4-way WASD air control, adjustable cruise speed 500–3000, default 1500) with a **SPAWN JETPACK** button right beside it (spawns the Jetpack item straight into your hands), **Auto Bhop Dash** (hold Left Shift on the ground; interval 0.05–1.0 s, default 0.20). |
| **CHARACTER** | Third Person & distance, FOV, Damage multiplier, Player Size, Giant Heads, Rainbow Trail; **Speedometer HUD** (mission-only bottom-right overlay; km/h / mph / m/s; 3 layouts; live/average/max speed). |
| **WORLD** | Time of day, weather, Restore Sky, Reveal Map, Storm Event, 14-prop spawner; **Auto Grabber** (mission-only chests / ammo / gold ore, radius 200–2000, default 1000) and **More Enemies** (host-side spawn multiplier x1/x2/x3/x4/x5/x10 with faster spawn delays). |
| **MISSION** | Finish Objective, Call Extraction, Spawn Boss/Modifier, End Mission, Uranium, Disturbance, Return to Saloon, and the **Mission Item Drop Loop** (Gold / Souls / Uranium pickups). |
| **PLAYERS** | Co-op session list (names, health, distance). Select a friend: Teleport to Player, Bring to Me, Heal to Full, Revive, **Keep Frozen (ON/OFF toggle, re-freezes every 2.4 s)**, Clear Buffs, Low Gravity, Speed Boost, Voodoo Curse, Shroom Trip, Drop Gold / Souls / Uranium, Drop Selected Joker, Gift Pack (gold+souls+uranium+Joker), Spawn Prop, Launch Up, Spin 180, Bonk -10, Big Bonk -50, Spawn Boss on them (mission), Explosion FX. Team controls: **Auto Revive**, **Auto Heal**, Revive All, Heal All, Bring All to Me, **Freeze All (ON/OFF toggle keeps all friends frozen)**, **Gift 20 Each to All (ON/OFF toggle, auto-repeats every 5 s)**, Clear Buffs All. Friend actions keep working after a friend dies/respawns (the mod follows each PlayerState's current pawn instead of stale old ones). **Attach to Player** stands you on the selected friend's head and follows them (look around and shoot while attached; **Detach** to stop). |
| **PROPS** | 14-prop spawner with quick spawn and Clear. |
| **TELEPORT** | Teleport to look (default J, rebindable), objective, and boss with safe landing. |
| **SETTINGS** | **SAVE MOD SETTINGS / saved mod profile** (toggles, values, aim/world/drop/team settings and hotkeys in `config.txt`, loaded on restart and re-applied when joining games), **CLEAR ALL HOTKEYS** (unbinds Noclip, Teleport-to-Look and Combat Noclip; Insert/F8 stay), rebind Noclip / Combat Noclip / Teleport keys, Reset All Mod Options; **More Players (Host)** lobby cap 4/6/8 and **Debug & Issue Capture** (timestamped report + `.zip` in `OutlawMenu/debug-reports`). |
| **ABOUT** | Current mod version (`Version 0.5.33`), links to GitHub and the website, author **jlaiii**, AI-made note, disclaimer. |

## Install (3 easy steps)

**New to modding? Download `OutlawMenu-v0.5.33-WithUE4SS.zip` — it includes everything.** Choose **ModOnly** only if UE4SS is already installed in your game folder. On Nexus Mods use **Manual Download** (not Vortex — Vortex cannot run the installer).

1. **Extract the whole ZIP first.** Right-click the downloaded ZIP → **Extract All...** → extract it to a normal folder such as `Downloads\OutlawMenu`. Do not run anything from inside the ZIP preview or from the game folder.
2. **Double-click `INSTALL-OUTLAW-MENU.bat`** in the extracted folder (or read `START-HERE.txt` first). Click **Yes** on the Windows administrator prompt. If Windows shows a blue *"Windows protected your PC"* notice, click **More info → Run anyway**. The installer finds Far Far West automatically, closes it if open (press Enter/Y), backs up existing files, keeps your settings and other UE4SS mods, installs the mod, verifies it and asks whether to launch the game.
3. **Open the menu in game.** Launch Far Far West and wait for the bottom-left notice **`OUTLAW MENU v0.5.33 LOADED`**, then press **Insert** or **F8**.

The installer shows numbered steps and prints **`SUCCESS! Outlaw Menu v0.5.33 is installed.`** when done. Nothing is copied by hand, and you do **not** need Vortex. If the game was open, the installer asks before closing it.

**Not seeing the menu?** Double-click **`DIAGNOSE-OUTLAW-MENU.bat`** in the extracted folder. It runs read-only checks, writes `OutlawMenu-Diagnostics.txt` to your Desktop, and creates a ready-to-share **`OutlawMenu-Issue-Report-<stamp>.zip`** containing the diagnostics, UE4SS/Outlaw Menu logs, `config.txt`, `diagnostics-last/prev.txt`, latest in-game debug report and latest crash dump. For in-game problems use **SETTINGS → CAPTURE DEBUG REPORT (.ZIP)**; nothing is uploaded automatically. If Windows antivirus quarantined `dwmapi.dll` or `ue4ss\UE4SS.dll`, allow/restore them (or add the game's Win64 folder as an exclusion) and run the installer again. If the doctor reports **UE4SS is not installed**, you downloaded ModOnly — use WithUE4SS instead.

Manual install and dev setup: [docs/TESTING.md](docs/TESTING.md). Full troubleshooting: [docs/REFERENCE.md](docs/REFERENCE.md#troubleshooting).

## Controls

| Key | Action |
| --- | --- |
| **Insert / F8** | Open / close the menu |
| **Mouse** | Click buttons |
| **N** | Noclip (rebindable / unbindable in SETTINGS) |
| **H** | Combat Noclip toggle (rebindable / unbindable in SETTINGS) |
| **J** | Teleport to look (rebindable / unbindable in SETTINGS or TELEPORT) |

**God Mode** sets `invincible=true` and keeps health/shield full; **Self Revive** is a toggle that revives you automatically (3 s protection); **Drop Loop** spawns real pickup actors around you in a mission. All three work offline and in co-op (host or guest).

## What's new in v0.5.33

- **Spawn Jetpack (MOVEMENT):** click **SPAWN JETPACK** next to the JETPACK DELUXE toggle to spawn the game's Jetpack item straight into your hands (uses the game's own item spawner; refuses duplicates while you are already holding one). Verified in the saloon and in a mission.
- **Explosive Bullets (COMBAT):** click to cycle **OFF / SMALL / NUKE**. Each gunshot detonates where the bullet lands — SMALL fires the game's 18-explosion ripple at the impact point (or at the end of your aim line if nothing is hit); NUKE drops a real radioactive-barrel nuke there. Uses the same shot detection as the ammo HUD and a 0.35 s cooldown so rapid fire cannot flood the game. Saved in mod profiles (`explodingHat.bulletMode`).
- **Unlimited Jump (COMBAT):** while ON, your jump counter is refilled continuously so you can keep jumping in mid-air.
- **Smoother Noclip camera (N):** entering free-camera Noclip now starts exactly at your camera position (no forward jump/zoom pop), hides your character while flying, and copies your character camera's post-process settings onto the freecam camera (FOV/focal length/post-process stay identical across enter and exit).
- **PLAYERS tab fixed for friends in co-op:** player actions now resolve each friend through their PlayerState's own pawn (`GetPawn()`), so after a friend dies, revives, respawns or joins mid-mission stale/old pawns at (0, 0, 0) can no longer make Teleport, Bring, Heal, Buffs, Gifts, Launch and the other actions fail or hit the wrong actor. Verified live in a real public co-op session as a guest: friend Health updated 84 → 100 after clicking **HEAL TO FULL**; Teleport to Player, Gift Pack, Drop Gold, Spin and Freeze all ran through the host successfully.
- **UE4SS wrapper safety:** `Util.unwrap` now compares wrappers with `rawequal` so comparing two different UE4SS userdata objects can never trigger the native `__eq` callback and crash the Lua VM.

## What was new in v0.5.32 (published)

- **Crash fixes from stress testing:** `Util.unwrap`/`U.text` no longer call `:get()`/`ToString()` on UE4SS object/struct userdata (stopped the caught-error traceback flood that crashed the Lua VM); the menu host is kept attached (hidden) across close/open so widgets are reused instead of rebuilt on GC'd trees; keybind/mouse callbacks only record intents and the 33 ms menu loop performs the action (no more `ExecuteInGameThread` re-entry inside keybind callbacks — fixes the reproducible F8 toggle-storm crash). Verified: 145 open/close cycles from 1,680 F8 presses, 29 mixed click+bridge+F8 rounds, full spam suite — 0 crashes, 0 errors.
- **Mod Profiles:** SETTINGS → MOD PROFILES — named profiles with a click-and-type name box, `<`/`>` selector, SAVE CURRENT, LOAD, NEW, RENAME, DELETE and SET AS STARTUP DEFAULT. Profiles store all module options + hotkeys + Noclip speed in `config.txt` (`profileVersion=2`); the startup default loads automatically every launch; old v0.5.31 configs migrate to a "Default" profile automatically.
- **Character skins, mounts & titles:** CHARACTER → CHARACTER SKINS, MOUNTS & TITLES — UNLOCK ALL SKINS (37), UNLOCK ALL MOUNT SKINS (7), FREE TITLES (40), each with `<`/`>` name browsing; all edits are saved/restored and follow profiles.
- **Max Upgrade Points:** the old Stats Cap +60 toggle is now clearly labeled and unlocks the full weapon/character upgrade budget in the saloon upgrade screen.
- **Docs:** Nexus description rewritten to be short and user-friendly; feature-credit list removed.

## Stability and performance fixes (v0.5.31)

- **Freeze/stutter hardening from a user report ("Game would randomly freeze after installation and after changing the value in resources"):** background work was cut down (18 separate timers merged into 8 per-cadence schedulers, the per-frame loop skips disabled features and allocates nothing, the diagnostics snapshot runs every 10 s with cached module states, menu state reads are cached, the startup crash-dump listing no longer blocks mod load, and `actions.log` uses one persistent handle instead of open/close per line). The open menu now redraws only when its content actually changed instead of rebuilding all UMG widgets twice a second.
- **Resource, Progress and Gold/Souls edits no longer block the click:** the value is written immediately, then after 0.30 s of quiet (more clicks reset the timer) the mod requests the game's own deferred save (`F_ForceSaveSmallDelay`), refreshes the HUD once (one widget lookup + update pass) and verifies the save at +0.9 s, falling back to a forced save if needed. Rapid clicks are coalesced into one save and one HUD refresh; closing the menu or changing level flushes immediately. Failed actions no longer run a HUD refresh.
- **Click backlog guards:** a click that is already queued blocks further clicks until it runs, and queued panel triggers cannot pile up behind a slow frame.
- **Unrestricted Jokers** toggles ~12x faster (field names are resolved once per data table instead of once per row/field: ~220 ms -> ~17-19 ms).
- No features, tabs, actions or button IDs changed; 31 scripts; v0.5.30 crash/input fixes remain.

## Stability and input fixes (v0.5.30)

- **Menu/WeaponShop input restore:** opening/closing the Weapon Shop (F2) or native game screens no longer leaves the cursor visible with dead mouse-look/shooting. The mod restores the pre-shop input state, clears stale UI flags, reacquires gameplay input when no UI owns it, and watches native UI open→close transitions (including long sessions and world changes).
- **Crash hardening:** removed unsafe engine-wide object iteration and new-object notifications from shipped mods; More Enemies now scans only loaded actors/classes safely; periodic callbacks and hotkey/hook handlers are guarded; persisted Lua errors no longer reach UE4SS's fragile traceback path; pooled UMG widgets recover if a native screen or level transition invalidates them.
- **Lower idle load:** bound-only hotkey callbacks at startup, early-out mouse routing while closed, lighter idle ticks and conditional ammo-refill RPCs.

## UI readability (v0.5.29)

- The whole menu scales uniformly: layout is built on a 980×740 canvas and enlarged up to **1.35×** to fit your display (1323×999 at 2560×1440 and 1920×1080), so body text is about 17.5 px, section headers 20 px and tab labels 15 px. Smaller windows scale down automatically to stay on screen.
- Across all 14 tabs, long implementation notes were shortened to one-line captions; the header/footer are compact (no footer hint line), and PLAYERS action/team buttons are larger. Button IDs, actions, tabs and v0.5.28 behavior are unchanged.

## Co-op with friends

- Works **offline and online co-op** — you can host or join a friend's lobby and use the mod together (the same mod on each player's game is recommended).
- **Use it online only with friends, in your own or friends' lobbies** — not in random matchmade lobbies. The game can remove guests that use mod options in strangers' lobbies (the old drop-loop report ended with the kick *"The ban hammer has spoken!"*).
- The menu shows one small note in **SETTINGS → CLIENT-SIDE / CO-OP**: *"Use online only with friends in their lobby."* Nothing else is nagged.
- As a guest, God Mode still tops up your health locally and its Self Revive safety net revives you if the host lands a lethal hit; in your own hosted session it blocks damage as usual.
- **PLAYERS tab (v0.5.11+, expanded in v0.5.12–v0.5.14):** lists everyone in the session and lets you act on a selected friend. Player actions and team toggles go through your own `BP_PlayerState_C` Server RPCs, so the session host processes them and all players see the result — verified live as a guest (bring/launch, heal, revive, auto-revive, auto-heal, bonk, gold/souls/uranium/Joker pickups, gift pack, prop, player buffs including Freeze/Low Gravity/Speed/Voodoo/Shroom, Clear Buffs, Spawn Boss, Explosion FX). Presses are rate-limited so rapid clicking cannot flood the host. Auto Revive revives any downed friend within ~0.3 s while ON; Auto Heal tops damaged friends up every 2 s. **Gift 20 Each to All** is now a toggle: ON drops 20 Gold + 20 Souls + 20 Uranium at every friend immediately and repeats every 5 s while under the 300-pickup world cap. **Keep Frozen** (selected friend) and **Freeze All** are toggles that re-apply the 3 s freeze buff every 2.4 s while ON (OFF removes it). **Weapons & Spells Anywhere** (COMBAT, ON by default) removes the saloon restrictions so you can fire your gun and cast spells anywhere, including at spawn. Freeze/Low Gravity/Speed/Voodoo/Shroom use the game's own `UO_Buff_*` player buffs (`F_AddBuff_Server`); CLEAR BUFFS removes them (`F_RemoveBuff_Server`). **GIFT 20 EACH ALL** drops 20 Gold + 20 Souls + 20 Uranium pickups at every friend (60 per friend) and repeats every 5 s while its toggle is ON. **ATTACH TO PLAYER** puts you on top of the selected friend's head and follows them every frame; camera look and shooting keep working, and **DETACH** returns you to normal walking (verified live as a guest, including your friend seeing you on their head).

- **Enemies Ignore You + menu input fix (v0.5.28, COMBAT):** while ON, every live enemy in your local world gets `detectRadius`/`detectRadiusCached` = 0, its `attackTarget`/`attackTargetTypes` and subclass player-target fields cleared, its actor tick paused, and you are held invincible against their damage; newly spawned enemies are picked up automatically. OFF, RESET ALL, or leaving the world restores saved targets/types/radii, resumes enemy ticks and releases the invincibility (God Mode stays intact if ON). This also stops special Cryptic bosses whose timed attacks ignored standard target fields. Use it offline or as session host — in a friend's lobby enemy AI is host-simulated. **Freeze Enemies** remains the separate `CustomTimeDilation` pause. Closing the menu now always restores gameplay mouse-look (focus returned to the game viewport, cursor hidden, UI input released, with a short watchdog after close).
- **Runtime diagnostics, crash breadcrumbs & debug reports (v0.5.26):** `Diagnostics.lua` continuously samples FPS/frame time, per-module tick latency/errors, Lua memory and module states, writing `OutlawMenu\diagnostics-last.txt` every 10 seconds (5 s before v0.5.31) and recordings frame hitches (>=50 ms) with timing. If UE4SS leaves a new `crash_*.dmp`, the next startup records the last 40 lines of the previous snapshot as `CRASH: DIAG ...` in the logs (alongside the existing action journal), so crashes arrive with tick/FPS/error context. `SETTINGS → CAPTURE DEBUG REPORT (.ZIP)` now includes `diagnostics.txt` and `diagnostics-prev.txt`, and the doctor issue ZIP also copies the diagnostics snapshots. Nothing is uploaded automatically. Developer-only fast-iteration tools live in `tools/` (not shipped): a 75 ms DevTest command/ack/status bridge plus `tools/devctl.py` for launching to the saloon, returning to the saloon in ~1 s, and starting a mission from the title screen without stealing window focus or clicking screen coordinates.
- **Imported mod features (v0.5.25):** nine more Nexus mods are integrated in our own Lua structure into existing tabs — **Weapon Shop** (F2; PROGRESS → SERVICES; Nexus 43 by MörkBTW), **Basically Free Titles** (PROGRESS → SERVICES; Nexus 36 by Chivved), **Unrestricted Jokers** (JOKERS; Nexus 24 by EmoUsedHM01), **ADS FOV Boost** (AIM & ESP; Nexus 35 by NotOfficeChair), **Auto Grabber** (WORLD; Nexus 34 by GoldBl4d3), **More Enemies** (WORLD; Nexus 29 by Ettokun), **Speedometer HUD** (CHARACTER; Nexus 31 by Stormyblade), **Auto Bhop Dash** (MOVEMENT; Nexus 39 by dzhorismo) and **More Players (Host)** (SETTINGS; inspired by Nexus 63 by Ettokun). **Honest limits:** More Players is our Lua lobby cap option (4/6/8) only — it does not bundle Nexus 63's DLL/pak (its permissions forbid re-uploading) or its native 5+ mission-objective fixes/scaling; Auto Grabber is mission-only; ADS FOV Boost patches the equipped weapon's `weaponAimFocal`; More Enemies scales loaded event/horde blueprints at runtime and is host-side only; Speedometer is hidden in the lobby/mission-select screen. New modules save with **SAVE MOD SETTINGS**, reset with **RESET ALL MOD OPTIONS**, and **SETTINGS → CAPTURE DEBUG REPORT (.ZIP)** plus the doctor issue ZIP collect logs/state for support without uploading anything.
- **Imported mod features (v0.5.24):** four popular Far Far West mods are integrated into Outlaw Menu in our own structure:
  - **Magic Bullet** (AIM & ESP → `MAGIC BULLET`): silently redirects fired hitscan and projectile shots to the nearest enemy inside the Aim FOV circle; the camera/crosshair never snaps. Uses the same FOV slider as aim assist.
  - **No Friendly Fire** (COMBAT → `NO FRIENDLY FIRE`): host-side guard that blocks player-vs-player damage and restores any health drop briefly.
  - **Exploding Hat** (COMBAT → `EXPLODING HAT`): cycles OFF → SMALL BLAST → NUKE. Your Battlecry-thrown hat detonates when it lands or slows; SMALL is the game's 18-explosion ripple, NUKE spawns the radioactive-barrel nuke and throws the hat twice as far.
  - **Jetpack Deluxe** (MOVEMENT → `JETPACK DELUXE`): keeps jetpack momentum, gives 4-way WASD air control, raises cruise speed (default 1500, adjustable 500–3000) and keeps jetpack fuel infinite. The C++ original's Hover Pack bytecode extension/skin swap is intentionally not included.
  - Credits: Magic Bullet by **1Stalk**, No Friendly Fire (Lua Version) by **RRaccoonO**, Jetpack Deluxe by **BattleBradley**, Exploding Hats by **Hahagaming** (Nexus mods 82, 118, 120, 131).
- **Click-spam protection + installer/doctor (v0.5.23):** menu clicks faster than **0.20 s** are ignored, actions cannot re-enter while another action is still running, and menu redraws are coalesced onto the 33 ms tick instead of rebuilding synchronously inside every click callback — rapid clicking no longer crashes the game. The one-click installer was rewritten to fix the `Illegal characters in path` UAC error, handle special-character paths/Steam libraries/folder picker fallback, keep other UE4SS mods and `config.txt`, and log to `%TEMP%\OutlawMenu-Install.log`; `DIAGNOSE-OUTLAW-MENU.bat` checks an install and writes `OutlawMenu-Diagnostics.txt` to the Desktop. Launch remains **Insert / F8**.
- **Boot loaded notice + About version (v0.5.22):** when the game boots, a small bottom-left toast shows **OUTLAW MENU v0.5.22 LOADED** with *"Mod menu ready - press INSERT or F8 to open"* for **15 seconds**, then disappears; it is a passive (click-through) overlay so it never blocks the game or the menu. **ABOUT** now shows the current mod version (`Version 0.5.24`).
- **Saved mod profile + clear hotkeys (v0.5.21):** **SETTINGS → SAVE MOD SETTINGS** writes the current mod profile to `config.txt`: Combat toggles and movement/character values, Aim & ESP options, Self Revive, world weather/time/Rainbow Trail, Drop Loop settings/active state, PLAYERS team toggles (Auto Revive, Auto Heal, Freeze All, Gift 20 Each) and KEEP FROZEN player names, Noclip speed and the three mod hotkeys. Startup loads the profile and re-applies it when a game or friend lobby is ready (e.g. toggle God Mode, save, restart — it comes back ON; saved Freeze All / Gift toggle / KEEP FROZEN restore when the friend is present). **CLEAR ALL HOTKEYS** unbinds Noclip, Teleport-to-Look and Combat Noclip at once (Insert/F8 menu keys stay) and saves `none`; rebind any of them from SETTINGS afterwards. **RESET ALL MOD OPTIONS** resets every tab and saves the cleared profile, keeping your hotkeys. The menu is themed as a **mod menu** (MOD MENU header, mod-option wording, saved mod profile) rather than a cheat menu.

- **Stability & crash logging (v0.5.17):** every Outlaw Menu log line is written to `OutlawMenu/actions.log` (rotated to `actions-prev.log` each launch). On startup the mod checks the `ue4ss` folder for a newer `crash_*.dmp`; if one exists it logs `CRASH: previous session left a UE4SS crash dump ...` and copies the last 25 journal lines into `UE4SS.log`. Idle polling is lighter (menu refresh 500 ms, spell/ammo fast tick 33 ms, ESP/boost/drop-loop skip when off). **Gift 10 Each to All** now has a 5 s cooldown and refuses new drops when 300+ pickup actors are already in the world (runaway pickup spawning from repeated gift clicks was the likely crash trigger). **Level-change fix (v0.5.18):** when the host starts a mission (or the local controller/world changes), the menu now closes itself, detaches/removes the old UMG host widget from the persistent PlayerController, and releases cursor input — no stuck/duplicated menu overlay. **v0.5.20 crash reduction:** Mission Item Drop Loop now has a **300-pickup world safety cap** (auto-stops with a log when reached; refuses to restart while at/over the cap), and Self Revive pauses when the same ghost stays down after 3 attempts or after 5 revives in 3 s, after a crash following 810 DropLoop pickups stacked on ~500 existing pickups plus a rapid self-revive loop.

## Screenshots

![ESP overlay in a mission](docs/site-img/mission-esp.webp)

More screenshots: [website gallery](https://jlaiii.github.io/far-far-west-outlaw-menu/#showcase) · [`screenshots/`](screenshots) · [`docs/screenshots/`](docs/screenshots).

## Docs

- **[docs/REFERENCE.md](docs/REFERENCE.md)** — full feature details (including the PLAYERS tab and its Server RPCs), how each feature works, limitations, troubleshooting and save safety.
- **[docs/TESTING.md](docs/TESTING.md)** — dev install, driving the game with `tools/DevTest.lua`, reading logs, cleanup.
- **[docs/DEVELOPING.md](docs/DEVELOPING.md)** — architecture, module contract, adding a feature.
- **[AGENTS.md](AGENTS.md)** — entry point for AI coding agents working on this repo.
- **[CHANGELOG.md](CHANGELOG.md)** · **[TEST-EVIDENCE.md](TEST-EVIDENCE.md)** — what changed and what was verified live.

Source code lives in [`OutlawMenu/`](OutlawMenu). Bug reports, forks and pull requests are welcome.

## Credits and license

- **Outlaw Menu** — MIT © 2026 jlaiii. See [LICENSE](LICENSE).
- **Made with AI** — code, docs, tests and the site were built with DeepSeek (DeepSeek Harness, V4.1-Flash) + the OMP coding agent.
- **Third-party** — UE4SS (MIT), FFWTools (MIT), FFWTrainer (MIT), anro772/ue4ss-far-far-west, halu103/farfarwest-frostburn-modkit (MIT), and the Nexus 145/149/150/151 feature ideas; imported-mod credits: Magic Bullet (1Stalk, Nexus 82), No Friendly Fire (RRaccoonO, Nexus 118), Jetpack Deluxe (BattleBradley, Nexus 120), Exploding Hats (Hahagaming, Nexus 131). Full notices: [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md), [`licenses/`](licenses/).

Not affiliated with Evil Raptor, Fireshine Games, Nexus Mods or DeepSeek. Play offline or with friends — be fair to other players.
