# AGENTS.md — Outlaw Menu (Far Far West)

Outlaw Menu is an in-game 14-tab mod menu for **Far Far West 0.4.0.2**
(Steam build 27610343, Unreal Engine 5.8.4). It is a **UE4SS Lua mod**:
plain Lua scripts in `OutlawMenu/Scripts/` (no build step, MIT licensed).

This file is the entry point for AI coding agents (and humans) who want to
debug, extend or fork the mod. Read it first, then the docs it links to.

## Where things are

| Path | What it is |
| --- | --- |
| `OutlawMenu/Scripts/main.lua` | Entry point: menu shell, 14 tabs (draw commands), click routing, actions, hotkeys, runtime loops, startup. |
| `OutlawMenu/Scripts/DropLoop.lua` | Mission Item Drop Loop (v0.5.7). Good template for a mission-only module. |
| `OutlawMenu/Scripts/Players.lua` | PLAYERS tab (v0.5.11, expanded v0.5.12–v0.5.14): co-op session player list (names via `PlayerState:GetPlayerName`, health, distance) + player-targeted Server RPC actions (teleport to/bring/heal/revive/freeze/low gravity/speed/voodoo/shroom/clear buffs/launch/spin/bonk/big bonk/drop gold-souls-uranium/Joker/prop/gift pack/spawn boss/explosion FX) + ATTACH TO PLAYER / DETACH (local pawn follows the selected friend's head per frame with Flying mode + collision off, look/shoot kept, movement restored on detach) and team toggles (AUTO REVIVE, AUTO HEAL, Revive All, Heal All, Bring All, Freeze All, Gift 10 Each to All — 10 gold+souls+uranium pickups per friend, batched 8/type in the 300 ms tick (finishes in 2 ticks), Clear Buffs All). Rate-limited; rejects (0,0,*) target positions. |
| `OutlawMenu/Scripts/Cheats.lua` | COMBAT toggles/actions, movement/character values, fast re-apply tick, reset-all. |
| `OutlawMenu/Scripts/Noclip.lua` | Free-camera Noclip and Combat Noclip (frame-synced camera-look flight). |
| `OutlawMenu/Scripts/Aimbot.lua` | Aim assist, All Crits, Ricochet Auto-Aim, Bow Homing probe, ESP. |
| `OutlawMenu/Scripts/World.lua` | Time of day / weather / atmosphere snapshot, 14-prop spawner, Rainbow Trail, Giant Heads. |
| `OutlawMenu/Scripts/Teleport.lua` | Teleport to Look (line trace + safe landing), objective/boss teleport. |
| `OutlawMenu/Scripts/PlayerProgress.lua` | Resource rows, hero/weapon/magic levels. |
| `OutlawMenu/Scripts/Jokers.lua`, `JokerData.lua` | 153-Joker catalog and spawner. |
| `OutlawMenu/Scripts/Economy.lua`, `Hud.lua` | Gold/Souls inventory rows, game save call, HUD refresh. |
| `OutlawMenu/Scripts/CheatMenu.lua` | Re-implementations of the game's built-in cheat-menu features (mission controls etc.). |
| `OutlawMenu/Scripts/SelfRevive.lua` | Self Revive (COMBAT toggle, automatic since v0.5.8): ghost/lethal detection, `F_Revive_Server` revive RPC, health/shield restore, 3 s protection, 0.5 s revive cooldown. No prompt window, no Y/N keys, no time freeze. |
| `OutlawMenu/Scripts/CanvasView.lua`, `MousePanel.lua`, `Util.lua` | UMG canvas renderer (v0.5.18 always removes valid host on hide/abandon across level changes), mouse hit-testing, reflection helpers (`U.valid`, `U.field`, `U.text`, `U.log`, `U.setJournal` for `actions.log`). |
| `tools/DevTest.lua` | Development-only command-file test helper and probe console. **Never ship it in a release archive.** |
| `docs/DEVELOPING.md` | Architecture, module contract, step-by-step "add a feature", conventions and pitfalls. |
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
