# Outlaw Menu — full reference

Detailed feature behaviour, the game classes/functions behind each feature, limitations, troubleshooting, save safety and the screenshot list. For the short overview see [README.md](../README.md); for the website see <https://jlaiii.github.io/far-far-west-outlaw-menu/>.

> Co-op note: everything works offline and in online co-op (host or guest). Use it online only with friends in their lobby. God Mode also triggers the automatic revive as a safety net while ON, so a guest stays alive when the host still applies lethal damage.

 ---

## Installer, repair and doctor (v0.5.23)

Use the **WithUE4SS (Recommended)** ZIP unless UE4SS is already installed in your game folder; **ModOnly** only replaces `ue4ss\Mods\OutlawMenu`.

1. On Nexus Mods choose **Manual Download** (not Vortex — Vortex cannot run the installer). Right-click the downloaded ZIP → **Extract All...** and open the extracted folder (do not run the installer from inside the ZIP preview window).
2. Double-click **`INSTALL-OUTLAW-MENU.bat`** and approve the Windows administrator prompt.
3. Wait for **`SUCCESS! Outlaw Menu v0.5.23 is installed.`**, press Enter to launch, wait for the bottom-left **`OUTLAW MENU v0.5.23 LOADED`** notice and press **Insert** or **F8**.

The installer automatically:
- finds Far Far West through Steam (registry, all Steam library folders, the running game, and common drive locations; it opens a folder picker if none match);
- closes the game if needed (asks first), backs up the existing `ue4ss` folder and `dwmapi.dll` to `Win64\OutlawMenu-Backups\<date-time>\`;
- installs the full or mod-only package, keeps your `OutlawMenu\config.txt` and any unrelated UE4SS mod folders, clears the Windows downloaded-file block and verifies all required files + the version from `main.lua`;
- writes `%TEMP%\OutlawMenu-Install.log`.
- refuses to run if extracted directly into the Win64 folder (extract to a normal folder such as Downloads instead);
- supports folder paths containing spaces, `&`, apostrophes, brackets, Unicode and trailing backslashes. **v0.5.23 fixes the old `Illegal characters in path` error**: the v0.5.7–v0.5.22 installer passed the trailing `\` from `%~dp0` inside a quoted self-elevation argument (`-SourceDir "C:\...\folder\"`), so Windows escaped the closing quote and the elevated child received a literal `"` in the path. The new installer trims separators and launches the elevated copy with `-EncodedCommand`, so UAC cannot corrupt the path.

**Doctor:** double-click **`DIAGNOSE-OUTLAW-MENU.bat`** (read-only, no UAC). It checks the game build (`++depot+ReleaseEngine_Dev-CL-5353` / 0.4.0.2), `dwmapi.dll`, `ue4ss\UE4SS.dll`, `UE4SS-settings.ini`, signatures, `ue4ss\Mods\OutlawMenu` version + Lua script count, `enabled.txt`, `config.txt`, `UE4SS.log` (OutlawMenu starting/loaded lines) and the latest `crash_*.dmp`; it writes **`Desktop\OutlawMenu-Diagnostics.txt`**. If issues are found, run `INSTALL-OUTLAW-MENU.bat` again to repair/update.

## Features

The menu has fourteen tabs: **RESOURCES, PROGRESS, JOKERS, COMBAT, AIM & ESP, MOVEMENT, CHARACTER, WORLD, MISSION, PLAYERS, PROPS, TELEPORT, SETTINGS, ABOUT**. The original v0.1.0/v0.2.0/v0.3.0 features are preserved, the Nexus 145/149/150 feature sets are combined where the 0.4.0.2 build exposes working mechanics, and the game's built-in cheat-menu features are reimplemented in their proper categories (COMBAT, PROGRESS, WORLD, MISSION). See [Built-in cheat-menu features](#built-in-cheat-menu-features).

Screenshots of every tab are in [`docs/screenshots`](screenshots) (`tab-resources.jpg` through `tab-about.jpg`).

### RESOURCES

- **Gold presets** — current amount plus **10K, 100K, 1M, 999M**. Clicking a preset applies it immediately, refreshes the HUD, and saves through the game.
- **Souls presets** — the same current-value display and four presets.
- **Other resources** — **Blueprints**, **Quest Tokens**, **XP Tickets**, **Fishcoins** and **Jingle Bells** with **+100, +1K, +100K, MAX** buttons.
  - **MAX** sets that resource to **9,999,999**.
  - Missing inventory rows are created automatically (e.g. XP Tickets and Fishcoins start absent at 0).
  - Permanent resource edits are saloon-only; in a mission the buttons are disabled with *"Return to the saloon to edit permanent progress."*
- **Saved and verified** — each change is confirmed with the game's native inventory getter, saved with `F_ForceSave`, and checked in the save object.
- **HUD refresh** — the game's HUD widget is refreshed immediately (`F_RefreshInventoryCache` + its `F_Update*` functions + `F_Refresh`). Verified live for Gold, Souls, XP Tickets, Fishcoins and Hero Level.
- Gold/Souls verification was done in the saloon; they were not re-tested inside a mission.

### PROGRESS

- **Character** — Hero Level **MAX LEVEL** sets level 100 (99,000 XP).
- **Weapons** — the equipped weapon: **MAX LEVEL**, **+1K XP**, **+10K XP**.
- **MAX ALL WEAPONS** — sets all 14 weapon rows to level 100.
- **MAX ALL MAGIC** — sets all 6 magic rows (Acid, Elec, Pyro, Voodoo, Cactus, Frost) to level 100.
  - Max-all actions add missing rows for unowned weapons/magic at 99,000 XP, so the save gains rows until those items are owned normally.
- **Stat Points** and **Joker Slots** buttons are present but report *"cannot be edited on this build: no verified stat point field / Joker slot field was found"*. There is no verified editable field or inventory key for them on 0.4.0.2.
- **Prestige** is not stored in `S_PlayerProgress` on 0.4.0.2; prestige rows are hidden and any prestige action reports unavailable.
- **STATS CAP +60** toggle (moved here from COMBAT) — saloon upgrade-budget unlock (`amountAvailableUpgrades = -1` + label refresh hook).
- **SAVE UNLOCKS** — **UNLOCK ALL CHALLENGES** and **UNLOCK ALL DIFFICULTIES** (built-in cheat-menu save actions; opens the game cheat bridge briefly, calls the game's unlock functions, saves through `F_ForceSave`). Verified live (save backups restored afterwards).
- Permanent progress edits are saloon-only.

### JOKERS

- Browse **153 collectible Jokers** with `<<`, `<`, `>`, `>>` (shows name, rarity, slot count, index/total).
- **MODE: DIRECT** — grants the selected Joker to the current run's runtime Joker list (`F_AddJokerRuntime_Server`). Verified in Woodlands: adds to `playerLocalJokers`.
- **MODE: GROUND** — drops the selected Joker pickup **150 cm in front of you** (`F_SpawnJoker_Server`). Verified in Woodlands: creates `BP_Pickable_Joker_Dropped_C`.
  - 2-second cooldown between spawns, and at most 10 nearby dropped pickups at once.
- **Spawning is mission-only** — the SPAWN button is disabled in the saloon; browsing and mode selection work there.
- **Ground pickup itself was not tested** (the drop actor was verified, not walking over it).
- Catalog generated from FFWTrainer's 0.3.0.7 card data; see `THIRD-PARTY-NOTICES.md`.

### COMBAT

**Toggles:**

| Toggle | What it does |
| --- | --- |
| **God Mode** | Equivalent to built-in Invincibility toggle: sets `BP_PlayerState_C.invincible = true` and keeps health/shield topped up every tick. Works offline and in online co-op (host or guest, v0.5.10): as a guest the host still applies damage, so while God Mode is ON the automatic Self Revive runs as a safety net (it revives a lethal hit with 3 s protection instead of leaving you dead). Verified live offline in a Woodlands mission: with a boss and enemies attacking, health stayed 130/130 and the player stayed alive for 47 s with God Mode ON, then died within ~13 s of it being switched off. A direct forced death (`BP_Player_C:F_RequestDeath_Client`) still swaps to the ghost even with `invincible=true`; that is the game's forced-death RPC, not the normal damage path. |
| **Infinite Dash** | Sets `jumpsLeft`, `currentDashLeft`, `maxDash` to 9; restores `maxDash` on off. |
| **No Reload** | Refills owned weapons through `F_RefillAllAmmo_OwningClient` while on (mission-verified magazine + reserve refill). |
| **Infinite Ammo** | Keeps both weapon slots' magazine and reserve ammo pinned to their maximum (`S_PlayerRuntimeStats.datasWepA/B` → `S_ItemDatas` `currentMagazineAmmos`/`currentTotalAmmos`) on the ~16 ms fast tick, and also calls the game's own `F_RefillAllAmmo_OwningClient` refill on the 150 ms cheat tick — so ammo never runs out and auto-reload never starts, even while holding **Rapid Fire**. Verified live in Woodlands (Winchester): a 1.2 s hold without it dropped mag 10 → 7; ON restored 7 → 10 immediately, two further 1.2 s holds stayed 10/10 and 113/113, and **Rapid Fire + Infinite Ammo** held for 1.6 s stayed 10/10 113/113 with `isReloading=false`; OFF restored normal drain (10 → 7) and the No Reload regression refill still worked. Both weapon slots (`datasWepA`/`datasWepB`) are pinned; the saloon's empty placeholder (0/0) is left untouched. |
| **No Recoil** | Zeroes `weaponRecoil` and the held item's recoil timeline (`T_RecoilAlpha_Alpha`). |
| **Rapid Fire** | Caps the equipped weapon's `fireRate` (shot interval) at **0.07 s** (~14 shots per second) while on; the original is restored when switched off, reset, or the weapon/world changes. The game's own fire loop reads `fireRate` live, so **holding shoot sprays** at the capped rate and **each quick tap fires immediately** (taps closer than 0.07 s are capped). Ammo, reloads and bullet spawning still run through the game normally; combine with **No Reload** for endless spraying. Applies in missions (the saloon's empty placeholder item is not touched); saloon enabled → auto-applies when your mission weapon appears. Verified live in Woodlands on the Winchester: 350 ms hold = 1 shot at 0.5 s vs 5 shots at 0.07 s, two quick taps both fired, magazine emptied → normal auto-reload, OFF restored `fireRate=0.5`, No Reload + Rapid Fire kept 10/10 while firing. Other weapon types (shotgun, bow, melee) were not individually tested; calling the shoot function from Lua bypassed the delay (≈23 shots/s) and was deliberately not used. |
| **No Spell Cooldown** | Keeps `cooldownSpellA/B/C` at 0 (re-applied every 33 ms, `fastTick` since v0.5.17) so all spells can be spammed. Verified live: rapid Q×3/E×2/C×2 spawned new spell actors with all cooldowns at 0.0; off restores normal ~89 s cooldown. |
| **Weapons & Spells Anywhere** | **ON by default (v0.5.19).** Forces the saloon gate fields: `BP_Player_Lobby_C.canUseWeapons = true`, `AC_PlayerItems.isInShootingRange = true`, plus `canUseSpells` / `canUseWepA` / `canUseWepB` / `canUseGrenades = true`; re-applied on the 150 ms cheat tick; originals saved per pawn and restored when switched OFF. Live-verified in `L_Lobby` as guest: default ON gave `canUseWeapons=true` / `isInShootingRange=true`; Q cast Voodoo Heal Area (`BP_Item_SpellCast_Voodoo_HealArea_C` actor spawned 0→1) with no shooting-range message; LMB equipped and fired the Winchester with muzzle flash; OFF restored `canUseWeapons=false` and the empty item, ON again restored it. |
| **Freeze Enemies** | Equivalent to built-in Enemy AI toggle: sets enemy `CustomTimeDilation` to 0.0001 and restores 1.0. Verified live on 19 mission enemies and saloon training targets. |
| **Self Revive** | Nexus mod 151 feature, **toggle in COMBAT, off by default**. While **SELF REVIVE: ON**, a lethal hit (the game swaps you to `BP_PlayerGhost_C`, or `playerHeal <= 0` in a mission) is revived **automatically** — no prompt window and no Y/N keys (v0.5.8). Calls the ghost's `F_Revive_Server()`, restores health/shield, and grants **3 seconds of protection** (`invincible=true` unless God Mode already holds it). 0.5 s cooldown between auto revives. Also works as a co-op client: the user's 2026-12-29 matchmade co-op session log shows `F_Revive_Server()` reviving the player repeatedly before v0.5.8. See [Self Revive details](#self-revive-details). |

**Actions (2×2 grid):**

- **KILL ALL ENEMIES** — calls `F_DestroyEnemy` on mission enemies (24 destroyed in Woodlands). Skips saloon training dummies.
- **HEAL TO FULL** — restores health and shield.
- **REFILL AMMO** — one-shot `BP_PlayerState_C.F_RefillAllAmmo_OwningClient()` (built-in Refill ammo; verified magazine 8/10 → 10/10 and 4/10 → 10/10).
- **RESET SPELL COOLDOWNS** — one-shot reset of `cooldownSpellA/B/C` (built-in Reset spell cooldowns; verified 89.0 → 0.0).

Toggles re-apply to the new pawn/player state when you change worlds (saloon ↔ mission). The combat tick runs while the menu is closed. **Third Person** and **Stats Cap +60** moved to CHARACTER and PROGRESS respectively; **Reveal Map** moved to WORLD; **Damage**, **FOV**, **Player Size** and **You at Normal Speed** are on CHARACTER/MOVEMENT.

### AIM & ESP

- **AIM ASSIST** master toggle (formerly the AIMBOT tab). Works in a mission/with a usable weapon; the saloon lobby has `canUseWeapons = false`, so aim assist stays paused there.
- **MODE: HOLD AIM / ALWAYS** — HOLD aims while you are aiming, ALWAYS aims continuously (`SetControlRotation`). Both verified in Woodlands.
- **PRIORITY: SMART / BOSS / SPECIALS / CROSSHAIR** — target choice heuristic.
- **FOV: 5–45°** (5° steps), **Smoothing: 15–100%** (5% steps), **Shoot Smoothing: 20–100%** (5% steps) — used while firing/aiming.
- **Heal Bell HP: 20–100 / ALWAYS** (5 HP steps; **ALWAYS** = 101).
- **Ricochets: 0–6** — used by **Ricochet Auto-Aim**.
- **Switch Delay: 0.00–0.50 s** — delay before engaging a newly chosen target.
- **Breakaway: 1.5–8.0°** — pauses assistance briefly if you move your aim away from the assisted rotation.
- **Third Person** toggle moved to CHARACTER next to **Third Person Dist**; **Stats Cap +60** moved to PROGRESS; **You at Normal Speed** and **Slow Motion** are on MOVEMENT; **Damage** and **Field of View** are on CHARACTER.
- **Target filters** — **ENEMIES**, **PIGS+BELLS**, **GIFTS** (name-based heuristics).
- **ESP** — passive UMG overlay showing enemy/object names and distance. It uses no mouse panel and does not capture input. Verified for saloon training targets and Woodlands mission enemies.
- **AUTO-PAUSE** — default ON; pauses aim assist while the menu is open, the mouse cursor is active (unless you are aiming), reloading, or a weapon cannot be used.
- **ALL CRITS** — expands each live enemy's `hitCriticalBonesHitmarker` list to include all mesh bones (union with the authored list) and sets live arrow projectiles' `isCritical = true`; restores the originals when turned off. Verified live: saloon training target bone list 6 → 9, Woodlands mission enemy 6 → 54, restored to 6; arrow `isCritical` path is implemented but its actual damage effect was not damage-tested.
- **RICOCHET AUTO-AIM** — enforces `ricochetsLeft` on live player bullets and calls the game's `F_MakeBulletRicochetOnNearestEnemy` when a bullet is ricocheting; restores original values when off. Verified live: pooled bullet `ricochetsLeft` 0 → 2 → restored 0, mission enemy-fire test set `RicochetsLeft` 2; actual in-flight bounce on an enemy was not observed.
- **BOW HOMING** — reports *"Bow Homing is not available on this game build."* The probe found no writable arrow velocity/direction property on 0.4.0.2, so the toggle stays off honestly.

### MOVEMENT

- **Noclip (free camera)** — the game's own `BP_Freecam_C` noclip: 5× default speed with selectable presets **5× / 6× / 8× / 10× / 12× / 15×**, hold **R** for a 2× boost, exit at the camera's position and facing, clear/no-zoom camera, rebindable **N** hotkey. The chosen default speed is saved as `noclipSpeed=` in `config.txt` and shared with Combat Noclip.
- **COMBAT NOCLIP** toggle — flies your **actual character** with weapons, spells, ammo and HUD active (no free camera), moving smoothly along your full 3D camera look direction (W flies up/down where you look). Movement is frame-synchronized: the character is moved once every rendered frame with the engine's frame delta, the same cadence as free-camera Noclip. Jump is suppressed while flying (fixes falling through the ground). Also has a rebindable toggle hotkey (default **H**, changed in SETTINGS); see [Combat Noclip details](#combat-noclip-details).
- **Movement values** (right panel, each with `-`, `+`, `RESET`):
  - **Run Speed** x1–x5 (0.5 steps) — adjusts `buffMoveSpeed` relative to your base walk speed. x1.5 verified: `MaxWalkSpeed` 605 → 907.5.
  - **Jump Height** x0.5–x30 — scales `JumpZVelocity`. The `+`/`-` buttons step 0.25× up to x3 and then 1× up to x30 (x3 → x4 → … → x30; stepping down from x4 returns to x3 and then 0.25× steps). x1.5 verified: 840 → 1260; x30 verified live: 840 → 25,200, reset → 840. Very high values launch you far above the map and the landing/fall can kill you — use RESET to return to x1.
  - **Low Gravity** toggle — `buffGravity = -0.65`; `GravityScale` 1.25 → 0.6.
  - **Slow Motion** 20–100% (10% steps) — world time dilation; 80% verified (1.0 → 0.8 → 1.0).
  - **YOU AT NORMAL SPEED** toggle — while Slow Motion is below 100%, sets the pawn's `CustomTimeDilation = 1 / slowMotion` so your character acts at normal speed in a slowed world. Verified: 50% world + 2.0 pawn = `GetActorTimeDilation 1.0`; restored on off/reset/reset-all.
- **RESET ALL MOD OPTIONS** in SETTINGS resets mod toggles, movement values, atmosphere presets, spawned props, Rainbow Trail, aim/ESP options, team toggles and storm events, then saves the cleared profile to `config.txt` (hotkeys and Noclip speed are kept).

### CHARACTER

- **THIRD PERSON** toggle (moved here from COMBAT) + **Third Person Dist** 1.5–8.0 m (0.5 m steps) — calls `F_SetThirdPersonMode` and writes the pawn's `emoteArmLenght`; 3.5 m → 350, 4.5 m → 450, reset → 300.
- **Field of View** 60–140° (5° steps, default 110°) — applies to both player cameras and is re-applied every 16 ms because the game eases FOV back toward 110; reset restores the originals. Verified in saloon (held 90–92° for a 90° setting) and mission (visual zoom confirmed; readback 94.5° at 3.4 s).
- **Damage** x1.0–x10.0 (0.5 steps) — writes `damageBonusPercent` on live player bullets; reset restores 1.0. Verified readback 1.5 on pooled bullets; actual damage numbers were not measured.
- **Player Size** x0.5–x3 (0.25 steps) — `SetActorScale3D`; x1.5 verified. Moved here from MOVEMENT.
- **GIANT HEADS** — reports *"Giant Heads is not available on this game build (no bone-scale setter)."* Not faked.
- **RAINBOW TRAIL** — approximation: cycles the game's `bulletColor` on live pooled player bullets and restores the originals when turned off. The build has no ribbon/trail class. Verified: 178 pooled bullets tinted and restored; visual trail appearance was not confirmed.

### WORLD

- **Time of Day**: **DAY / DUSK / NIGHT / DEFAULT** — live `BP_BlendableAtmosphere_C` light, fog, sky tint and post-process presets; non-accumulating, with snapshot restore.
- **Weather**: **NORMAL / RAIN / STORM / FOG / CLEAR** — rain/storm activate the game's rain Niagara effect; fog/clear adjust fog, clouds and light.
- **RESTORE ORIGINAL SKY** — restores the atmosphere snapshot captured when you first change the sky.
- **REVEAL MAP** — sets `BP_GameState_C.mapRevealed = true` (built-in Reveal map).
- **START STORM EVENT / STOP STORM EVENT** — spawns the game's `/Game/Events/BP_Event_Storm.BP_Event_Storm_C` actor (mission only), calls `F_AppearStorm()` (verified `eventRunning=true`, `StormIntensity` ramps up), and stops/cleans it via `F_DisappearStorm` + `F_Child_StopEvent`. This is the game event, separate from the **Weather: Storm** sky preset.

### MISSION

Built-in cheat-menu mission controls (verified live in Woodlands; saloon shows honest "Enter a mission first" messages):

- **FINISH OBJECTIVE** — calls `BP_GameState_C.F_FinishMainObjective()`; verified `hasFinishedMainObjective=true`.
- **CALL EXTRACTION** — finds the live `BP_TrainExtraction_C` actor (including streamed objective sublevel) and calls `F_ForceTrainExtraction()`.
- **SPAWN BOSS** — activates the live `BP_BossSpawner_C` with `F_Activate(0, 0.0, pawn)`; verified new Cryptic enemies spawned near the player (12 → 13).
- **SPAWN MODIFIER** — calls `BP_GameState_C.F_SpawnModifier(FName)` with discovered `BP_Modifier_*` names (verified `modifierMirage` → `BP_Modifier_Mirage_C`, `amountSpawnedModifiers` increases).
- **END MISSION (WIN)** — calls `BP_PlayerState_C.F_EndGame_Server()`; verified `hasFinishedMission=true` and leaderboard pawn within ~1.5 s.
- **ADD 10 URANIUM** — calls `BP_GameState_C.F_AddUranium(10)` (mission currency `pickedUpUranium`/`oldUraniumAmount`; verified `0 → 10`). Works in the saloon too for the game field, like the built-in button.
- **ADD DISTURBANCE LEVEL** — calls `BP_GameState_C.F_AddDisturbanceLevel_Server(1.0)`; reports honestly that no visible change was observed offline (fields stayed 0 in the probe).
- **RETURN TO SALOON** — calls `BP_PlayerState_C.F_GoToLobby_Server()`.

#### Mission Item Drop Loop

Drops the three in-mission HUD pickups — **Gold**, **Souls** and **Uranium** — as real world pickups around the player and lets the game collect them:

- **GOLD / SOULS / URANIUM** toggle buttons choose which pickups the loop drops (any one, two, or all three). Default: Gold only.
- **DROP LOOP: ON/OFF** starts or stops the loop (mission only; the button is disabled in the saloon). **Drop every** is adjustable from 0.10 s to 2.00 s in 0.05 s steps (default 0.30 s). **Amount per drop** is 1–10 (default 1) with **1 / 2 / 5 / 10** presets.
- **Co-op (host or guest, v0.5.10):** the loop spawns through Server RPCs (`BP_PlayerState_C.F_SpawnActor_Server`), which the session host processes — so it works both when you host and when you join a friend's lobby. Use it online only with friends in your own/friends' lobbies; a guest using it heavily in a matchmade online lobby in v0.5.7 was removed by the game (*"The ban hammer has spoken!"*), which is why the menu carries a single small friends-only note in SETTINGS instead of blocking guests.
- Each tick spawns the game's own pickup actors around the player through `BP_PlayerState_C.F_SpawnActor_Server`: `BP_Pickable_Gold_C` (+1 Gold HUD counter, `pickedUpGolds`), `BP_Pickable_Soul_C` (+1 Souls, `pickedUpSouls`) and `BP_Pickable_Fuel_C` — the game's Uranium pickup (+1 Uranium, `pickedUpUranium`). Nothing is added straight to the counters: the game's own overlap/magnet pickup logic collects the dropped actors when they are in reach (walk over them or stand next to them).
- Newly spawned pickups pop/roll 100–300 cm from the spawn point, so the module tracks the actors it just created and, while they are still within 3 s, sets any that drifted farther than 110 cm back to the player's feet (`K2_SetActorLocation`). The game's pickup range (~185 cm) then collects them. Verified live: every dropped pickup was collected and the HUD counters matched the dropped count exactly.
- Mission-only: the loop stops automatically when the mission ends / you return to the saloon, and the leftover tracked actors are released. **RESET ALL CHEATS** stops the loop and restores the default selection, interval and amount.
- Verified in Woodlands: Gold only at 0.30 s / 1 per drop: 67 dropped → `pickedUpGolds` 67; all three items at 0.30 s / 5 per drop: 682 dropped → HUD 272 Gold / 205 Souls / 205 Uranium; all three at 0.10 s / 1 per drop: 910 dropped → 348 / 281 / 281. Counters matched the dropped counts at every stop.
- Limits: tested in Woodlands and Canyon missions (solo Offline/LAN) with the final build. The loop ran cleanly at 50 pickups/s (amount 5 × all three at 0.30 s) and at 30 pickups/s (amount 1 × all three at 0.10 s); the maximum amount 10 × all three at 0.10 s (300/s) was not stress-tested. **v0.5.20 safety cap:** before each drop the loop counts `BP_Pickable_Gold_C` / `BP_Pickable_Soul_C` / `BP_Pickable_Fuel_C` via `FindAllOf`; at **300+ pickup actors in the world** it auto-stops (`loop auto-stopped: N pickup actors in world (limit 300); collect some before restarting`) and `DROP LOOP` refuses to start (`Too many pickups on the ground (N)`). Because the check runs before each drop, the final drop can overshoot by up to `selected items × amount` (live test: 3 items × 10 reached 321 actors in ~3 s and auto-stopped; restart blocked with 321; game stayed alive). The pickups count toward the in-mission Gold/Souls/Uranium HUD and the game settles those through its normal mission-end flow.
- Built-in **End Game LOSE**, **Reset Save File** and **Open Shader Map** are not exposed (no verified loss function/flag; reset save is destructive; shader map is a developer tool). Built-in **Invincibility**, **Refill ammo**, **Reset spell cooldowns**, **Enemy AI toggle** (= Freeze Enemies), **Reveal map**, **Kill all enemies**, **Teleport to objective/boss**, **God/No Spell CD**, and save actions (gold/souls/XP/tickets/quest tokens/max level/unlock challenges/difficulties) are implemented across COMBAT, WORLD, MISSION, PROGRESS and TELEPORT.

### PLAYERS (v0.5.11, expanded in v0.5.12–v0.5.14)

Co-op session player list and player-targeted actions. Works offline and in co-op as **host or guest**; use it online only with friends in their lobby (the single small friends-only note stays in SETTINGS and ABOUT).

**Player list**

- Everyone in the session is listed with **name** (`BP_PlayerState_C:GetPlayerName()`), **local (you) / host** markers, **health / max health**, **shield**, **status** (Alive / In saloon / DOWN - ghost / No pawn yet) and **distance** from you.
- Players come from `FindAllOf('BP_PlayerState_C')` (with `BP_GameState_C.PlayerArray` as fallback) and are linked to their `BP_Player_C` / `BP_Player_Lobby_C` / `BP_PlayerGhost_C` pawn (`localPlayerState`/`PlayerState` fields). Up to 4 rows are shown (the game's session cap is 4). Click a name to select that player.
- Verified live 2026-12-29 in co-op as a guest: 2–4 players listed with real names (`41`, `In the middle of smt`, `Clover`, `NinjaJson`, `Vant_vortex`, `Cucumis`, `Vicora`, `xBLACKxFEETx`, `Masimus`, `Mifidron`) and health updates.
- The right panel uses a 3-column, 8-row action grid (22 actions, font 10, buttons 32 px) and the left panel has the player rows + TEAM grid (8 buttons); the 14-tab bar uses font 10 at 980 px. Verified in a 2560×1440 screenshot (`PLAYERS` tab open in a 3-player saloon).

**Player actions (selected friend; all go through Server RPCs on your own `BP_PlayerState_C`, so the host processes them and every player sees the result)**

| Action | Game call | Live result (2026-12-29, guest) |
| --- | --- | --- |
| TELEPORT TO PLAYER | `BP_PlayerState_C.F_TeleportPlayer_OwningClient(NewLocation)` via the Teleport module (or server move fallback) | Moved next to the selected player and stuck; local distance `48780 -> 208 cm`. |
| BRING PLAYER TO ME | `F_SetActorLocRot_Server(TargetPawn, point, rot)` on your PS | Moved the host's pawn to 140 cm in front of you (verified on both sides). |
| HEAL TO FULL | `F_HealPlayer_Server(PlayerToHeal, Amount, AddHealingStatToPlayer, true)` | Healed a damaged host (`+20`, `+76`); health rose toward max. |
| REVIVE PLAYER | `F_RevivePlayer(Ghost)` on your PS (server RPC) with ghost `F_Revive_Server()` fallback | Revived a downed host in ~0.3 s (`status down -> alive`). |
| DROP GOLD / DROP SOULS | `F_SpawnActor_Server(BP_Pickable_Gold_C / BP_Pickable_Soul_C, transform at target, your pawn, 0)` (3 pickups in a ring) | `BP_Pickable_Gold_C` / `BP_Pickable_Soul_C` actors appeared at the target's position. |
| DROP SELECTED JOKER | `F_SpawnJoker_Server(location near target, rarity, Joker name, true)` using the Joker selected in the JOKERS tab | `ACID MASTERY` (`jokerCdrAcid`) pickup spawned at the host. |
| SPAWN PROP ON PLAYER | `F_SpawnActor_Server(selected PROPS prop, transform at target, your pawn, 0)` | Chair spawned on the host (`BP_PhysicObject_Chair_C` live). |
| LAUNCH PLAYER UP (PRANK) | `F_SetActorLocRot_Server(TargetPawn, target Z + 280, rot)` | Moved the target upward; verified on both sides. |
| BONK (PRANK -10 HP) | `F_DamageActor_Server(TargetPawn, 10, your pawn, BP_DamageType_Melee_C, 0, sourceLocation)` | Host health dropped (`130 -> 114.7`); used to test heal/auto-heal/auto-revive. |
| BIG BONK (PRANK -50 HP) | same with 50 damage | Applied; per-hit damage is capped by the game (a 9999 test only removed 25 HP before auto-heal), so this is a stronger prank hit, not a guaranteed knockout. |
| KEEP FROZEN: ON/OFF (v0.5.19) | Toggles a persistent freeze for the selected friend: ON applies `F_AddBuff_Server(TargetPawn, your pawn, UO_Buff_PlayerFrozen_C)` and re-applies it every 2.4 s (buff lasts 3 s) from the 300 ms players tick; OFF calls `F_RemoveBuff_Server` for the frozen buff and stops refreshing. Auto-stops if the player leaves the session. | Live as guest `L_Lobby` (friend speidgames): `freezeHold ON for speidgames applied=true`, `BuffList.Items` n=1 after ~3 s and still n=1 after ~8 s; OFF → `freezeHold OFF ... removed=true`, Items n=0. |
| CLEAR BUFFS | `F_RemoveBuff_Server(TargetPawn, BuffClass)` for the five player buffs | `removed=5 errors=none` live. |
| LOW GRAVITY (3.5s) | `F_AddBuff_Server(..., UO_Buff_LowGravityField_C)` | Applied live (`pawn:ok`). |
| SPEED BOOST (1s) | `F_AddBuff_Server(..., UO_Buff_Speed_VeryFast_Lasting_C)` (Speed 1024, 1 s; re-click to refresh) | Applied live (`pawn:ok`). |
| VOODOO CURSE (10s) | `F_AddBuff_Server(..., UO_Buff_Voodoo_C)` | Applied live (`pawn:ok`); voodoo material buff. |
| SHROOM TRIP (1s) | `F_AddBuff_Server(..., UO_Buff_Shroom_C)` | Applied live (`pawn:ok`). |
| LAUNCH UP (PRANK) | `F_SetActorLocRot_Server(TargetPawn, target Z + 280, rot)` | Moved the target upward (verified on both sides); 2 s cooldown. |
| SPIN 180 (PRANK) | `F_SetActorRot_Server(TargetPawn, yaw + 180)` | Call succeeded (`spin Cucumis yaw=335`); prank rotation. |
| DROP URANIUM | `F_SpawnActor_Server(BP_Pickable_Fuel_C, 3 pickups around target, your pawn, 0)` | `dropped 3 Uranium at Cucumis`; used in the GIFT PACK. |
| GIFT PACK | 2× Gold + 2× Souls + 2× Uranium pickups + `F_SpawnJoker_Server` for the selected Joker (mission only) | `gift pack at Masimus: gold=2 souls=2 uranium=2` (lobby); mission gift at Cucumis added Joker `ACID MASTERY`. |
| SPAWN BOSS ON PLAYER (mission) | own PS `F_Activate_Location_Server(Target=live BP_BossSpawner_C, Location=target position, Owner=your pawn, 0, nil)` (fallback `F_Activate_Server`) | `L_Map_Desert`: `boss spawner activated on Cucumis via location:ok`. |
| EXPLOSION FX (PRANK) | `F_Explosion_Server(FName('explosionIce2_BreakFreeze_Large'), target position, your pawn)` (name taken from `UO_Buff_FrozenShatter_C.shatterExplosionName`) | Call succeeded in `L_Map_Desert`/lobby (`explosion FX ... at Cucumis/Masimus`). |
| ATTACH TO PLAYER | Local pawn put in `Flying` mode (5) with capsule/actor collision off, gravity/jump zeroed; every rendered frame `K2_SetActorLocation(target position + target halfHeight + own halfHeight + 4)` on the local pawn (rotation untouched) | Live as guest in `L_Map_Desert` (target Ryder4Dead): `attach ON ... mode=5 headOffset=164.0`, distance `5861 -> 164 cm`; after target was launched +280 cm, distance stayed 164 cm (followed); held W 0.5 s and stayed 164 cm; mouse look + left-click fired (`10/113 -> 6/75` ammo); friend confirmed they see you on their head; DETACH restored walking (`dist 164 -> 522 cm`). |
| DETACH | Restores saved collision, movement mode (Flying -> saved/walking), JumpZVelocity, GravityScale, JumpMaxCount, MaxFlySpeed and braking; stops movement | `attach detach from Ryder4Dead (manual)`; works even when the selected player is no longer in the list (special-cased before target resolution). |

**Team controls**

- **AUTO REVIVE: ON/OFF** — while ON, any downed friend is revived automatically (attempt every 1.2 s while down; ~0.3 s confirmation). Live-verified as guest: host went down at `04:04:58.79`, attempt at `04:04:58.93`, confirmed alive at `04:04:59.24` (`revives=1`).
- **AUTO HEAL: ON/OFF** — while ON, damaged friends are healed to full every 2 s (rate-limited per player). Live-verified: bonk to 120 → auto-heal sent → 130/130 (`heals` counter increments).
- **REVIVE ALL** — requests a revive for every downed friend (same attempt path).
- **HEAL ALL** — heals every damaged friend to full (skips full-health players; verified message when nobody needs healing).
- **BRING ALL TO ME** — moves every friend with a live pawn to points in front of you (same `F_SetActorLocRot_Server` path). Live in the `L_Lobby` (3 players): moved `Masimus` to `(418.8, 10725.8, 174.0)` and `Mifidron` to `(505.9, 10703.2, 174.0)`.
- **FREEZE ALL: ON/OFF** — **toggle since v0.5.19.** ON freezes every friend (`UO_Buff_PlayerFrozen_C`) and re-applies every 2.4 s; OFF calls `F_RemoveBuff_Server` for the frozen buff on every friend and stops refreshing. Live as guest `L_Lobby`: `freezeAll toggle ON frozen=1 failed=0 (reapplies every 2.4 s)`; `BuffList.Items` n=1 after ~8 s (still frozen past the 3 s buff); OFF → `freezeAll toggle OFF removed=1`, n=0. Earlier one-shot test: 3 frozen in `L_Map_Desert`, each `F_AddBuff_Server (pawn:ok)`.
- **GIFT 20 EACH: ON/OFF** — **toggle since v0.5.19 (amount 10 → 20).** ON starts a batched drop of **20 Gold + 20 Souls + 20 Uranium pickups at every friend** (60 per friend) on a golden-angle spiral (80–170 cm); the job is pumped from the 300 ms players tick at 8 pickups per type per friend per tick (3 ticks, ~0.8–0.9 s). While ON it repeats automatically every **5 s** (the `giftAll` cooldown) as long as the world holds fewer than 300 pickup actors; at the cap it logs `giftAll auto waiting: N pickup actors on ground (limit 300)` at most every 8 s and resumes when pickups are collected. OFF stops future repeats (an in-flight batch finishes). Live as guest in a mission (`L_Map_Desert`, friends Kubaben + KunilingusMaximus): `giftAll start friends=2 each gold=20 souls=20 uranium=20 batch=8/type/tick` → `giftAll complete spawned=120 failed=0 elapsed=0.9s Kubaben g=20 s=20 u=20 failed=0; KunilingusMaximus g=20 s=20 u=20 failed=0`; auto-repeat 5 s later `giftAll start friends=1 ...` → `complete spawned=60 ... KunilingusMaximus g=20 s=20 u=20`, another repeat at +5 s; `playerteam:giftAll` OFF stopped new drops. During the host's lobby→mission transition one auto attempt logged `giftAll auto start failed: No friends could receive gifts.` and retried next cooldown. The 300-pickup cap was not reached in these short tests. **History:** v0.5.12 GIFT GOLD TO ALL (3 Gold); v0.5.13–v0.5.14 500 each; v0.5.16 10 each; v0.5.19 **20 each + auto-repeat toggle**.
- **CLEAR BUFFS ALL** — removes the five player buffs from every friend (`F_RemoveBuff_Server` per class).

**Limits / notes**

- **Rate limits (cooldowns):** teleport 0.5 s, bring/heal/drop/prop 0.8 s, revive 0.6 s, Joker 2 s, launch 2 s, spin 0.4 s, bonk/big-bonk 1.25 s, freeze/low gravity/speed/shroom 1 s, voodoo 1.5 s, gift 1.5 s, boss 3 s, explosion 1.5 s, revive/heal all 1 s, bring all 1.5 s, freeze/clear-buffs all 2 s, **gift-all 5 s** (v0.5.17), **freezeHold 0.3 s** (v0.5.19). Freeze hold/freeze-all re-apply every 2.4 s; gift-all toggle repeats at the 5 s cooldown. A live test that spammed LAUNCH six times in 3 s crashed the game (`crash_2026_12_29_03_54_47`); cooldowns plus the lower +280 cm launch height were added afterwards.
- **Location guard (v0.5.12):** `locationOf()` rejects `(0, 0, *)` and out-of-range coordinates. During a live `LAUNCH ALL` test two friends' pawns briefly read `(0, 0, 0)` and were sent to the map origin; `LAUNCH ALL` was removed and the guard prevents any action from using an unplaced/stale pawn position.
- **Removed after live testing (v0.5.12):** `PUSH` (`F_AddImpulse_Server` produced no pawn movement), `KNOCK OUT` (`F_DamageActor_Server` with 9999 damage only removed ~25 HP due to the per-hit cap; not a knockout) and `LAUNCH ALL` (origin bug above).
- **Player buffs used:** `UO_Buff_PlayerFrozen_C` (3 s, ice), `UO_Buff_LowGravityField_C` (3.5 s), `UO_Buff_Speed_VeryFast_Lasting_C` (1 s, Speed 1024), `UO_Buff_Voodoo_C` (10 s), `UO_Buff_Shroom_C` (1 s). All have `canBeAppliedToPlayer=true` in their CDOs; enemy-only buffs (Acid/Elec/Fire/Frozen/Ice/FrozenShatter/Pickaxe/JokerMarkAce/EnemySlow) are not exposed. `CLEAR BUFFS` calls `F_RemoveBuff_Server` for those five classes and live returned `removed=5 errors=none`.
- **`F_AddBuff_Server(Actor, Owner, BuffClass)`** was live-tested with `Owner = own pawn` (`pawn:ok`); the module falls back to own PlayerState then nil if the call errors. The applied buff appears in the replicated `BP_Manager_Buffs_C.BuffList.Items` (verified n=0 → n=1 after FREEZE).
- **Targeted ghost mapping:** friend pawns are linked via their `localPlayerState`/`PlayerState` fields; `BP_PlayerGhost_C` has a replicated `PlayerState` property that is empty while a map is loading and populated once downed (the local player's ghost is linked through the controller). Live auto-revive confirmed the mapping works when the host was downed.
- **ATTACH TO PLAYER notes (v0.5.14):** uses the same movement/collision pattern as Combat Noclip but leaves rotation/controller look alone, so the camera, weapons and spells keep working. It runs from the per-frame loop in `main.lua` (same driver as Combat Noclip; 16 ms fallback) and re-checks the target every 0.3 s; if the target's pawn goes missing/down for >1 s or the local pawn changes (death/transition) it auto-detaches and restores movement. Starting free-camera Noclip is rejected while attached; enabling either Noclip mode detaches first. `RESET ALL CHEATS` also detaches. Head offset in the live test was 164 cm (each capsule half-height 80 cm + 4 cm gap). No Server RPC is sent per frame; the friend still sees the attached pawn on screen (confirmed live by the user). Switching directly to another selected friend while attached updates the target without restoring movement. Not live-tested: target leaving/dying auto-detach and Noclip conflict paths (static/code-path only), and target moving by normal walking was covered by launch + held W rather than a long walk.
- **v0.5.13 fix:** the 500-each queue initially failed on its first tick (`giftAll pump failed: attempt to index a nil value`) because the gift constants were declared below the helper that used them (Lua forward reference); constants moved above the helpers, re-syntax-checked, and re-tested live (`giftAll complete spawned=1500 failed=0`).
- **v0.5.19 live-verified (guest):** **Weapons & Spells Anywhere** default ON in `L_Lobby` (gun equipped/fired, Q spell cast, OFF/ON restore tested); **KEEP FROZEN** (friend speidgames: Items n=1 at ~8 s, OFF removed → n=0); **FREEZE ALL** toggle (n=1 past 3 s, OFF removed → n=0); **GIFT 20 EACH** toggle in `L_Map_Desert` (20 each at 2 friends, auto-repeats every 5 s, OFF stops; one auto attempt failed cleanly during host level transition). Not tested: 300-pickup cap refusal live, host (non-guest) saloon, and friend-side visual confirmation of persistent freeze (verified via replicated `BP_Manager_Buffs_C.BuffList.Items` count).
- **Actions live-verified as guest across 2026-12-29 sessions:** player list/names in L_Lobby, L_Map_Canyon, L_Map_Desert, L_Map_FarWest; teleport to player, bring, bring-all, launch, spin, heal, auto-heal, revive, auto-revive, bonk, big bonk, gold/souls/uranium/Joker/gift-pack pickups, prop, freeze, clear buffs, low gravity, speed boost, voodoo, shroom, spawn boss (spawner activated `location:ok`) and explosion FX. Host-side use is not separately live-tested; the same functions are Server RPCs on the local PlayerState.
- Auto-revive/heal run while the menu is open or closed (300 ms tick, cheap when both toggles are OFF and no revive is pending).
- `F_RevivePlayer` is a **Server RPC**: call it only on your own PlayerState with the target ghost argument. Calling it on the target's PlayerState is dropped by the engine (`No owning connection for actor ...`).
- Do not treat `isHost` on another player's PlayerState as reliable on a guest: it reads `false` for everyone except the local host. The menu shows your own role (`HOST (server)` / `GUEST (client)`).

### PROPS

- **PROP SPAWNER** with 14 verified/loaded classes: Chair, Rocking Chair, Stool, Mug, Bottle, Skull, Candle, Scarecrow, Book, Bucket, Shovel, Toolbox, Metal Bowl and Clock Train.
- **Navigation** (`<<`, `<`, `>`, `>>`, 10-step jumps) and **SPAWN IN FRONT** — spawns the selected actor 150 cm ahead of your character (+20 Z) through `BP_PlayerState_C.F_SpawnActor_Server` (fallback `F_SpawnActorForLocalClient`). Tracks up to 30 spawned props. Verified in saloon and Woodlands (Chair spawned ahead; map props untouched).
- **QUICK SPAWN** grid for the first 8 props, and **CLEAR SPAWNED PROPS** (destroys only actors spawned by the menu). Verified: spawns removed, original saloon props intact.

### TELEPORT

- **TELEPORT TO LOOK** — traces from your camera along your view (up to 200 m) and teleports your character to a safe landing point (floor/slope + capsule half-height, wall back-off, ceiling offset; 15 m forward fallback if no surface is hit). Verified in saloon (floor/wall/ceiling) and Woodlands (sky fallback landed on ground).
- **Teleport key** — default **J**, rebindable by clicking the **Teleport key: J (click to change)** button and pressing a key. Saved as `teleportKey=` in `config.txt`. Works in normal play and Combat Noclip; if free-camera Noclip is active, teleport moves the free camera and exits Noclip so your character lands at the destination.
- **TELEPORT TO OBJECTIVE** and **TELEPORT TO BOSS** — resolve the active mission's `objective_` / `boss_` class references from `BP_GameState_C.activeMission`, find the live area actor, trace down for a floor-safe landing, and teleport (`F_TeleportPlayer_OwningClient`). Verified in two randomized Woodlands missions (Cryptic Totem/Train and Missile Launcher/Saloon); saloon reports *"No active mission. Enter a mission first."* Other maps are untested.

### SETTINGS

- **MOD HOTKEYS** — rebind Noclip (default N), Combat Noclip toggle (default H) and Teleport-to-Look (default J); the Teleport tab also has a Teleport key button. Changing a key saves `config.txt`.
- **CLEAR ALL HOTKEYS** — unbinds Noclip, Teleport-to-Look and Combat Noclip at once (`noclipKey=none`, `teleportKey=none`, `combatKey=none`) and saves; the Insert/F8 menu keys stay bound. Rebind any key afterwards from SETTINGS.
- **SAVE MOD SETTINGS** — writes the saved mod profile to `config.txt`: all Combat toggles and Movement/Character values, Aim & ESP options, Self Revive, world weather/time/Rainbow Trail, Mission Item Drop Loop settings + active state, PLAYERS team toggles (Auto Revive, Auto Heal, Freeze All, Gift 20 Each, KEEP FROZEN player names), Noclip speed and the three hotkeys.
- **Saved profile loading (v0.5.21):** on startup the mod restores the saved profile and logs `saved mod profile loaded: ...`; pending options apply as soon as a game/mission/friend lobby is ready (for example saved Freeze All, Gift 20 Each and KEEP FROZEN names restore when the matching friend appears; saved Drop Loop ON starts on the next mission under the 300-pickup cap; Aimbot hooks/Self Revive retry until available). A fresh install with no profile keeps defaults (Weapons & Spells Anywhere ON).
- **RESET ALL MOD OPTIONS** — resets every tab (Combat, Aim & ESP, Self Revive, World, Drop Loop, PLAYERS team toggles) to defaults and saves the cleared profile; hotkeys/Noclip speed are preserved.
- **CLIENT-SIDE / CO-OP MOD** note, menu keys, and the version line.

### ABOUT (v0.5.9; current version line v0.5.23)

- **About the mod** — shows **`Version <current>`** (e.g. `Version 0.5.23`) and a short description of Outlaw Menu (14-tab mod menu for Far Far West 0.4.0.2).
- **Links** — GitHub (`github.com/jlaiii/far-far-west-outlaw-menu`), website (`jlaiii.github.io/far-far-west-outlaw-menu`) and author (`jlaiii`).
- **Made with AI** — says plainly that the mod, docs and menu were fully made with AI using **DeepSeek** (DeepSeek Harness, DeepSeek V4.1-Flash) and **OMP** (the coding agent harness), and that this is a test / fun project.
- **Fan-project disclaimer** — not affiliated with Evil Raptor, Fireshine Games, Nexus Mods or DeepSeek; play offline or co-op with friends, only in friends' lobbies online.

![Aimbot tab](docs/site-img/menu-aimbot.webp)

![ESP overlay in a mission](docs/site-img/mission-esp.webp)


---


## How each feature works

### Gold/Souls and resources

Gold and Souls are the same runtime inventory rows the game uses (`moneyGold`, `moneySoul`). Clicking a preset writes the amount, reads it back from the inventory, refreshes the HUD, and calls the game's save API. Resource rows use `moneyBlueprint`, `moneyQuestToken`, `moneyTicket`, `moneyFishCoin` and `moneyJingleBell`. Missing rows are appended to the inventory array. All permanent writes are saloon-only.

### Progress

Hero and weapon XP are stored as raw XP in the inventory (`itemHero`, per-weapon rows); level = `floor(xp / 1000) + 1`, capped by the game at level 100 = 99,000 XP. Weapons: 14 rows (`itemPistol`, `itemQuadCylinder`, `itemShotgun`, `itemLongRanger`, `itemMinigun`, `itemWinchester`, `itemKnuckles`, `itemLasso`, `itemBanjo`, `itemBow`, `itemDualRevolver`, `itemBoomerang`, `itemSheriffStar`, `itemJetpack`). Magic: 6 rows (`itemAcid`, `itemElec`, `itemFire`, `itemVoodoo`, `itemCactus`, `itemIce`).

### Jokers

Direct mode calls the owning-client `F_AddJokerRuntime_Server`, adding the card to the current mission's runtime Joker list. Ground mode calls `F_SpawnJoker_Server` to create a pickup 150 cm ahead. Both are gated to a live mission (`refChallengeManager` present and the pawn is not in the lobby/title screen).

### Aim & ESP

Aim assist computes the angular difference from your view to each eligible target inside the FOV cone, picks a target according to the priority setting, and smoothly rotates your control rotation with `SetControlRotation`. It has **no line-of-sight/wall check**. Target classes are discovered by name: `BP_Enemy_*` classes are enemies; names containing `pig` or `bell` (except `jingle` event bells) are pigs/bells; names containing `gift`/`present` are gifts. Weakspot bones are read from the enemy mesh (`DEF_Head`/`Head`/`DEF_Neck`/`Neck`/`DEF_Jaw`/`Jaw`, with a +50 cm fallback above the actor origin); those bone names were verified only on saloon training targets. Heal-bell targets are skipped when your health percentage is above the Heal Bell HP threshold. **Shoot Smoothing** is used instead of Smoothing while firing/aiming; **Switch Delay** waits before engaging a newly seen target; **Breakaway** pauses assistance briefly when you move your aim away from the assisted rotation. **All Crits** unions every mesh bone into each enemy's `hitCriticalBonesHitmarker` and marks live arrows `isCritical`; **Ricochet Auto-Aim** writes `ricochetsLeft` on live player bullets and calls the game's nearest-enemy ricochet function for bullets already ricocheting.

### World: time of day, weather and atmosphere

The World module finds the live `BP_BlendableAtmosphere_*` actor in your current map, captures its original fields (`rain`, `FogDensity`, `CloudsAlpha`, `sunHeight`, `sunSize`, `directionalLightIntensity`, `directionalLightVolumetricIntensity`, `postProcessTemp`, `StormExtinction`, `fogHeight`, light color and post-process tint), and applies presets by rebuilding from that snapshot, then calling the actor's `F_Update` and `F_UpdateFog` Blueprint functions. Day/Dusk/Night presets use the values probed from the game's own Afternoon/Sunset/Night atmosphere classes; weather layers over the selected time of day (`rain`/`storm` enable the `NS_Rain` effect, which settles one tick later). Changing time or weather never accumulates; **RESTORE ORIGINAL SKY** restores the full snapshot. Verified in saloon and outdoors in Woodlands (day/dusk/night/storm/clear + restore), with `NS_Rain` and light/fog readbacks.

### Props

Props spawn through `BP_PlayerState_C.F_SpawnActor_Server(class, transform, owner, 0)` (fallback `F_SpawnActorForLocalClient`) at your pawn's position + 150 cm horizontal forward and +20 cm Z. New actors are found by diffing `FindAllOf(shortClass)` before/after; unresolved spawns retry for 1 second. Up to 30 props are tracked per world; clearing calls `K2_DestroyActor` only on tracked actors. Verified in saloon and Woodlands; map props were not affected.

### Teleport

Teleport-to-look gets the camera view from `GetPlayerViewPoint`/`PlayerCameraManager`, traces with `KismetSystemLibrary.LineTraceSingle`, and computes a capsule-safe landing point: floor/slope offset by the capsule half-height, ceiling offset by the capsule half-height, wall back-off by capsule radius plus a downward floor trace. A failed/zero hit uses a point 15 m along the view direction (with a downward floor trace). Teleport uses `BP_PlayerState_C.F_TeleportPlayer_OwningClient(point)` with `K2_SetActorLocation` / `F_SetActorLocRot_Server` fallbacks. If free-camera Noclip is active, the free camera is moved to the landing point and Noclip is turned off so the character lands there; in Combat Noclip the real character is moved and stays in flight. Objective/boss teleport reads the active mission's `objective_*` and `boss_*` class references from `BP_GameState_C.activeMission`, finds the matching live `BP_Area_*` actor in the same world, traces down at its XY for a floor-safe landing, and teleports there; if there is no active mission/area it refuses honestly.

### Built-in cheat-menu features

The game's own developer cheat menu (`BP_Manager_Menu_C:F_OpenCheat` / `UI_CheatMenu_C`) was mapped live and its working features are reimplemented directly in Outlaw Menu (no debug menu needed):

| Built-in feature | Where in Outlaw Menu | Verified mechanism / result |
| --- | --- | --- |
| Invincibility toggle | COMBAT → **God Mode** | `BP_PlayerState_C.invincible = true` + heal |
| Refill ammo | COMBAT → **REFILL AMMO** (and **No Reload** toggle) | `F_RefillAllAmmo_OwningClient()`, mag 8/10 → 10/10 |
| Reset spell cooldowns | COMBAT → **RESET SPELL COOLDOWNS** (and **No Spell Cooldown** toggle) | zeroes `cooldownSpellA/B/C`; 89.0 → 0.0; toggle spam verified |
| Enemy AI toggle | COMBAT → **Freeze Enemies** | enemy `CustomTimeDilation = 0.0001` on/off |
| Kill all enemies | COMBAT → **KILL ALL ENEMIES** | `F_DestroyEnemy` on mission enemies |
| Reveal map | WORLD → **REVEAL MAP** | `mapRevealed = true` |
| Start storm | WORLD → **START STORM EVENT / STOP STORM EVENT** | spawns `BP_Event_Storm_C`, `F_AppearStorm()` → `eventRunning=true`; stop fades/removes |
| Teleport to objective / boss | TELEPORT → **TELEPORT TO OBJECTIVE / BOSS** | `activeMission` area class refs + floor-safe landing |
| Finish active quest | MISSION → **FINISH OBJECTIVE** | `BP_GameState_C.F_FinishMainObjective()` → `hasFinishedMainObjective=true` |
| Call extraction | MISSION → **CALL EXTRACTION** | live `BP_TrainExtraction_C.F_ForceTrainExtraction()` |
| Spawn boss | MISSION → **SPAWN BOSS** | live `BP_BossSpawner_C.F_Activate(0, 0.0, pawn)`; new Cryptic enemies spawned |
| Spawn modifier | MISSION → **SPAWN MODIFIER** | `BP_GameState_C.F_SpawnModifier(FName)`; `modifierMirage` verified (`BP_Modifier_Mirage_C`) |
| End Game WIN | MISSION → **END MISSION (WIN)** | `BP_PlayerState_C.F_EndGame_Server()` → `hasFinishedMission=true`, leaderboard |
| Add 10 Uranium | MISSION → **ADD 10 URANIUM** | `BP_GameState_C.F_AddUranium(10)`; `pickedUpUranium` +10 |
| Add disturbance level | MISSION → **ADD DISTURBANCE LEVEL** | `F_AddDisturbanceLevel_Server(1.0)` callable; no visible offline effect (reported honestly) |
| Add Gold/Souls/Tickets/QuestTokens/XP | RESOURCES / PROGRESS | existing presets/add buttons (verified earlier) |
| Max level save / unlock all challenges/difficulties | PROGRESS | Max Hero/Weapons/Magic; **UNLOCK ALL CHALLENGES / DIFFICULTIES** via live `UI_CheatMenu_C` functions + `F_ForceSave` |
| Freecam | MOVEMENT → **NOCLIP** / **COMBAT NOCLIP** | freecam + real-character flying |
| Teleport to objective/boss, lobby shop/list buttons, recordings | not game cheats / already covered | debug/shop/recording tools omitted |

**Not exposed honestly:** **End Game LOSE** (no verified loss function or flag exists on this build), **Reset save file** (destructive; not offered), **Open shader map** (developer visualization tool). **Rotate atmo**, **Open Journal**, shop/list widgets, **Max 4/20 players** and **Upload PGO trace** are debug/recording/lobby tools, not gameplay cheats.

### Self Revive details

Based on Nexus mod 151 **Self Revive** and verified live on 0.4.0.2 (solo Woodlands). **v0.5.8: automatic revive toggle (no prompt window).** The v0.5.0–v0.5.7 YES/NO prompt overlay, Y/N key handling and solo time freeze were removed after user feedback ("Self Revive should be a toggle not a window popup and it should rev if self auto").

- **How it catches death:** in Far Far West a lethal hit does not end the mission immediately. The controller pawn is replaced by `BP_PlayerGhost_C` for a ~5–6 second ghost window before `BP_Leaderboard_C` / `hasFinishedMission=true`. Self Revive polls this state every 50 ms (also accepts a `playerHeal <= 0` lethal state on the mission pawn, looking up a live `BP_PlayerGhost_C` actor if the controller pawn lags) and revives the moment it appears.
- **Automatic revive (v0.5.8):** while **COMBAT → SELF REVIVE: ON**, the revive happens immediately — no overlay, no Y/N keys, no time freeze. A 0.5 s cooldown between revives stops repeat RPCs if the ghost lingers. Works with the menu open or closed.
- **What a revive does:** calls the live ghost's `F_Revive_Server()` (0 args) before the leaderboard opens, restores `playerHeal` to `playerMaxHeal` (the game leaves 25/130) and shield to max, grants 3 seconds of protection (`BP_PlayerState_C.invincible=true`, cleared after 3 s real time unless God Mode holds it), and lets the mission continue. Verified live: new `BP_Player_C`, ghost destroyed, health 130/130, 3 s protection (invincible true → false), mission continues, normal control restored.
- **Co-op:** the 2026-12-29 user session log (matchmade EOS co-op, `solo=false`) shows repeated old-prompt revives (`F_Revive_Server` worked as a client), so the automatic path uses the same RPC. No time freeze is applied — teammates can still revive you.
- **Safety/cleanup:** if the mission already ended (`hasFinishedMission=true`), nothing is revived. Disabling Self Revive or pressing RESET ALL CHEATS clears the protection and the revive counters. `F_TemporaryInvicibility_Server`/`F_TemporaryInvincible` had no effect on this build and are not used; protection uses `invincible`.

### Combat Noclip details

Combat Noclip keeps you controlling your real character (`BP_Player_C`/`BP_Player_Lobby_C`) instead of the free camera:

- **Camera-look 3D flight:** the game's native `Flying` movement only follows view yaw (look pitch did nothing). Outlaw Menu therefore keeps the character's `CharacterMovement.MaxFlySpeed` at **0** while Combat Noclip is active (neutralizing the game's own yaw-only input) and translates the pawn along the **live camera look vector** with smoothed velocity:
  - **Frame-synchronized (v0.5.3):** the translation runs on UE4SS's frame loop (`LoopInGameThreadAfterFrames(1, ...)`, engine-tick hook) so it updates **once per rendered frame**, and each step uses the game's real frame delta (`UGameplayStatics.GetWorldDeltaSeconds`) so distance per frame matches frame time. Earlier versions used a 16 ms wall-clock timer, which skipped frames on displays/GPUs faster than ~62 FPS and made the character appear to snap forward in bursts. If an install's UE4SS has no frame loop, it falls back to the 16 ms timer. The enable log reports `frameLoop=1` (or `0`) and the disable log reports `updates=`, `avgFrame=`, `maxFrame=` and `driver=`.
  - **W / S** fly forward/backward in the exact direction the camera is looking — look up and W climbs, look down and W descends, look anywhere and W goes there. The applied velocity blends toward the look direction (30/s response) and stops smoothly on release (36/s), so sweeping the mouse while holding W curves the flight instead of snapping.
  - **A / D** strafe left/right horizontally relative to yaw; diagonal input is normalized to the selected speed.
  - **Space / Left Ctrl** remain explicit world up/down inputs. Combined inputs are normalized to the selected speed.
  - Camera direction comes from `PlayerCameraManager:GetCameraRotation()` (fallback `Controller:GetControlRotation()`).
- On enable it saves the character's movement/collision/jump state, `StopMovementImmediately()`, sets `MaxFlySpeed = 0`, `BrakingDecelerationFlying = 2048`, **zeroes `JumpZVelocity`, `GravityScale` and `JumpMaxCount`** so the game's jump key cannot switch to Falling while collision is off, disables capsule and actor collision, and calls `CharacterMovement:SetMovementMode(5, 0)` (Flying) once. Log line includes `cameraFlight=1`.
- Your weapon, spells, ammo, HUD and mouse look remain the normal game systems. Verified in Woodlands (previous releases; same movement/collision setup): LMB fired, Q cast a spell, R boosted speed. Combat flight does not use `MaxFlySpeed` for motion — the effective flight speed is `normal walk speed × Noclip preset × R boost` (5× = 3025, 8× = 4840, R = 2×) driven by the camera-flight translator.
- Live-tested in the saloon (v0.5.1): camera pitch +45° and −45° with W moved equal horizontal/Z components (±4396 cm and ±3483 cm paired deltas); foreground **W** at pitch 30°/yaw 90° moved 2724 cm along exactly `(0, cos30°, sin30°)`; foreground **D/A** strafed +Y/−Y with X unchanged; **Space** climbed and restored Flying; teleport while flying reset velocity and stayed in flight; boost/presets updated speed; OFF restored `MaxFlySpeed=600`, `Braking=0`, `GravityScale=1.25`, collision `3/true`, and Walking (the `JumpZVelocity`/`JumpMaxCount` restore path is unchanged from v0.5.0, where normal jumping was verified).
- Live-tested in the saloon (v0.5.3): at ~75 FPS the flight update ran **once per rendered frame** (151 updates in 2.01 s = 75.3/s vs engine 75.6 FPS, ratio 1.00; repeated 114 updates in 1.50 s = 75.9/s, ratio 1.00, including with the menu closed), `driver=frame`, `dt=engine`; forward flight for 3.68 s at 3025 cm/s moved 11,115.7 cm along +X with Y/Z unchanged and velocity exactly `(3025, 0, 0)`; boost/preset (3025 → 6050 → 9680 → 4840 → 3025) and teleport-while-flying still worked; OFF logged `updates=3411 avgFrame=13.19ms maxFrame=18.14ms driver=frame` and restored MovementMode 1, `MaxFlySpeed=600`, `Braking=0`, `GravityScale=1.25`, capsule collision 3 and actor collision.
- The selected Noclip speed preset applies live (e.g. 8× → 4840, R → 9680); changing the preset while active updates the flight speed immediately. `Teleport to Look` while flying resets the smoothed velocity so you stop at the destination.
- On disable, collision is restored first, then `JumpZVelocity` (840), `GravityScale` (1.25), `JumpMaxCount` (1), `MaxFlySpeed`, `BrakingDecelerationFlying`, and `SetMovementMode(Walking)` + `StopMovementImmediately()`. Normal jumping works again. Leaving the level/pawn becoming invalid clears Combat Noclip state safely.
- Toggle Combat Noclip with the **H** hotkey (default; rebindable in **SETTINGS → Noclip & Combat Hotkeys**) or the MOVEMENT button.
- Enabling one Noclip mode while the other is active switches modes automatically (free-camera → Combat or Combat → free-camera).
- Caveat: flight translation is applied locally each frame (offline or co-op with friends). Vertical Space/Left Ctrl speed equals the selected flight speed, so use lower presets for fine vertical movement.

### Noclip details

Free-camera Noclip uses the game's own `BP_Freecam_C` pawn and its normal mouse/keyboard controls; the mod does not replace the player's movement component or patch executable code. (Combat Noclip is the separate character-flying mode described above.)

- On enable, the camera is spawned at your current camera position, **100 cm forward**, with the same rotation. This avoids starting inside your character mesh.
- The freecam camera's post-processing is disabled for a clear image.
- **Camera FOV:** on enable, the freecam adopts the player camera's current FOV (110° in the tested saloon) instead of the game's 90° freecam FOV. On exit, the mod holds the player camera at that FOV and focal length through the game's return transition. This removes the game's 40°→90° entry ease and 90°→110° exit ease, so toggling Noclip no longer zooms.
- **Default flight speed:** when Noclip is enabled, the mod measures your character's normal walking speed (`CharacterMovement.MaxWalkSpeed`, **605** in the tested lobby) and sets the freecam's `MoveSpeed` to the selected speed preset times that value. Presets are **5× (default, 3,025), 6×, 8×, 10×, 12×, 15×**; the chosen preset is saved as `noclipSpeed=` in `config.txt` and also applies to Combat Noclip. If the speed cannot be measured, it falls back to the preset times the freecam's normal 600. Changing the preset while Noclip/Combat Noclip is active updates the live speed immediately.
- **Boost:** hold **R** while flying to double the current flight speed (e.g. 3,025 → 6,050 at 5×; 9,075 → 18,150 at 15×) and release R to restore it. The game's scroll wheel can still change the free-camera speed; the boost works from the current value. **Shift** is not used by the mod because the game's own freecam binds Shift to descending.
- On disable, the freecam is removed and normal character control and HUD return. The character is placed at the freecam's current position and facing, so you stay wherever you flew. If you exit while the camera is inside geometry or outside the map, your character will be there, so fly back to a safe spot before turning Noclip off.
- Noclip is "active" only while the game actually has your controller possessing the freecam, so the toggle flips back immediately on exit and can be switched straight on again.
- Note: exiting free-camera Noclip in the saloon can make the game replace `BP_Player_Lobby_C` with `BP_Player_C`; if the lobby mission prompt does not respond afterward, re-enter the saloon or relaunch the game before starting a mission. Combat Noclip does not use the free camera.

### Noclip, Combat Noclip and Teleport hotkeys

**N** (Noclip), **H** (Combat Noclip toggle) and **J** (Teleport to look) are bound out of the box. Pressing them works without opening the menu wherever the feature is allowed (offline games and co-op with friends). **SETTINGS → CLEAR ALL HOTKEYS** unbinds all three and saves `none`; the Insert/F8 menu keys always stay bound.

To change a key:

1. Open the menu (**Insert** or **F8**).
2. On the **SETTINGS** tab click **Noclip key**, **Combat Noclip toggle key** or **Teleport-to-Look key** (the Teleport tab also has a Teleport key button).
3. The button changes to **Press a key... (click to cancel)**. Press the key you want.
4. The button updates and the menu confirms `Noclip key set to <key>. Saved.` / `Combat Noclip toggle key set to <key>. Saved.` / `Teleport key set to <key>. Saved.`
5. Click anywhere in the menu while it is waiting to cancel without changing the key. Binding a key already used by another hotkey is rejected with a message.

Supported keys:

- Letters **A–Z**, except **W A S D** (flight movement) and **R** (speed boost)
- **F1–F7**
- **Delete**, **Home**, **End**, **Page Up**, **Page Down**

**F8/Insert** are the menu keys, **F9/F10** are the UE4SS developer-console keys used by the bundled UE4SS mods, and **F11/F12** are commonly fullscreen/screenshot keys, so they are not offered as hotkeys.

All hotkey bindings and the Noclip speed preset are stored in `ue4ss\Mods\OutlawMenu\config.txt`:

```ini
# Outlaw Menu settings
noclipKey=N
noclipSpeed=10
teleportKey=J
combatKey=H
profileVersion=1
cheats.toggles.god=1
cheats.values.runSpeed=1.5
aim.esp=1
aim.fov=25
aim.mode=ALWAYS
selfRevive.enabled=1
drop.active=0
drop.interval=0.4
drop.amount=5
drop.gold=1
drop.souls=1
players.autoRevive=1
players.freezeAll=1
players.freezeHoldNames.1=%D0%90...
players.giftAll=1
world.weather=rain
world.timeOfDay=dusk
```

The file is created the first time you change a key/speed preset or press **SAVE MOD SETTINGS**. You can also edit it while the game is closed: supported key ids include `N`, `H`, `J`, `K`, `F3` (or `none` to leave a hotkey unbound); `noclipSpeed` must be a valid preset (5/6/8/10/12/15). Strings are percent-encoded (`%XX`) and `players.freezeHoldNames.N` stores one player name per index. Delete the file, or put unsupported values in it, to go back to defaults **N / J / H / 5×** (and no saved profile). Existing v0.5.20-and-older configs without `profileVersion`/sections still load their hotkeys and start with default toggles until you press SAVE MOD SETTINGS.

## Startup loaded toast (v0.5.22)

When the game boots, Outlaw Menu shows a small click-through toast at the bottom-left (`x=24`, `y=viewportHeight-210`, 372×66 panel with gold accent) reading **`OUTLAW MENU v<version> LOADED`** and `Mod menu ready - press INSERT or F8 to open`. It appears as soon as a PlayerController/world exists at boot (it is visible on the boot notice/title screen), stays **15 seconds**, then disappears (logs `startup toast shown: ...` and `startup toast hidden after 15 s`). It uses its own passive CanvasView (HitTestInvisible, zOrder 9950) so it never blocks clicks or gameplay and sits below the main menu (9960).

## Notes and limitations

- Built and verified for the game build listed above. Future Far Far West patches can change internal property names, functions, or HUD widgets, and may break the mod.
- Values are local/client-side. In a multiplayer session, only your local view is guaranteed to change; other clients and server-side checks may disagree.
- **Stats Cap +60** was toggled and its refresh hook registered, but the live `UI_Equipment_Item_C` patch/label was not exercised (the saloon upgrade menu was not opened).
- **God Mode (v0.5.10):** works offline and in online co-op (host or guest). In your own hosted/offline session `invincible=true` + health/shield top-up block normal enemy damage (verified in Woodlands with a boss and enemies attacking: health held at 130/130 for 47 s with God Mode ON, then died within ~13 s once OFF). As a guest the host owns damage, so Self Revive auto-revives lethal hits while God Mode is ON. The game's forced-death RPC (`F_RequestDeath_Client`) bypasses `invincible` — not a normal-damage test. Other cheats that rely on local state may still be ineffective as a guest.
- **Rapid Fire** was verified live on the Woodlands mission Winchester (rifle). It caps `fireRate` at 0.07 s (~14 shots/sec) using the game's own fire loop, so it still consumes ammo and reloads normally (use **No Reload** or **Infinite Ammo** to spray endlessly). Shotguns, bows, melee and other weapon types were not individually tested; calling the weapon's shoot function from Lua bypassed the delay (~23 shots/sec) and is intentionally not used so the game cannot be overwhelmed. The toggle is available in the saloon but only applies once a mission weapon is equipped (`canUseWeapons=true`).
- **Infinite Ammo** was verified live on the Woodlands mission Winchester: the ammo fields live in `S_PlayerRuntimeStats.datasWepA/B` (`S_ItemDatas`) and are pinned to their max on the ~16 ms fast tick, with the game's native `F_RefillAllAmmo_OwningClient` also called on the 150 ms tick. It does not remove the game's reload action or alter fire rate; it keeps the magazine/reserve at max so you never need to reload. Other weapon types were not individually tested (they share the same two ammo slots).
- **Jump Height** now reaches x30 (`JumpZVelocity` 840 → 25,200 at x30, verified in the saloon; reset returns to 840). Extreme values throw you far above/outside the map and the fall can kill you.
- **Joker GROUND pickup** was not performed; only the dropped pickup actor was verified.
- **Stat Points**, **Joker Slots** and **Prestige** cannot be edited on 0.4.0.2 (no verified field/key); buttons report unavailable and prestige rows are hidden. **Giant Heads** reports unavailable because this build exposes no bone-scale setter; it is not faked.
- **Bow Homing** reports unavailable because the probe found no writable arrow velocity/direction property on 0.4.0.2. **All Crits** expands enemy hit-critical bone lists (verified saloon 6→9, mission enemy 6→54, restored) and marks arrows `isCritical`; the actual crit damage/arrow effect was not damage-tested. **Ricochet Auto-Aim** writes `ricochetsLeft` on live bullets (verified 0→2→0) and calls the game's ricochet function when a bullet is already ricocheting; an in-flight bounce on an enemy was not observed.
- **Damage** multiplier writes `damageBonusPercent` on live pooled bullets (verified 1.0→1.5→1.0); actual damage numbers against enemies were not measured. **Rainbow Trail** is a `bulletColor` tint approximation (no ribbon/trail class exists); 178 pooled bullets were tinted and restored, but the visual trail effect was not confirmed.
- **FOV** is re-applied every 16 ms to counter the game's ease back to 110°. Saloon readback held 90–92° for a 90° setting; a mission readback at +3.4 s showed 94.5° though the visual zoom was confirmed. **Third Person Dist** writes `emoteArmLenght`; use with the **THIRD PERSON** toggle on CHARACTER.
- **Combat Noclip** was verified in the saloon and Woodlands: flight (`MovementMode=5`), collision off, speed presets/boost, W flight, LMB firing, Q spell cast, Space/Left Ctrl vertical movement, teleport during flight, and clean restore. **Jump/fall-through bug fixed:** `JumpZVelocity`, `GravityScale` and `JumpMaxCount` are zeroed while flying; rapid/held Space tests produced zero drop and MovementMode stayed 5, and all fields (840 / 1.25 / 1) plus normal jumping restored on OFF. A brief Falling→Flying restore can still be logged once when the game's jump path runs, but GravityScale=0 prevents any fall and it recovers within one tick. Vertical speed equals flight speed (fast at high presets). Use offline/own-hosted sessions.
- **Teleport** was verified in saloon (look targets floor/wall/ceiling) and Woodlands (objective/boss + sky fallback). Other maps besides Woodlands are untested; objective/boss targets come from the active mission area classes at runtime. Exiting free-camera Noclip in the saloon can replace `BP_Player_Lobby_C` with `BP_Player_C`; if the mission prompt then fails, re-enter the saloon or relaunch.
- **Built-in cheat-menu features:** verified live in Woodlands/saloon — Finish Objective (`hasFinishedMainObjective=true`), Call Extraction (`BP_TrainExtraction_C` including streamed objective sublevel), Spawn Boss (`BP_BossSpawner_C.F_Activate`, new Cryptic enemies), Spawn Modifier (`modifierMirage` verified; only loaded modifier name discovered on this build, dynamic discovery of other `BP_Modifier_*` classes is implemented), Add 10 Uranium, Start/Stop Storm Event (spawn, `eventRunning=true`, stops/cleans), Reveal Map, End Mission WIN (leaderboard), Return to Saloon, Unlock All Challenges/Difficulties (save writes; backups restored after test), Refill Ammo, Reset Spell Cooldowns, No Spell Cooldown spam, Freeze Enemies, God Mode, Kill All, Teleport Objective/Boss. **Add Disturbance Level** calls the game function but showed no visible effect offline (reported honestly). **End Game LOSE** has no verified loss function/flag, **Reset Save File** is destructive and omitted, and **Open Shader Map** is a developer tool omitted. Lobby shop/journal/list/recording/debug buttons are not gameplay cheats.
- **Self Revive (v0.5.8):** automatic when the COMBAT toggle is ON (no prompt window, no Y/N keys, no solo time freeze). Verified solo in Woodlands: auto-revived 40 ms after a forced death, health restored to 130/130, 3 s protection applied and cleared (`invincible` true → false), mission continued; also auto-revived a real enemy kill (boss active). Co-op as a client was observed working in the 2026-12-29 user session log (old prompt build); the automatic build was not re-tested in a second live client. Self Revive is a COMBAT toggle, off by default. A failed revive is not retried every tick (logged via `lastError`).
- Aimbot has no line-of-sight check. Special-class target filters (pigs/bells/gifts) were not observed live in the saloon; weakspot bones were verified for saloon training targets only. In the latest mission run no enemy was inside the aim FOV at the objective/boss areas, so HOLD `targetName` stayed nil; toggles, params and previous v0.2.0 HOLD/ALWAYS mission behavior were retained.
- Mission testing covered **Woodlands (Easy), offline** only. Other maps, ground-pickup, multiplayer clients and the 760×560 minimum window layout (not visually resized; 14 tabs verified at 2560×1440 in v0.5.11) are untested. The ABOUT tab (v0.5.9) is text and links only. A transient benign log line `[Aimbot] class discovery failed: nil` can appear while ESP is enabled during mission travel; it self-corrects on the next class refresh.
- Prop spawning/clearing worked in saloon and Woodlands; the 30-prop cap and multiplayer replication were not exercised. Weather/time presets were verified in saloon and Woodlands with visual screenshots and readbacks; other maps were not tested. Storm Event was tested in Woodlands; saloon honestly says enter a mission first.
- The menu language is English only (no RU toggle).
- Gold and Souls can only be set to the four preset amounts shown in the menu (10K, 100K, 1M, 999M); there is no custom-amount entry.
- The menu was exercised with real mouse clicks and keyboard input as well as programmatically. Because UE4SS script hooks on Blueprint functions did not fire under the tested 0.4.0.2 signature set, button clicks are routed by the mod itself from a native left-mouse key binding. The game window must be the active window for mouse/keyboard input, as usual.
- Do not use this to interfere with other players' sessions. This project is not affiliated with Evil Raptor, Fireshine Games, or Nexus Mods.

## Troubleshooting

- **Menu stays open / glitches after the host starts a mission or another level change (fixed v0.5.18):** the game's `PlayerController` survives a lobby → mission transition, and UMG host widgets created with `WidgetBlueprintLibrary.Create(controller, class, controller)` are owned by it. The old renderer discarded its reference on a world change without calling `SetVisibility`/`RemoveFromParent` (`Renderer:hide(abandon=true)` skipped cleanup), so the old menu overlay remained on screen and could not be closed by `DETACH`/Close. v0.5.18 always hides + removes a valid host even when abandoning a stale world, and `updateVisible` detects `renderer:isCurrent() == false` (controller/world changed), logs `world/controller changed while menu open: menu closed`, closes the menu, clears cursor capture and calls `renderer:discard(true)` (which also releases the shared input lock via `MousePanel:hide(true)`). Verified live 2026-12-29 05:37:56 as guest: host started a mission with the menu open → log line present, no leftover overlay in screenshot, menu reopened/closed cleanly afterward.
- **Crash diagnostics (v0.5.17):** every `[OutlawMenu]` log line is appended to `ue4ss\Mods\OutlawMenu\actions.log` (no timestamp; each launch rotates it to `actions-prev.log`). On startup the mod looks for the newest `ue4ss\crash_*.dmp` (`dir /b /o-d` through `io.popen`) and compares its name with `ue4ss\Mods\OutlawMenu\last-crash.txt`. A newer dump logs `CRASH: previous session left a UE4SS crash dump: <file>` followed by `CRASH: last Outlaw Menu activity before crash (25 lines):` and the tail of `actions-prev.log`. Without a new dump it logs `journal: no new UE4SS crash dump since previous launch (latest ...)`. The journal, `actions-prev.log` and `last-crash.txt` are runtime files and are never packaged in release archives. UE4SS writes `crash_*.dmp` next to `UE4SS.dll` (`ue4ss\`), so include that file plus the `CRASH:` lines when reporting crashes. **The 2026-12-29 05:12 crash dump** (38 MB, access violation `0xc0000005` at `UE4SS.dll+0xc77550`, inside the Lua table lookup path, 1.4 s after spawning a Joker) occurred after 14 gift-all clicks (~840 pickups), two boss spawns, and with infinite ammo / no spell CD / rapid fire / infinite dash / auto heal / auto revive / self revive active; the earlier 03:54 / 04:21 dumps were also inside UE4SS's Lua runtime. **The 2026-12-29 06:23:56 crash dump** hit the identical `UE4SS.dll+0xc77550` Lua-table fault. That session had `giftAll` auto waiting at **506 pickup actors**, then the Mission Item Drop Loop was set to all three items × 10 every 0.30 s and spawned **810 pickups in 8 seconds**, followed by Self Revive firing 17 times in ~8 s on a ghost (auto revived #69–#85) and several Movement slider adjustments before the crash. v0.5.20 adds the DropLoop 300-pickup cap and pauses Self Revive after 3 attempts on the same ghost or 5 revives in 3 s, to cut these triggers; it does not repair UE4SS itself. The new crash journal reported the prior crash's last 25 actions correctly on the next launch.
- **Menu does not appear:** run `DIAGNOSE-OUTLAW-MENU.bat` first and read `Desktop\OutlawMenu-Diagnostics.txt`. Check that `ue4ss\Mods\OutlawMenu` exists, that UE4SS loaded successfully in `ue4ss\UE4SS.log`, and that the game is the 0.4.0.2 / CL 5353 build. The log should contain `Outlaw Menu v0.5.23 loaded: 14 tabs, mod options, self revive, progress, jokers, aimbot, world, mission controls, players, teleport, combat noclip ready.` and `menu key bound: Insert`. If the doctor reports missing `dwmapi.dll`, `UE4SS.dll`, settings or signatures, use the **WithUE4SS** ZIP and run `INSTALL-OUTLAW-MENU.bat`.
- **Clicking fast / rapid menu clicks crashed the game (fixed v0.5.23):** the old click path called `handleAction` and a full `renderMenu()` synchronously from every left-click callback; a rapid burst could run many heavy action/render callbacks in one frame and hit a UE4SS Lua runtime access violation. v0.5.23 ignores clicks closer than **0.20 s**, prevents re-entrant actions, coalesces redraws onto the 33 ms tick and debounces the Insert/F8 menu keys. Startup logs `menu input guard: 0.20 s click debounce, coalesced render`; ignored bursts log `menu click ignored: 0.20 s guard active (N ignored total)` (throttled to every 2 s). If the menu feels slow to respond after spam-clicking, wait 0.2 s between clicks; normal clicking is unaffected.
- **Removed from an online session / "The ban hammer has spoken!" / "Connection Lost" while using the drop loop:** that is the game removing your client from someone else's online lobby, not a mod crash (the Far Far West game log shows `kick_received` and `ConnectionLost`; no crash dump is written). The Mission Item Drop Loop spawns pickups with Server RPCs and is meant for offline play or co-op with friends in your own/friends' lobbies only — do not use it in a random matchmade lobby. Since v0.5.10 guests can use it with friends (a small friends-only note sits in SETTINGS); the rest of the mod options follow the same friends-only rule.
- **Installer did not find the game / failed:** make sure you extracted the whole ZIP (including `INSTALL-OUTLAW-MENU.bat`, `DIAGNOSE-OUTLAW-MENU.bat`, `install-outlaw-menu.ps1` and `ue4ss`), then double-click `INSTALL-OUTLAW-MENU.bat` again. If automatic detection fails, pick your Far Far West folder in the folder window or paste the Win64 folder path (the folder containing `FarFarWest-Win64-Shipping.exe`) when prompted. Previous files are backed up in `Win64\OutlawMenu-Backups\`; details are written to `%TEMP%\OutlawMenu-Install.log`. **"Illegal characters in path"** is an old v0.5.7–v0.5.22 installer bug during UAC elevation (trailing backslash escaped the quote) — use the v0.5.23 installer. **"UE4SS is not installed"** means you downloaded the ModOnly archive without existing UE4SS — use the WithUE4SS archive instead.
- **The game updated / mod stopped working:** Outlaw Menu targets Far Far West **0.4.0.2 (CL 5353)**. Run `DIAGNOSE-OUTLAW-MENU.bat`; if it reports a different game build, the game likely updated and the loader/signatures need a matching mod update. If the doctor shows UE4SS + OutlawMenu files present and `Outlaw Menu loaded` in `UE4SS.log` but the menu still does not open, send `ue4ss\UE4SS.log` and `Desktop\OutlawMenu-Diagnostics.txt` with your report.
- **Antivirus / Windows Defender or Vortex install failed:** Windows Defender may quarantine `dwmapi.dll` / `ue4ss\UE4SS.dll` (required UE4SS loader files) or block them; restore/allow them and add the game's `Win64` folder as an exclusion, then run `INSTALL-OUTLAW-MENU.bat` again. Do not install with Vortex on Nexus — choose **Manual Download**, extract the ZIP, and run `INSTALL-OUTLAW-MENU.bat`; this mod is a folder + loader, not a Vortex-managed archive.
- **Self Revive does nothing / I still die:** make sure **COMBAT → SELF REVIVE: ON**. v0.5.8+ revives automatically — there is no YES/NO prompt or Y/N keys any more. It only triggers in a mission before the DEFEAT leaderboard opens (`hasFinishedMission=false`); if the mission already ended, revive is no longer possible by design.
- **Using the mod in someone else's lobby:** it works in co-op as a guest (v0.5.10), but use it only with friends in friends' lobbies. As a guest, God Mode + Self Revive keep you alive via local health top-ups and auto-revive; the host still owns damage.
- **Combat Noclip jump still drops me:** make sure you are on v0.4.0+ (character fields `JumpZVelocity=0`, `GravityScale=0` while active); logs show `[Noclip] combat noclip ON ... mode=5 collision=0/true ... cameraFlight=1 frameLoop=1`. Pressing Space is vertical up only; normal jump returns when COMBAT NOCLIP is switched off. If the game window is not focused, keys do nothing.
- **Combat Noclip feels jittery / snaps in bursts:** make sure you are on **v0.5.3+** — the `[Noclip] combat noclip ON` log line should end with `frameLoop=1`, and startup should log `combat noclip driver: per-frame engine tick loop`. Earlier versions moved the character on a 16 ms timer and skipped frames above ~62 FPS. If your log says `frameLoop=0` or `16 ms fallback loop`, your UE4SS build lacks the frame-based loop.
- **Combat Noclip W does not go up/down where I look:** make sure you are on **v0.5.1+** (`cameraFlight=1` in the `[Noclip] combat noclip ON` log line). Older 0.5.0 used the game's native Flying input, which ignores camera pitch. In v0.5.1+ W/S follow the full 3D camera look direction (up/down included), A/D strafe, and Space/Left Ctrl remain direct vertical controls. Flight moves the local character directly, so play offline or co-op with friends.
- **Progress/resources buttons disabled:** enter the saloon (`L_Lobby`) in a game session (offline or co-op with friends). Permanent progress/resource edits, Stats Cap +60 and the non-Gold/Souls resource buttons are saloon-only; Joker spawning is mission-only.
- **Aimbot does nothing in the saloon:** the lobby has no usable weapon (`canUseWeapons = false`); aim assist requires a mission/usable weapon.
- **Noclip button is disabled:** enter a game or session (offline or co-op with friends) and wait for your character to load. Noclip is disabled on the title screen.
- **Menu opens but Noclip does not start:** look for `[Noclip] spawn requested` or `[Noclip] spawn failed` in `UE4SS.log`. Make sure you are the local player in a loaded game session. For Combat Noclip look for `[Noclip] combat noclip ON ... mode=5 collision=0/true`; if it does not start, make sure you are not on the title screen and try again after the pawn loads.
- **Teleport does nothing / lands oddly:** look for `[Teleport]` lines in `UE4SS.log` (trace hit, landing, area actor). Objective/boss teleport only works in an active mission; in the saloon it reports `No active mission. Enter a mission first.` Teleport-to-look exits free-camera Noclip at the destination by design; Combat Noclip stays active.
- **Teleport key or Noclip key does nothing:** all hotkeys work only while the game window is active, and the pressed key must match `config.txt` (`teleportKey` default J, `noclipKey` default N, `combatKey` default H). If `config.txt` has `none` (for example after **CLEAR ALL HOTKEYS**), press a key on the SETTINGS tab to bind one again. If the menu is waiting for a key rebind, press Escape or click to cancel first. Combat Noclip toggled off with **H** or the MOVEMENT button logs `combat noclip off`.
- **Mission prompt stops responding after freecam Noclip:** exiting free-camera Noclip in the saloon can swap the lobby pawn class; re-enter the saloon or relaunch the game. Combat Noclip and teleport in Combat Noclip do not use the free camera.
- **Values do not stay changed:** wait for the game to autosave or save normally; the mod also issues the game's save call. Back up saves before testing.
- **Game updated:** the mod may no longer match the game. Check for a newer Outlaw Menu release; do not use an outdated build on a changed game executable.

## Save safety

Back up `%LOCALAPPDATA%\FarFarWest\Saved\SaveGames` before changing values. The mod writes into the game's own inventory/save and calls the game's save function; a save backup is the reliable way to undo permanent edits. In the reference test save the original values were: Gold **9,999,999**, Souls **9,999,999**, Blueprints 3, Quest Tokens 4, Jingle Bells 116, Hero level 50 (49,250 XP), and 118 inventory rows.

## Screenshots

### Every tab (captured live at 2560×1440)

| File | Tab |
| --- | --- |
| `screenshots/tab-resources.jpg` | **RESOURCES** - Gold/Souls + other resources |
| `screenshots/tab-progress.jpg` | **PROGRESS** - hero/weapons/magic, Stats Cap +60, Save Unlocks |
| `screenshots/tab-jokers.jpg` | **JOKERS** - 153-Joker browser and spawner |
| `screenshots/tab-combat.jpg` | **COMBAT** - God Mode, Infinite Dash, No Reload, Infinite Ammo, No Recoil, Rapid Fire, No Spell Cooldown, Freeze Enemies, Self Revive; Kill All, Heal, Refill Ammo, Reset Spell Cooldowns |
| `screenshots/tab-aimbot.jpg` | **AIM & ESP** - aim assist, sliders, crit/ricochet toggles, filters |
| `screenshots/tab-movement.jpg` | **MOVEMENT** - Noclip presets, Combat Noclip, Run Speed, Jump Height, Low Gravity, Slow Motion, You at Normal Speed |
| `screenshots/tab-character.jpg` | **CHARACTER** - Third Person/Dist, FOV, Damage, Player Size, Giant Heads, Rainbow Trail |
| `screenshots/tab-world.jpg` | **WORLD** - Time of Day, Weather, Restore Sky, Reveal Map, Storm Event |
| `screenshots/tab-mission.jpg` | **MISSION** - Finish Objective, Call Extraction, Spawn Boss/Modifier, End Mission, Uranium, Disturbance, Return to Saloon, and the **Mission Item Drop Loop** (Gold / Souls / Uranium) |
| `screenshots/tab-props.jpg` | **PROPS** - 14-prop spawner, quick spawn, clear |
| `screenshots/tab-teleport.jpg` | **TELEPORT** - Teleport to Look/J (rebindable), Objective, Boss |
| `screenshots/tab-settings.jpg` | **SETTINGS** (v0.5.21 layout: MOD HOTKEYS, SAVE & LOAD MOD PROFILE, CLEAR ALL HOTKEYS, RESET ALL MOD OPTIONS) |
| `screenshots/tab-about.jpg` | **ABOUT** (v0.5.9) - mod summary, GitHub + website links, author jlaiii, made-with-AI note, disclaimer |

### Feature screenshots

| File | Shows |
| --- | --- |
| `screenshots/menu-resources-tickets.jpg` | XP Tickets added with the HUD refreshed to 100 XP TICKETS |
| `screenshots/mission-esp.jpg` | ESP overlay in a Woodlands mission |
| `screenshots/props-spawned.jpg` | Props spawned in front of the player in the saloon |
| `screenshots/combat-noclip-flight.jpg` | Combat Noclip flying as the real character with HUD and weapon visible |
| `screenshots/combat-noclip-mission.jpg` | Combat Noclip active in a Woodlands mission |
| `screenshots/teleport-objective.jpg` | Teleport to objective in Woodlands |
| `screenshots/teleport-boss.jpg` | Teleport to boss area in Woodlands |
| `screenshots/mission-day.jpg` | Time of Day: Day (outdoor Woodlands) |
| `screenshots/mission-dusk.jpg` | Time of Day: Dusk (outdoor Woodlands) |
| `screenshots/mission-night.jpg` | Time of Day: Night (outdoor Woodlands) |
| `screenshots/weather-rain.jpg` | Weather: Rain (saloon) |
| `screenshots/mission-storm.jpg` | Weather: Storm at Night (outdoor Woodlands) |
| `screenshots/mission-fov90.jpg` | FOV 90° in a Woodlands mission |
| `screenshots/menu-thirdperson.jpg` | 3rd Person enabled (older v0.2.0 capture; v0.4.0 toggle is on CHARACTER) |
| `screenshots/menu-hud-sync.jpg` | v0.1.0 Gold preset and HUD sync |
| `screenshots/menu-noclip-on.jpg` | Noclip active with the menu open (v0.1.0) |
| `screenshots/noclip-freecam.jpg` | Noclip freecam view (v0.1.0) |

All 12 `tab-*.jpg` screenshots were re-captured live at 2560×1440 from the v0.5.6 build. In v0.5.7 only the **MISSION** tab changed (new Mission Item Drop Loop panel), so `tab-mission.jpg` was re-captured from the clean v0.5.7 build; the other 11 tab screenshots remain valid because the menu header shows only the game build (`FAR FAR WEST 0.4.0.2`) and no mod version, and the SETTINGS footer no longer shows a version either. In v0.5.8 the COMBAT note text changed (auto Self Revive; God Mode guest reason) but `tab-combat.jpg` was not re-captured — the buttons and layout are unchanged. v0.5.9 adds the **ABOUT** tab (`tab-about.jpg`, captured live from the v0.5.9 dev build); the existing 12 tab screenshots are unchanged apart from the extra tab button in the tab bar. The old `selfrevive-prompt.jpg` screenshot was removed from the repository because the prompt was removed in v0.5.8. Older feature screenshots from earlier versions remain for preserved features.

