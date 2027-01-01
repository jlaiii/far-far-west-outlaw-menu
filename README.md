# Outlaw Menu

An in-game **14-tab mod menu** for **Far Far West 0.4.0.2** — resources, progress, Jokers, combat options, aim & ESP, movement, world, missions, a co-op player list with player actions, props, teleport and settings in one clean window. Free, open source, MIT.

![Outlaw Menu](docs/site-img/tab-resources.webp)

**Website:** [jlaiii.github.io/far-far-west-outlaw-menu](https://jlaiii.github.io/far-far-west-outlaw-menu/) · **Download:** [GitHub Releases](https://github.com/jlaiii/far-far-west-outlaw-menu/releases) · [Nexus Mods](https://www.nexusmods.com/farfarwest/mods/153)

- **Version:** 0.5.23 (GitHub Release + source on GitHub; Nexus Mods page 153)
- **Game:** Far Far West 0.4.0.2 — CL 5353, Steam build 27610343 (UE 5.8.4)
- **Type:** UE4SS Lua mod (loader: UE4SS v3.0.1-1183 with the 0.4.0.2 signatures)
- **Made with AI:** fully built with **DeepSeek** (DeepSeek Harness, DeepSeek V4.1-Flash) and the **OMP** coding agent — a test and fun project.

## Features

| Tab | What it does |
| --- | --- |
| **RESOURCES** | Gold / Souls presets (10K → 999M); Blueprints, Quest Tokens, XP Tickets, Fishcoins, Jingle Bells. |
| **PROGRESS** | Hero / weapon / magic levels, Stat Points, Save Unlocks, Stats Cap +60. |
| **JOKERS** | 153-Joker catalog with browser and spawner (direct or ground pickup). |
| **COMBAT** | **Weapons & Spells Anywhere** (ON by default — use your gun and spells in the saloon and anywhere), God Mode, Infinite Dash, No Reload, Infinite Ammo, No Recoil, Rapid Fire, No Spell Cooldown, Freeze Enemies, automatic Self Revive; Kill All, Heal, Refill Ammo, Reset Spell Cooldowns. |
| **AIM & ESP** | Aim assist, All Crits, Ricochet Auto-Aim, target filters, passive ESP overlay. |
| **MOVEMENT** | Free-camera Noclip, Combat Noclip 3D flight, speed presets, Run Speed, Jump Height x0.5–x30, Low Gravity, Slow Motion. |
| **CHARACTER** | Third Person & distance, FOV, Damage multiplier, Player Size, Giant Heads, Rainbow Trail. |
| **WORLD** | Time of day, weather, Restore Sky, Reveal Map, Storm Event, 14-prop spawner. |
| **MISSION** | Finish Objective, Call Extraction, Spawn Boss/Modifier, End Mission, Uranium, Disturbance, Return to Saloon, and the **Mission Item Drop Loop** (Gold / Souls / Uranium pickups). |
| **PLAYERS** | Co-op session list (names, health, distance). Select a friend: Teleport to Player, Bring to Me, Heal to Full, Revive, **Keep Frozen (ON/OFF toggle, re-freezes every 2.4 s)**, Clear Buffs, Low Gravity, Speed Boost, Voodoo Curse, Shroom Trip, Drop Gold / Souls / Uranium, Drop Selected Joker, Gift Pack (gold+souls+uranium+Joker), Spawn Prop, Launch Up, Spin 180, Bonk -10, Big Bonk -50, Spawn Boss on them (mission), Explosion FX. Team controls: **Auto Revive**, **Auto Heal**, Revive All, Heal All, Bring All to Me, **Freeze All (ON/OFF toggle keeps all friends frozen)**, **Gift 20 Each to All (ON/OFF toggle, auto-repeats every 5 s)**, Clear Buffs All. **Attach to Player** stands you on the selected friend's head and follows them (look around and shoot while attached; **Detach** to stop). |
| **PROPS** | 14-prop spawner with quick spawn and Clear. |
| **TELEPORT** | Teleport to look (default J, rebindable), objective, and boss with safe landing. |
| **SETTINGS** | **SAVE MOD SETTINGS / saved mod profile** (toggles, values, aim/world/drop/team settings and hotkeys in `config.txt`, loaded on restart and re-applied when joining games), **CLEAR ALL HOTKEYS** (unbinds Noclip, Teleport-to-Look and Combat Noclip; Insert/F8 stay), rebind Noclip / Combat Noclip / Teleport keys, Reset All Mod Options. |
| **ABOUT** | Current mod version (`Version 0.5.23`), links to GitHub and the website, author **jlaiii**, AI-made note, disclaimer. |

## Install

1. Download an archive from [GitHub Releases](https://github.com/jlaiii/far-far-west-outlaw-menu/releases) (or [Nexus Mods](https://www.nexusmods.com/farfarwest/mods/153) — on Nexus choose **Manual Download**, not Vortex, because Vortex cannot run the installer).
   - **WithUE4SS (Recommended)** if you haven't installed UE4SS yourself; **ModOnly** only if UE4SS is already installed in the game folder.
2. **Extract the whole ZIP first** (right-click → Extract All), open the extracted folder, and double-click **`INSTALL-OUTLAW-MENU.bat`**. Approve the Windows administrator prompt (UAC); the installer automatically finds Far Far West, closes it if needed, backs up existing files, keeps your settings and other UE4SS mods, verifies the install and logs to `%TEMP%\OutlawMenu-Install.log`.
3. Launch the game. Wait for the bottom-left notice **`OUTLAW MENU v0.5.23 LOADED`**, then press **Insert** or **F8**.

**Not seeing the menu?** Double-click **`DIAGNOSE-OUTLAW-MENU.bat`** in the extracted folder. It runs read-only checks, writes `OutlawMenu-Diagnostics.txt` to your Desktop, and tells you whether to run the installer again. v0.5.23 fixes the old installer's `Illegal characters in path` error during administrator elevation and supports spaces, `&`, apostrophes, brackets and other special characters in folder paths. If the installer reports **UE4SS is not installed**, you downloaded the ModOnly archive — use WithUE4SS instead. If Windows antivirus quarantined `dwmapi.dll` or `ue4ss\UE4SS.dll`, allow/restore them (or add the game's Win64 folder as an exclusion) and run the installer again.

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

## Co-op with friends

- Works **offline and online co-op** — you can host or join a friend's lobby and use the mod together (the same mod on each player's game is recommended).
- **Use it online only with friends, in your own or friends' lobbies** — not in random matchmade lobbies. The game can remove guests that use mod options in strangers' lobbies (the old drop-loop report ended with the kick *"The ban hammer has spoken!"*).
- The menu shows one small note in **SETTINGS → CLIENT-SIDE / CO-OP**: *"In online games, use it only with friends in their lobby."* Nothing else is nagged.
- As a guest, God Mode still tops up your health locally and its Self Revive safety net revives you if the host lands a lethal hit; in your own hosted session it blocks damage as usual.
- **PLAYERS tab (v0.5.11+, expanded in v0.5.12–v0.5.14):** lists everyone in the session and lets you act on a selected friend. Player actions and team toggles go through your own `BP_PlayerState_C` Server RPCs, so the session host processes them and all players see the result — verified live as a guest (bring/launch, heal, revive, auto-revive, auto-heal, bonk, gold/souls/uranium/Joker pickups, gift pack, prop, player buffs including Freeze/Low Gravity/Speed/Voodoo/Shroom, Clear Buffs, Spawn Boss, Explosion FX). Presses are rate-limited so rapid clicking cannot flood the host. Auto Revive revives any downed friend within ~0.3 s while ON; Auto Heal tops damaged friends up every 2 s. **Gift 20 Each to All** is now a toggle: ON drops 20 Gold + 20 Souls + 20 Uranium at every friend immediately and repeats every 5 s while under the 300-pickup world cap. **Keep Frozen** (selected friend) and **Freeze All** are toggles that re-apply the 3 s freeze buff every 2.4 s while ON (OFF removes it). **Weapons & Spells Anywhere** (COMBAT, ON by default) removes the saloon restrictions so you can fire your gun and cast spells anywhere, including at spawn. Freeze/Low Gravity/Speed/Voodoo/Shroom use the game's own `UO_Buff_*` player buffs (`F_AddBuff_Server`); CLEAR BUFFS removes them (`F_RemoveBuff_Server`). **GIFT 20 EACH ALL** drops 20 Gold + 20 Souls + 20 Uranium pickups at every friend (60 per friend) and repeats every 5 s while its toggle is ON. **ATTACH TO PLAYER** puts you on top of the selected friend's head and follows them every frame; camera look and shooting keep working, and **DETACH** returns you to normal walking (verified live as a guest, including your friend seeing you on their head).

 - **Click-spam protection + installer/doctor (v0.5.23):** menu clicks faster than **0.20 s** are ignored, actions cannot re-enter while another action is still running, and menu redraws are coalesced onto the 33 ms tick instead of rebuilding synchronously inside every click callback — rapid clicking no longer crashes the game. The one-click installer was rewritten to fix the `Illegal characters in path` UAC error, handle special-character paths/Steam libraries/folder picker fallback, keep other UE4SS mods and `config.txt`, and log to `%TEMP%\OutlawMenu-Install.log`; `DIAGNOSE-OUTLAW-MENU.bat` checks an install and writes `OutlawMenu-Diagnostics.txt` to the Desktop. Launch remains **Insert / F8**.
- **Boot loaded notice + About version (v0.5.22):** when the game boots, a small bottom-left toast shows **OUTLAW MENU v0.5.22 LOADED** with *"Mod menu ready - press INSERT or F8 to open"* for **15 seconds**, then disappears; it is a passive (click-through) overlay so it never blocks the game or the menu. **ABOUT** now shows the current mod version (`Version 0.5.23`).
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
- **Third-party** — UE4SS (MIT), FFWTools (MIT), FFWTrainer (MIT), anro772/ue4ss-far-far-west, halu103/farfarwest-frostburn-modkit (MIT), and the Nexus 145/149/150/151 feature ideas. Full notices: [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md), [`licenses/`](licenses/).

Not affiliated with Evil Raptor, Fireshine Games, Nexus Mods or DeepSeek. Play offline or with friends — be fair to other players.
