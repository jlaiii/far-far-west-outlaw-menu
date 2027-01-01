# Developing Outlaw Menu

Outlaw Menu is a **UE4SS Lua mod** for **Far Far West 0.4.0.2** (Steam build
27610343, Unreal Engine 5.8.4). Everything is plain Lua 5.4 loaded from
`ue4ss/Mods/OutlawMenu/Scripts/`; there is no compilation step. You edit a
`.lua` file in an installed copy, restart the game, and you are testing.

This guide covers how the code is put together and how to add a feature.
For installing a dev copy and driving the game from a script, see
[TESTING.md](TESTING.md). For what every feature does from the user's side,
see the top-level [README](../README.md).

## 1. How the mod loads

`ue4ss/Mods/OutlawMenu/Scripts/main.lua` is the only entry point UE4SS
starts. `start()` (in `main.lua`) runs `loadModule(name)`, which reads
`Scripts/<name>.lua` with `loadfile` and runs it once; the returned table is
cached.

Required core modules (a failure here stops the mod):

| Module | Role |
| --- | --- |
| `Util.lua` | Reflected-object helpers exposed as `_G.OutlawMenuUtil` (`U`): `valid`, `field`, `text`, `log`, `formatNumber`, ... |
| `Economy.lua` | Finds the player's inventory rows, reads/writes Gold and Souls, calls the game save. |
| `Noclip.lua` | Free-camera Noclip and Combat Noclip. |
| `Hud.lua` | Refreshes the HUD widgets after resource edits. |
| `CanvasView.lua`, `MousePanel.lua` | The UMG canvas renderer and hit-testing layer the menu is drawn with. |

Optional feature modules are loaded through `loadOptional(name)` (a `pcall`
around `loadModule`; failure is logged and stored in `S.moduleLoadErrors`,
the module is `nil`):

`Cheats`, `PlayerProgress`, `Jokers`, `Aimbot`, `World`, `Teleport`,
`CheatMenu`, `SelfRevive`, `DropLoop`, `Players`

Each is assigned to `S.<Name>` so the rest of `main.lua` and DevTest can reach
it. Every tab that uses an optional module calls `stateWithReason(module,
label, fallback)`; when the module is `nil` the tab shows the fallback
message ("... is not available right now.") instead of erroring. Keep it
that way: a broken optional module must never take down the core menu.

`main.lua` also looks for `Scripts/DevTest.lua`; if present (development
only) it is loaded and called with `S` and auto-opens the menu once the
player pawn exists. `tools/DevTest.lua` in this repo is that helper.
**Never include it in a release archive.**

At the end `start()` logs
`Outlaw Menu v<version> loaded: 14 tabs, mod options, self revive, progress,
jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.`

## 2. UI pipeline

The menu is not a UMG asset from the game; it is a canvas the mod draws on
top of the game and hit-tests itself.

1. **Model.** `buildModel()` in `main.lua` gathers `state()` tables from the
   modules (wrapped with `stateWithReason`) plus menu state (`S.activeTab`,
   `S.values` Gold/Souls, `S.message`) into one plain table `m`.
2. **Layout.** `layout(m, vp)` builds the scene:
   - the shell (panel, title `OUTLAW MENU`, `FAR FAR WEST 0.4.0.2` game build
     label, 14 tab buttons in `TAB_ORDER`, status/message line), then
   - a block per `activeTab` (`resources`, `progress`, `jokers`, `combat`,
     `aimbot`, `movement`, `character`, `world`, `mission`, `players`, `props`,
     `teleport`, `settings`, `about`).
   Inside `layout` you have the helpers `panel(x, y, w, h, color)`,
   `bar(...)`, `text(value, x, y, width, size, color, extra)` and
   `button(id, caption, x, y, w, h, action, value, selected, enabled,
   background, textColor, fontSize)`. `std(...)` is a standard button with
   dimmed disabled styling. Colors are `#RRGGBB` strings.
   Menu size: 980x740 centered, clamped to viewport-30 with a 760x560 floor;
   coordinates inside `layout` are relative to the menu (the scene margins
   are added for hit-testing).
3. **Render.** `CanvasView` turns `scene.commands` into canvas widget updates
   and keeps the host widget alive; `updateVisible` (250 ms loop) calls
   `renderMenu()` while `S.visible` is true.
4. **Clicks.** Every `button`/`std` call registers a hit box in
   `scene.hits` with `action` and `value` (when `action` is omitted the
   button's `id` is used as the action). Slate does not deliver clicks to
   this overlay on UE 5.8, so the mod binds `Key.LEFT_MOUSE_BUTTON` with
   `RegisterKeyBind`, reads the cursor position with
   `WidgetLayoutLibrary:GetMousePositionOnViewport`, and finds the topmost hit
   box. The action then goes through `scheduleAction(action, value)` ->
   `ExecuteInGameThread` -> `handleAction(action, value)` and the menu
   re-renders.
5. **Actions.** `handleAction(action, value)` in `main.lua` is one big
   dispatcher. Most cases are one line through
   `moduleCall(module, label, functionName, ...)`, which:
   - returns `false, "<label> module unavailable."` when the module is `nil`;
   - calls the module function inside `pcall`;
   - treats a first return of `false` as failure (second value = message);
   - otherwise returns `true, message` and stores it in `S.message`
     (`setResult(ok, message)` shows it in the status line, red when false).

Always keep button ids unique and stable inside a scene; DevTest and the
documentation refer to actions by name.

## 3. Runtime loops, hotkeys, config

`start()` registers a set of `LoopInGameThreadWithDelay(ms, fn)` loops. Each
callback checks `S.enabled`, calls the module function inside `pcall` and
reports failures through `reportError(key, err)` (throttled to one log line
per key per 5 s, prefixed `[OutlawMenu] ERROR [key]`). Feature loops keep
running while the menu is closed.

| Interval | What it drives |
| --- | --- |
| 500 ms | `updateVisible` (open/close the renderer as `S.visible` changes, render while visible; discards a stale host on world/controller change) |
| 50 ms | `Noclip.updateBoost` (R speed boost while held), `SelfRevive.tick` (automatic revive since v0.5.8; no prompt overlay), `Aimbot.tick(menuVisible)`, `DropLoop.tick` |
| 33 ms | `Cheats.fastTick` (values the game resets every frame: FOV, slow-motion dilation, No Spell Cooldown spam, Infinite Ammo pin) and the Combat Noclip fallback when the frame loop is unavailable |
| per frame | `LoopInGameThreadAfterFrames(1, updateCombatNoclip)` - Combat Noclip flight moves the character once per rendered frame with `GetWorldDeltaSeconds` |
| 150 ms | `World.tick`, `Cheats.tick` (slower re-apply/refill checks) |
| 100 ms | ESP overlay (`updateEspOverlay`) |
| 300 ms | `Players.tick` (verifies revive requests; runs AUTO REVIVE / AUTO HEAL team toggles; no-op when both OFF and nothing pending) |

A new periodic feature usually takes a 50 ms or 100 ms loop like DropLoop. If
it must react every frame, prefer `LoopInGameThreadAfterFrames(1, fn)` with a
16 ms fallback (see `updateCombatNoclip` in `main.lua`).

**Hotkeys.** `RegisterKeyBind` is used for Insert/F8 (menu), N (Noclip), H
(Combat Noclip) and J (Teleport). The last three are rebindable in
key-capture mode - all three on the SETTINGS tab (Teleport also on the
TELEPORT tab) - and stored in `config.txt` next to the mod folder
(`noclipKey`, `teleportKey`, `combatKey`, `noclipSpeed`). **CLEAR ALL
HOTKEYS** sets all three to `none` and saves; the key handler checks for nil
so an unbound key does nothing until rebound. Keyboard and mouse routing
only work while the game window is focused. Movement keys for flight are
fixed (W/S follow look, A/D strafe, Space/Left Ctrl up/down, R boost).

**Saved mod profile (v0.5.21).** `writeConfig()` (also called by the old
`writeNoclipConfig` path) writes `profileVersion=1` and flattened
`module.key=value` entries from each optional module's `exportSettings()`:
`cheats` (all toggles + Values), `aim` (all settings), `selfRevive`,
`world` (weather/time/Rainbow Trail), `drop` (interval/amount/items/active),
`players` (Auto Revive/Heal, Freeze All, Gift 20 Each, KEEP FROZEN names).
Strings are percent-encoded; player names are stored as
`players.freezeHoldNames.N`. At startup `readConfigFile()` parses the file
and `applySavedProfile()` calls each module's `importSettings(section)`.
Import must be safe before a pawn/world exists: Cheats sets state and lets
tick re-apply; SelfRevive/Aimbot hooks/DropLoop/World Rainbow/PLAYERS team
toggles keep pending flags and retry in their ticks (restored team toggles
apply when the matching friends appear; saved Drop Loop ON starts on the
next ready mission under the 300-pickup cap). Save/load keys are in
`main.lua` (`writeConfig`, `saveModSettings`, `clearAllKeybinds`,
`applySavedProfile`); new stateful modules added to the profile need
`exportSettings`/`importSettings`.

**Reset.** `handleAction('resetCheats', ...)` calls `Cheats.resetAll`,
`World.resetAll`, `CheatMenu.resetAll`, `SelfRevive.resetAll`,
`DropLoop.resetAll`, `Players.resetAll` and `Aimbot.reset`, then
`writeConfig()` so the cleared profile is saved while hotkeys/Noclip speed
stay. A new stateful module must add its own `resetAll()`/`reset()` and be
called from there so RESET ALL MOD OPTIONS restores defaults.

## 4. Module contract

Every feature module follows the same shape (see `DropLoop.lua`, 466 lines,
the reference implementation):

```lua
local UEHelpers = require('UEHelpers')
local U = _G.OutlawMenuUtil
assert(U, 'OutlawMenuUtil was not initialized')
local M = {}

local function log(message) U.log('[MyFeature] ' .. tostring(message)) end

-- private state, constants, helpers (clamp, context resolution, ...)

function M.state()
    -- plain table with at least: available = true
    -- plus everything the UI needs (current values, active flags, counts,
    -- and a human-readable `reason` when an action is currently not possible)
end

function M.toggle()   return true, 'MyFeature: ON.' end          -- or false, reason
function M.adjust(key, delta) return true, '...' end
function M.tick() end             -- optional periodic update (loop in main.lua)
function M.resetAll() return true, 'MyFeature reset.' end

return M
```

Rules of thumb:

- **Mutators return `true, message` or `false, message`.** The message is
  shown verbatim in the menu status line. Use `false` for "cannot do that
  right now" (wrong context, missing item, class not loaded) with a reason a
  player can act on.
- **`state()` is read every render** (several times per second while the menu
  is open), so keep it cheap and side-effect free. Cache class lookups.
- **Logging:** `U.log(...)` prints `[OutlawMenu] <message>` to `UE4SS.log`.
  Prefix module messages with `[ModuleName]`.
- **Game context:** resolve the local controller with
  `UEHelpers.GetPlayerController()` (DropLoop also falls back to
  `FindFirstOf('BP_PlayerController_C')`), then `U.field(controller, 'Pawn')`
  / `'PlayerState'`. Wrap reflection calls in `pcall` when unsure and check
  with `U.valid(obj)` (UE4SS uses `TrivialObject:` / `nil` placeholders for
  invalid objects).
- **Saloon vs mission:** the local pawn is `BP_Player_Lobby_C` in the saloon
  and `BP_Player_C` in a mission (DropLoop checks
  `name:find('BP_Player_C') and not name:find('BP_Player_Lobby_C')`). Some
  actions are saloon-only (permanent progress/resource writes), some are
  mission-only (Jokers, DropLoop, mission controls). Show the gate reason in
  `state().reason` and keep the button disabled or the action returning
  `false, reason`.
- **`FindAllOf(shortClass)`** returns class-default objects too (names start
  with `Default__`); filter them out. Collected pickup actors stay in the
  world list parked at (0,0,0).
- **Do not hold game objects forever.** Re-resolve actors/classes when
  needed; store addresses/names only for short-lived tracking (DropLoop
  tracks spawned actors for at most 3 s).

## 5. Step by step: adding a feature

Example: add a small "MyFeature" panel on an existing tab.

1. **Create `OutlawMenu/Scripts/MyFeature.lua`** returning `M` as above.
   Copy the header style of `DropLoop.lua` and replace the pickup logic with
   yours.
2. **Load it in `main.lua`:** next to `local DropLoop = loadOptional('DropLoop')`
   add `local MyFeature = loadOptional('MyFeature')`; next to
   `S.DropLoop = DropLoop` add `S.MyFeature = MyFeature`.
3. **Model:** in `buildModel()` add
   `local myFeature, myFeatureReason = stateWithReason(S.MyFeature, 'My feature', 'My feature is not available right now.')`
   and include `myFeature = myFeature, myFeatureReason = myFeatureReason` in
   the returned model table.
4. **UI:** in `layout()`, inside the `activeTab == '...'` block of your tab
   (for example the MISSION block that draws `MISSION ITEM DROP LOOP`), draw
   with `panel`, `text`, `std`/`button`:

   ```lua
   local feat = m.myFeature
   local avail = feat ~= nil and feat.available ~= false
   panel(cx, y, cw, 120)
   text('MY FEATURE', cx + 14, y + 6, 280, 15, '#E2B969')
   text(avail and tostring(feat.status or '') or tostring(m.myFeatureReason), cx + 290, y + 10, cw - 304, 12, avail and '#BCB1A3' or '#F28B82')
   std('my-feature-toggle', (feat and feat.active) and 'MY FEATURE: ON' or 'MY FEATURE: OFF',
       cx + 14, y + 40, 220, 34, 'myFeatureToggle', nil, avail, feat and feat.active, 12)
   ```

   Every button needs a unique `id`; `action` is the handler name in
   `handleAction`; `value` is passed to it.
5. **Action:** in `handleAction()` add:

   ```lua
   if action == 'myFeatureToggle' then
       local ok, message = moduleCall(S.MyFeature, 'My feature', 'toggle')
       setResult(ok, message)
       return
   end
   ```

6. **Loop** (only if the module has `tick`): next to the `drop-loop` loop at
   the end of `start()` add

   ```lua
   LoopInGameThreadWithDelay(50, function()
       if not S.enabled then return end
       local feat = S.MyFeature
       if feat == nil or type(feat.tick) ~= 'function' then return end
       local ok, err = pcall(feat.tick)
       if not ok then reportError('my-feature', err) end
   end)
   ```

7. **Reset:** in `handleAction`'s `resetCheats` branch add

   ```lua
   if S.MyFeature ~= nil and type(S.MyFeature.resetAll) == 'function' then pcall(S.MyFeature.resetAll) end
   ```

8. **DevTest hook (optional but recommended):** add small commands to
   `tools/DevTest.lua`'s `runCommand` chain. To exercise the real action path
   (the same code a click runs), call `runAfterAction(label, action, value)` -
   for example `runAfterAction('myfeaturetoggle', 'myFeatureToggle', nil)`
   which logs `DevTest myfeaturetoggle ok=true message=...`. A state dump
   command reads `S.MyFeature.state()` and logs its fields (see the
   `dropstate`, `droponce` and `dropadjust` branches at the end of
   `runCommand`). While probing unknown game objects, the generic commands
   (`instinfo:`, `classinfo:`, `findclass:`, `cdoinfo:`, `callfn:`,
   `setprop:`, `fnparams:`) need no new code.
9. **Test live** (see [TESTING.md](TESTING.md)), then update `README.md`
   (feature table), `docs/REFERENCE.md` (feature details + "How each feature
   works"), `CHANGELOG.md`, `TEST-EVIDENCE.md`, and bump `local VERSION` in
   `main.lua`.

## 6. Conventions and pitfalls learned on this build

- **Blueprint script hooks do not fire** under the tested 0.4.0.2 signature
  set. The mod does not hook Blueprint functions to drive gameplay; it polls
  state in loops and performs RPC/function calls directly on reflected
  objects. Do not design a feature around `RegisterHook` on a BP function.
- **Server RPCs work in co-op as host or guest (v0.5.10).** Examples:
  `BP_PlayerState_C:F_SpawnActor_Server(class, transform, pawn, 0)`,
  `BP_PlayerGhost_C:F_Revive_Server(...)`, `BP_GameState_C:F_AddUranium(10)`,
  `BP_PlayerState_C:F_GoToLobby_Server()`. Offline the local player is
  authority; in co-op the session host processes the RPC, so a guest's call
  reaches the host — co-op with friends is supported as host **and** guest,
  so do not hard-block guests. Keep the friends-only rule as one small note
  (SETTINGS -> CLIENT-SIDE / CO-OP and ABOUT), not per-tab warnings: use
  online only with friends in your own/friends' lobbies (a v0.5.7 guest was
  removed by the game in a matchmade lobby: game log `kick_received: ... The
  ban hammer has spoken!`). Self Revive stays client-side and automatic;
  God Mode works as a guest via local health top-ups plus the Self Revive
  safety net (`SelfRevive.tick` also runs while God Mode is ON, checked
  `cheaply with Cheats.isGodModeOn`). `DropLoop.state()` still reports
  `isHost` and `friendsOnly` for diagnostics only — no feature blocks on it.
  Built-in mission controls and Joker spawn are not gated either.
- **Players tab RPCs (live-verified as a guest, v0.5.11).** All target-player
  effects use Server RPCs on your **own** PlayerState with the target passed
  as an argument, so the host processes them and everyone sees the result:
  `F_SetActorLocRot_Server(TargetPawn, loc, rot)` moves another player (bring,
  launch); `F_HealPlayer_Server(TargetPS, amount, ownPS, true)` heals another
  player; `F_RevivePlayer(Ghost)` is itself a Server RPC — call it only on
  your own PlayerState with the downed ghost;   `F_DamageActor_Server(TargetPawn,
  dmg, ownPawn, BP_DamageType_Melee_C, 0, sourceLoc)` is the "BONK" prank;
  `F_SpawnActor_Server` / `F_SpawnJoker_Server` spawn pickups/props at the
  target; `F_AddBuff_Server(TargetPawn, ownPawn, UO_Buff_*_C)` / `F_RemoveBuff_Server`
  apply/clear player buffs (PlayerFrozen 3 s, LowGravityField 3.5 s,
  Speed_VeryFast_Lasting 1 s, Voodoo 10 s, Shroom 1 s — all
  `canBeAppliedToPlayer=true`; replicated in `BP_Manager_Buffs_C.BuffList`);
  `F_SetActorRot_Server(TargetPawn, rot)` spins; `F_Activate_Location_Server`
  with `Target=BP_BossSpawner_C` spawns the boss at the target;
  `F_Explosion_Server(FName('explosionIce2_BreakFreeze_Large'), loc, ownPawn)`
  plays explosion FX. Calling a Server RPC on another player's
  PlayerState/pawn is dropped by the engine (`No owning connection for actor
  ...`). Rate-limit everything: spamming remote `F_SetActorLocRot_Server`
  (6 launches in 3 s) crashed the game in the 2026-12-29 live test; also
  reject `(0, 0, *)` pawn locations (`locationOf` guard) so a loading/stale
  pawn is never sent to the map origin. Removed after live tests:
  `F_AddImpulse_Server` (no pawn movement), 9999-damage "knockout"
  (per-hit damage cap ~25), and LAUNCH ALL (origin bug). Ghost linking on a
  guest uses the pawn's `localPlayerState`/`PlayerState` field
  (`BP_PlayerGhost_C.PlayerState` is populated once downed).
- **Some values are reset by the game every frame.** The camera eases
  `CineCamera.FieldOfView` back toward 110, and time dilation / No Spell
  Cooldown / Infinite Ammo need constant re-application: that is what
  `Cheats.fastTick` (16 ms) does. Save the original value before changing it
  and restore it on off/reset (`Rapid Fire` saves and restores `fireRate`).
- **Combat Noclip** is driven per rendered frame; keep the frame loop
  (`LoopInGameThreadAfterFrames(1, ...)`) and the 16 ms fallback intact.
- **Spawned pickup actors pop away.** Newly spawned pickups jump/roll
  100-300 cm and the auto-pickup magnet reaches about 185 cm, so DropLoop
  tracks what it spawned and pulls strays back (`K2_SetActorLocation`)
  within 3 s. If you spawn pickups/props, verify where they actually end up.
- **Transient benign log lines** exist (for example `[Aimbot] class
  discovery failed: nil` once while ESP is enabled during mission travel);
  check whether an error is new before chasing it.
- **Don't add global hotkeys you don't need.** Insert/F8 (menu), F9/F10
  (UE4SS console), F11/F12 (common screenshot keys) are taken; new hotkeys
  need a rebind path via `config.txt` like `combatKey`/`teleportKey`, and
  must tolerate being unbound (`none` in config -> nil key).
- **Keep the menu header version-free** (it shows `MOD MENU - FAR FAR WEST
  0.4.0.2` only). This is deliberate: screenshots stay valid across releases;
  only a tab whose layout/text actually changed needs a new screenshot.
- **UI strings** are plain ASCII in the Lua sources (em dashes and the like
  are avoided in the code and game font).
- **Honest unavailable entries:** the tabs show explicit notes for features
  that are not implemented (`PlayerProgress` stat points/joker slots/prestige,
  `World` giant heads, `Aimbot` bow homing probe, `CheatMenu` End Game LOSE,
  `SETTINGS` reset save/open shader map). Remove an entry only when the
  feature actually works.

## 7. Where the game knowledge lives

The `docs/REFERENCE.md` "How each feature works" section documents, per
feature, the game classes, fields and functions the mod uses and what was
verified. The `TEST-EVIDENCE.md` sections do the same for what was live-tested
in each version. The quick map:

| Area | Module | Game hooks (see docs/REFERENCE.md for details) |
| --- | --- | --- |
| Gold/Souls + resources | `Economy.lua`, `Hud.lua`, `PlayerProgress.lua` | inventory rows (`moneyGold`, `moneySoul`, `moneyBlueprint`, `moneyQuestToken`, `moneyTicket`, `moneyFishCoin`, `moneyJingleBell`), game save call, HUD refresh functions |
| Progress levels | `PlayerProgress.lua` | hero/weapon/magic level fields and `F_Update*` calls |
| Jokers | `Jokers.lua`, `JokerData.lua` | Joker spawn functions/classes (mission only) |
| Combat | `Cheats.lua` | player shield/health, weapon fire rate/ammo, spell cooldowns, `F_UpdateSpeed`/`F_UpdateGravity`, time dilation |
| Aim & ESP | `Aimbot.lua` | target classes, bone/head positions, camera aim; passive ESP canvas overlay |
| Movement / Noclip | `Noclip.lua`, `Cheats.lua` | free-camera pawn spawn/remove, `MaxFlySpeed`, character movement component; Combat Noclip uses the real character in `MOVE_Flying` with jump/gravity fields zeroed |
| World | `World.lua` | `BP_BlendableAtmosphere_*` actor fields + `F_Update`/`F_UpdateFog`; prop classes spawned as actors |
| Mission controls | `CheatMenu.lua` | `BP_GameState_C` / `BP_PlayerState_C` / `BP_BossSpawner_C` / `BP_TrainExtraction_C` functions |
| Drop loop | `DropLoop.lua` | `BP_Pickable_Gold_C`, `BP_Pickable_Soul_C`, `BP_Pickable_Fuel_C` (Uranium), `F_SpawnActor_Server` |
| Self Revive | `SelfRevive.lua` | `BP_PlayerGhost_C.F_Revive_Server`, ghost/lethal detection, automatic revive toggle (no prompt/keys/time freeze since v0.5.8), 3 s `invincible` protection, 0.5 s revive cooldown |
| God Mode | `Cheats.lua` | `BP_PlayerState_C.invincible`, `playerHeal`/`playerMaxHeal`, `AC_PlayerState_Shield`; works offline + co-op host/guest (guest: local top-up + Self Revive safety net while ON) |

When you discover something new about the game build, write it down in the
`docs/REFERENCE.md` "How each feature works" section for your feature - that
is the knowledge base for everyone after you.

## 8. Packaging

Official release archives are built outside this repository; the layout is:

```
 OutlawMenu-vX.Y.Z-WithUE4SS.zip          OutlawMenu-vX.Y.Z-ModOnly.zip
   ue4ss/... (UE4SS v3.0.1-1183 + 0.4.0.2     ue4ss/Mods/OutlawMenu/... (same mod files)
     settings + signatures + Mods/OutlawMenu/   README-FIRST.txt
     (the files in this repo's OutlawMenu/))    INSTALL-OUTLAW-MENU.bat
   dwmapi.dll                                    DIAGNOSE-OUTLAW-MENU.bat
   README-FIRST.txt                              install-outlaw-menu.ps1
   INSTALL-OUTLAW-MENU.bat                      OutlawMenu-Docs/ (README, CHANGELOG,
   DIAGNOSE-OUTLAW-MENU.bat                     TEST-EVIDENCE, THIRD-PARTY-NOTICES, LICENSE,
   install-outlaw-menu.ps1                      licenses/, screenshots/)
   OutlawMenu-Docs/ (same docs folder)
```

`OutlawMenu/` in this repo mirrors `ue4ss/Mods/OutlawMenu/`: `enabled.txt`,
`licenses/` and `Scripts/*.lua`. A release archive must **not** contain
- `DevTest.lua`, `test-command.txt`, `config.txt`, `*.log` or `crash_*.dmp`.
 - **Menu host lifetime (v0.5.18):** `WidgetBlueprintLibrary.Create(controller, class, controller)` ties the UMG host to the `PlayerController`, which survives level travel. `CanvasView.Renderer:hide(abandon)` must always `SetVisibility(2)` + `RemoveFromParent` a valid host even when abandoning a stale controller/world; `main.lua` `updateVisible` checks `renderer:isCurrent()` and closes + `renderer:discard(true)` on mismatch. Never restore the old `if not abandon` guard around host cleanup.
- **Menu click guard (v0.5.23):** every UI click goes through `handleMouseClick` (registered on `Key.LEFT_MOUSE_BUTTON`). Do not call `handleAction` + `renderMenu` directly in rapid bursts. Keep the 0.20 s `clickAllowed` debounce, the `actionBusy` re-entrancy wrapper around `handleActionInner`, and `requestMenuRender()` (coalesced onto the 33 ms tick) so clicks never stack overlapping full UMG rebuilds in one frame. The Insert/F8 `bindMenuKey` handler also has a 0.20 s guard. Startup logs `menu input guard: 0.20 s click debounce, coalesced render`.
- **Installer / doctor (v0.5.23):** `release/install-outlaw-menu.ps1` is both the installer and `-Diagnose` doctor. Never pass a trailing backslash inside a quoted PowerShell argument when self-elevating: normalize `-SourceDir` with `Normalize-Dir` and launch the elevated copy with `-EncodedCommand` (the old v0.5.7-v0.5.22 trailing `%~dp0\` escaped the closing quote and caused `Illegal characters in path`). `tools/build-release.ps1` packages and SHA-verifies `INSTALL-OUTLAW-MENU.bat`, `DIAGNOSE-OUTLAW-MENU.bat` and `install-outlaw-menu.ps1` in both archives and the desktop folder.
 - **Crash journal (v0.5.17):** `Util.lua` has `U.setJournal(path)`; once set, every `U.log` line is appended to `actions.log`. `main.lua` rotates it to `actions-prev.log` at startup and uses `io.popen('dir /b /o-d "...\\crash_*.dmp"')` to compare the newest dump name with `last-crash.txt`; a new dump emits `CRASH:` lines with the last 25 journal lines. Do not add these runtime files or `last-crash.txt` to releases or the live clean folder.
- **Installer / doctor (v0.5.23):** `release/install-outlaw-menu.ps1` installs + verifies + backs up, preserves `config.txt` and unrelated UE4SS mod folders, handles special-character paths and self-elevates via `-EncodedCommand`; `DIAGNOSE-OUTLAW-MENU.bat` runs the read-only doctor and writes `Desktop\OutlawMenu-Diagnostics.txt`. Both archives and the desktop package must include `INSTALL-OUTLAW-MENU.bat`, `DIAGNOSE-OUTLAW-MENU.bat` and `install-outlaw-menu.ps1`; `tools/build-release.ps1` verifies their hashes.

To try your own build without packaging, copy `OutlawMenu/` into
`<FarFarWest>\Binaries\Win64\ue4ss\Mods\OutlawMenu\` (see
[TESTING.md](TESTING.md)).

## 9. Documentation duties

For every user-visible change update:

- `README.md` - short front page: feature table, install, controls, co-op
  note, links (keep it concise);
- `docs/REFERENCE.md` - detailed feature behaviour, "How each feature works",
  controls/limits, troubleshooting, screenshots;
- `CHANGELOG.md` - a new version section (what changed, what was verified
  live, known limitations);
- `TEST-EVIDENCE.md` - the new version section at the top with the results
  table and what was not tested;
- `docs/screenshots/tab-*.jpg` in the upstream project (published here as
  `screenshots/tab-*.jpg`) - only the tab whose layout or text changed.

## 10. Website (GitHub Pages)

The project website is served from this repository's `docs/` folder
(`main` -> `/docs`, `.nojekyll`), at
<https://jlaiii.github.io/far-far-west-outlaw-menu/>:

- `docs/index.html` - one self-contained static page: inline CSS, **no JS**, no
  animations/transitions/shadows/gradients, no external fonts — intro + download
  links, hero screenshot, plain tab list, three lazy thumbnails, install steps,
  about + one-line friends-only note, footer;
- `docs/site-img/` - WebP copies used by the page, README and `REFERENCE.md`
  (`tab-resources.webp` 68 KB hero, `mission-esp.webp`, `menu-aimbot.webp`,
  and `thumbs/{tab-combat,tab-mission,mission-esp}.webp` 8–10 KB each);
- `docs/DEVELOPING.md`, `docs/TESTING.md`, `docs/REFERENCE.md` - these guides
  (linked from `AGENTS.md`, also served as plain markdown).

Keep the site lightweight: single request HTML + at most one eager image
(<= 70 KB), lazy thumbnails, no scripts or continuous CSS effects. When a menu
tab/screenshot or a major feature changes, update the matching text in
`docs/index.html` and refresh the `docs/site-img/` WebP copies if used.
