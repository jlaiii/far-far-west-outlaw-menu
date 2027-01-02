====================================================================
 OUTLAW MENU v0.5.33  -  Far Far West
 Tested on Far Far West 0.4.0.2 (Steam build 27610343, UE 5.8.4)
====================================================================

 INSTALL IN 3 EASY STEPS - START HERE
 ------------------------------------
 NEW TO MODDING? Use the WithUE4SS archive - it includes everything.
 "ModOnly" is ONLY for players who already have UE4SS installed.
 You do NOT need Vortex. Do NOT copy files by hand.

 STEP 1 - EXTRACT THE WHOLE ZIP FIRST
   On Nexus Mods click "Manual Download" (not Vortex).
   Right-click the downloaded ZIP > "Extract All..." > extract it to a
   normal folder such as Downloads\OutlawMenu.
   Do NOT run anything from inside the ZIP preview window or from the
   Win64 game folder.

 STEP 2 - RUN INSTALL-OUTLAW-MENU.bat
   Open the extracted folder and double-click:
       INSTALL-OUTLAW-MENU.bat
   (START-HERE.txt in the ZIP has the same quick steps.)

   - If Windows asks for administrator permission, click "Yes".
   - If a blue "Windows protected your PC" notice appears, click
     "More info", then "Run anyway".
   - If Far Far West is open, press Enter (or type Y) when the installer
     asks to close it.
   - The installer shows numbered steps 1 of 5 through 5 of 5. When it
     finishes it prints in green:
         SUCCESS! Outlaw Menu v0.5.33 is installed.
     Press Enter to launch Far Far West now (or launch it from Steam).

 STEP 3 - OPEN THE MENU IN GAME
   1. Launch Far Far West from Steam.
   2. Wait for the bottom-left notice:
          OUTLAW MENU v0.5.33 LOADED
   3. Press F8 or Insert to open the menu.

 The installer is automatic and safe:
  - shows whether it is installing WithUE4SS (Recommended) or ModOnly;
  - finds Far Far West from Steam (registry, Steam libraries, running game,
    or a folder picker if needed) - folders with spaces, &, apostrophes,
    brackets or other special characters work;
  - checks the package is complete BEFORE changing any game file;
  - asks before closing the game, and backs up existing ue4ss + dwmapi.dll
    to Win64\OutlawMenu-Backups\<date-time>\;
  - keeps your OutlawMenu\config.txt and any other UE4SS mods, unblocks
    downloaded files, verifies required files, writes a log to
    %TEMP%\OutlawMenu-Install.log, and offers to launch the game;
  - if something fails, tells you the backup path and log location.

 NOT SEEING THE MENU? DOUBLE-CLICK:  DIAGNOSE-OUTLAW-MENU.bat
 -------------------------------------------------------------
 The doctor is read-only. It checks the game build, UE4SS loader, signatures,
 mod files/version, enabled.txt, UE4SS.log and crash dumps, prints [OK]/[FAIL]
 lines, saves Desktop\OutlawMenu-Diagnostics.txt, and builds a ready-to-share
 Desktop\OutlawMenu-Issue-Report-<stamp>.zip (diagnostics, UE4SS + actions
 logs, config.txt, diagnostics-last/prev.txt, latest in-game debug report
 and newest crash dump).
 If it finds a problem, run INSTALL-OUTLAW-MENU.bat again - it repairs and
 updates automatically (backing up first, keeping your settings).
 For in-game issues use SETTINGS -> CAPTURE DEBUG REPORT (.ZIP) and share
 the zip from OutlawMenu\debug-reports\; nothing is uploaded automatically.

 Common fixes:
  - "This folder does not contain the Outlaw Menu package": you ran it from
    inside the ZIP. Extract All first, then run the installer.
  - "UE4SS is not installed": you downloaded the ModOnly file. Download the
    WithUE4SS file (Recommended) instead.
  - Antivirus quarantined dwmapi.dll or ue4ss\UE4SS.dll: allow/restore them
    (or add the Win64 folder as an exclusion) and run the installer again.
  - Downloaded with Vortex: delete it, use Manual Download on Nexus Mods,
    extract the ZIP, and run INSTALL-OUTLAW-MENU.bat.
  - "Illegal characters in path": this was an old installer bug fixed in
    v0.5.23. Make sure you are running the INSTALL-OUTLAW-MENU.bat from
    this extracted v0.5.33 ZIP.
  - Game updated past 0.4.0.2 (CL 5353): check for a newer Outlaw Menu release.
  - If the doctor still reports a problem, share the issue-report ZIP it
    creates on your Desktop (or send UE4SS.log from Win64\ue4ss\ and
    OutlawMenu-Diagnostics.txt).

 Manual install (optional): extract the WithUE4SS ZIP into the Win64 folder
 next to FarFarWest-Win64-Shipping.exe (so dwmapi.dll and ue4ss are there).

WHAT IT IS
----------
A separate in-game tabbed mod menu for Far Far West with 14 organized tabs:
  - RESOURCES: Gold and Souls presets (10K, 100K, 1M, 999M), plus
    Blueprints, Quest Tokens, XP Tickets, Fishcoins and Jingle Bells
    with +100 / +1K / +100K / MAX buttons.
  - PROGRESS: Max Hero Level, equipped weapon Max Level / +1K XP /
    +10K XP, Max All Weapons, Max All Magic; STATS CAP +60; SAVE
    UNLOCKS (Unlock All Challenges / Unlock All Difficulties).
  - JOKERS: browse 153 collectible Jokers and spawn the selected one
    in a mission (DIRECT to the run, or GROUND pickup in front of you).
  - COMBAT: WEAPONS & SPELLS ANYWHERE (ON by default — your gun and spells
    work in the saloon and anywhere; turn it OFF to restore saloon
    restrictions), God Mode, Infinite Dash, No Reload, Infinite Ammo, No Recoil,
    RAPID FIRE, No Spell Cooldown, Freeze Enemies, ENEMIES IGNORE YOU (stops
    enemies detecting/targeting/attacking you; OFF restores them), SELF REVIVE, NO FRIENDLY
    FIRE (ON/OFF host-side player damage guard), EXPLODING HAT (OFF / SMALL
    ripple / NUKE; your Battlecry hat explodes on landing); actions
    Kill All Enemies, Heal to Full, Refill Ammo, Reset Spell Cooldowns.
    RAPID FIRE caps your weapon's shot delay at 0.07 s (about 14 shots
    per second): hold shoot to spray, quick taps fire right away; ammo
    and reloads still work normally (pair with NO RELOAD or INFINITE
    AMMO for endless spray). Restores your weapon's normal rate when
    switched off. INFINITE AMMO keeps your magazine and reserve full
    (ammo is restored between shots, so auto-reload never starts, even
    while holding RAPID FIRE).
    SELF REVIVE (from Nexus mod 151): automatic toggle since v0.5.8 —
    while ON, lethal hits are revived immediately (no prompt, no time
    freeze) with 3 s protection. While GOD MODE is ON, the same
    automatic revive also runs as a co-op safety net for guests.
    God Mode and the Drop Loop work offline and in co-op as host or
    guest (in online games use Outlaw Menu only with friends in their
    lobby; one small note is shown on SETTINGS and ABOUT).
  - AIM & ESP: aim assist (HOLD AIM / ALWAYS), priority, FOV, smoothing,
    shoot smoothing, switch delay, breakaway, heal-bell HP, filters,
    ESP overlay, Auto-pause; MAGIC BULLET (ON/OFF: silently redirects fired
    shots to the nearest enemy inside the Aim FOV, without moving the camera;
    uses the FOV slider); ALL CRITS and RICOCHET AUTO-AIM work; BOW
    HOMING reports unavailable honestly.
  - MOVEMENT: Noclip (free camera) with speed presets 5x (default) / 6x
    / 8x / 10x / 12x / 15x, hold R for 2x boost; COMBAT NOCLIP flies your
    real character with weapons, spells, ammo and HUD active, moving
    smoothly where you look (W/S fly along full look pitch+yaw including
    up/down, A/D strafe, Space up, Left Ctrl down, R 2x boost; jump is
    suppressed while flying so you cannot fall through the ground);
    JETPACK DELUXE (infinite fuel, momentum kept, 4-way WASD air control,
    cruise speed 500-3000 adjustable, default 1500; original Hover Pack
    bytecode extension is not included); Run Speed, Jump Height (now up to
    x30), Low Gravity, Slow Motion, You at Normal Speed.
  - CHARACTER: Third Person toggle + Third Person Dist, Field of View,
    Damage, Player Size, Giant Heads (honestly unavailable), Rainbow
    Trail (bullet color tint approximation).
  - WORLD: Time of Day (Day/Dusk/Night/Default), Weather (Normal/Rain/
    Storm/Fog/Clear), Restore Original Sky, Reveal Map, Start/Stop Storm
    Event.
  - MISSION: built-in menu mission controls: Finish Objective,
    Call Extraction, Spawn Boss, Spawn Modifier, End Mission (Win),
    Add 10 Uranium, Add Disturbance Level, Return to Saloon.
    Plus the MISSION ITEM DROP LOOP: pick GOLD, SOULS and/or URANIUM,
    set "Drop every" 0.10-2.00 s and "Amount per drop" 1-10 (presets
    1/2/5/10), then DROP LOOP: ON. It drops the real in-game pickups on
    the ground around you and the game picks them up (nothing is added
    straight to your totals). Mission only; stops when you leave.
  - PLAYERS (v0.5.14): co-op session player list (names, health, distance).
    Select a friend: TELEPORT TO PLAYER, BRING PLAYER TO ME, HEAL TO FULL,
    REVIVE PLAYER, FREEZE (3s), CLEAR BUFFS, LOW GRAVITY, SPEED BOOST, VOODOO
    CURSE, SHROOM TRIP, LAUNCH UP, SPIN 180, BONK -10, BIG BONK -50, DROP GOLD,
    DROP SOULS, DROP URANIUM, DROP SELECTED JOKER, GIFT PACK (gold+souls+
    uranium+Joker), SPAWN PROP ON PLAYER, SPAWN BOSS ON PLAYER (mission),
    EXPLOSION FX, ATTACH TO PLAYER (stand on the selected friend's head and
    follow them at all times - look around and shoot while attached; click
    DETACH to stop). Team controls: AUTO REVIVE toggle, AUTO HEAL toggle, REVIVE
    ALL, HEAL ALL, BRING ALL TO ME, FREEZE ALL toggle (keeps all friends frozen;
    re-applies every 2.4 s), GIFT 20 EACH ALL toggle (20 Gold + 20 Souls + 20
    Uranium at every friend; ON starts immediately and repeats every 5 s,
    blocked at 300+ pickup actors in the world). Selected-player KEEP FROZEN:
    ON/OFF keeps that friend frozen the same way (OFF removes the frozen buff),
    CLEAR BUFFS ALL. Actions use Server RPCs on your own PlayerState, so the host
    processes them and all players see the result (works as host or guest;
    verified as a guest). Actions are rate-limited so rapid clicks cannot
    flood the host.
   - STABILITY (v0.5.23): rapid menu clicks are protected by a 0.20 s click
     debounce, a re-entrancy guard and coalesced rendering (the menu no longer
     rebuilds synchronously inside every click callback), preventing the
     UE4SS Lua crash from very fast clicking. v0.5.17: actions.log /
     actions-prev.log hold a per-session
    action journal; startup reports a newer ue4ss\crash_*.dmp with the last
   25 journal lines in UE4SS.log. Idle polling was reduced; GIFT 10 EACH ALL
   has a 5 s cooldown and is blocked at 300+ pickup actors in the world.
   v0.5.18: if the host starts a mission (level/world changes) while the menu
   is open, the menu closes itself and removes the old host widget cleanly.
   v0.5.19: Weapons & Spells Anywhere ON by default; Keep Frozen / Freeze All
   toggles; Gift 20 Each All toggle (10 -> 20 each).
   v0.5.20: Drop Loop stops automatically at 300 pickup actors in the world
   (refuses to restart while at/over the cap); Self Revive pauses runaway
   revive loops (same ghost 3 attempts / 5 revives in 3 s).
   v0.5.23: click-spam guard; rewritten one-click installer (fixes "Illegal
   characters in path" on UAC elevation, works with special-character folders,
   detects Steam libraries, folder picker fallback, keeps other UE4SS mods,
   logs to %TEMP%\OutlawMenu-Install.log) and new read-only doctor
   (DIAGNOSE-OUTLAW-MENU.bat -> Desktop\OutlawMenu-Diagnostics.txt).
   v0.5.33: COMBAT gains Explosive Bullets (OFF / SMALL / NUKE - your
   gunshots blast where they land) and Unlimited Jump (jump again in
   mid-air); Noclip starts at your camera with matching FOV/post-process
   and hides your character while flying (no entry pop/zoom); PLAYERS
   friend actions now follow each friend's live pawn so they keep working
   after respawns; MOVEMENT now has a SPAWN JETPACK button beside Jetpack Deluxe.
   v0.5.33: freeze/stutter fixes — 18 background timers merged into 8
   per-cadence loops, the per-frame loop skips disabled features, the
   diagnostics snapshot runs every 10 s with cached states, the open menu
   redraws only when content changes, the startup crash-dump check no longer
   blocks load and the action log keeps one handle open. Resource, Progress
   and Gold/Souls edits write instantly, then the game's own deferred save +
   one HUD refresh run once per burst and are verified (~0.9 s). Click
   backlog guards added; Unrestricted Jokers toggles ~12x faster.
   v0.5.30: stability and input fixes — closing Weapon Shop/native screens no
   longer leaves the cursor visible with dead mouse-look; stale UMG widgets
   rebuild safely after transitions; unsafe engine-wide object iteration and
   new-object notifications were removed; hotkey/hook/loop callbacks are
   guarded; More Enemies scans only loaded actors safely; idle work reduced.
   v0.5.29: UI readability pass — the whole menu now scales up to 1.35x
   (body text ~17.5 px, headers ~20 px, tabs ~15 px at 1440p/1080p) and hit
   boxes scale with it; long notes across all 14 tabs were shortened to
   short captions, header/footer cleaned up, PLAYERS buttons enlarged. No
   features, actions or button IDs changed.
   v0.5.28: fixes from user report — ENEMIES IGNORE YOU now also pauses enemy
   actor ticks and holds the player invincible while ON (OFF/RESET restores
   ticks/targets/types/radii and releases invincibility; God Mode stays
   intact), stopping special Cryptic boss attacks; closing the menu now
   always restores mouse-look/cursor (viewport focus + GameOnly + release
   watchdog).
   v0.5.27: COMBAT -> ENEMIES IGNORE YOU toggle: clears enemy targets and
   target types and zeroes detection radii so enemies stay alive but stop
   detecting, chasing and attacking you; OFF/RESET ALL restores them, and new
   enemies are picked up automatically. Works offline / as session host.
   v0.5.26: runtime diagnostics (FPS, per-module tick times, errors, Lua
   memory, module states in OutlawMenu\diagnostics-last.txt every 5 s);
   crash dumps log the previous diagnostics snapshot as CRASH: DIAG ...;
   Debug Report includes diagnostics.txt and the doctor issue ZIP includes
   diagnostics snapshots. Dev-only fast-iteration tools live in tools/ and
   are not shipped.
    v0.5.25: nine more mods integrated in existing tabs — WEAPON SHOP (F2;
    PROGRESS -> SERVICES), BASICALLY FREE TITLES (PROGRESS -> SERVICES),
    UNRESTRICTED JOKERS (JOKERS), ADS FOV BOOST (AIM & ESP; OFF/-50/-75/-100%),
    AUTO BHOP DASH (MOVEMENT; hold Left Shift, 0.20 s default), SPEEDOMETER
    HUD (CHARACTER; mission-only), AUTO GRABBER (WORLD; chests/ammo/gold ore,
    radius 200-2000)* and MORE ENEMIES (WORLD; x1-x10, host-side),
    MORE PLAYERS (HOST) lobby cap 4/6/8 and DEBUG & ISSUE CAPTURE (SETTINGS;
    in-game report zip). The doctor also saves a ready-to-share
    OutlawMenu-Issue-Report-*.zip on your Desktop.
    * Auto Grabber is mission-only; More Players is our Lua lobby-cap option
    only and does not include Nexus 63's native 5+ mission-objective fixes or
    scaling. All new settings save with SAVE MOD SETTINGS and reset with
    RESET ALL MOD OPTIONS. Credits: WeaponSHOP by MorkBTW (43), Basically Free
    Titles by Chivved (36), Increased Aim FOV by NotOfficeChair (35), Auto
    Grabber by GoldBl4d3 (34), Speedometer by Stormyblade (31), More Enemies
    by Ettokun (29), Unrestricted Jokers by EmoUsedHM01 (24), Auto Bhop Dash
    by dzhorismo (39), More Players inspired by Ettokun (63).
    v0.5.24: imported mod features — MAGIC BULLET, NO FRIENDLY FIRE,
    EXPLODING HAT (OFF / SMALL / NUKE) and JETPACK DELUXE (infinite fuel,
    momentum, 4-way control, cruise speed); all four save in the mod profile.
    Credits: Magic Bullet by 1Stalk, No Friendly Fire by RRaccoonO,
    Jetpack Deluxe by BattleBradley, Exploding Hats by Hahagaming.
    v0.5.22: boot notice toast at bottom-left for 15 s ("OUTLAW MENU
    v0.5.22 LOADED - Mod menu ready - press INSERT or F8 to open") and the
    current mod version shown in the ABOUT tab.
   v0.5.21: SAVE MOD SETTINGS / saved mod profile (toggles, values, aim,
   world, drop loop, team toggles, KEEP FROZEN names, noclip speed and
   hotkeys in config.txt; loaded at startup and re-applied in new games),
   CLEAR ALL HOTKEYS (unbinds Noclip, Teleport and Combat Noclip at once),
   RESET ALL MOD OPTIONS saves the cleared profile, and MOD MENU theming.
  - PROPS: 14-prop spawner with navigation, quick spawn and clear.
  - TELEPORT: Teleport to Look (default key J, rebindable), Teleport to
    Objective and Teleport to Boss in missions.
  - SETTINGS: SAVE MOD SETTINGS (saves current toggles, values, aim/world/
    drop/team settings, noclip speed and hotkeys to config.txt), CLEAR ALL
    HOTKEYS (unbinds Noclip, Teleport-to-Look and Combat Noclip; Insert/F8
    stay bound), Noclip / Combat Noclip / Teleport hotkey rebind, RESET ALL
    MOD OPTIONS (resets everything and saves the cleared profile), and the
    CLIENT-SIDE / CO-OP MOD note.
  - ABOUT: summary, GitHub and website links, author jlaiii, made-with-AI
    note (DeepSeek + OMP) and fan-project disclaimer.
Everything is drawn inside the game. There is no separate desktop app.

IN GAME
-------
  Open or close the menu:      Insert  or  F8
  Change tabs:                 click the 14 tab buttons along the top
  Toggle Noclip directly:      N (default hotkey, works with menu closed)
  Teleport to look directly:   J (default hotkey, rebindable on TELEPORT)
  Free-camera Noclip:          MOVEMENT tab, NOCLIP button; presets
                               5x/6x/8x/10x/12x/15x; hold R for 2x
  Combat Noclip:               H (default toggle hotkey) or MOVEMENT tab,
                               COMBAT NOCLIP button; movement stays W A S D,
                               Space/Left Ctrl, R boost (not rebindable)
  No Spell Cooldown toggle:    COMBAT tab, NO SPELL COOLDOWN: ON
                               (spam Q/E/C spells with no cooldowns)
  Use gun/spells in saloon:    COMBAT tab, WEAPONS & SPELLS ANYWHERE: ON
                               (ON by default; OFF restores saloon limits)
  Self Revive:                 COMBAT tab, SELF REVIVE: ON; automatic
                               — you revive immediately on a lethal hit
                               (3s protection, no prompt, no time freeze)
  Mission Item Drop Loop:      MISSION tab (bottom panel): GOLD / SOULS /
                               URANIUM toggles, Drop every -/+ (0.10-2.00 s),
                               Amount per drop -/+ or 1/2/5/10 presets, then
                               DROP LOOP: ON (mission only; the dropped
                               pickups are collected by the game)
  Players / co-op actions:     PLAYERS tab: click a friend's name, then pick
                               an action on the right; AUTO REVIVE / AUTO HEAL
                               and REVIVE ALL / HEAL ALL / BRING ALL are on the
                               left panel (run while the menu is closed too)
  Change toggle keys:          SETTINGS tab (Noclip and Combat Noclip
                               toggle) / TELEPORT tab (Teleport key),
                               then press the new key
  Reset cheats:                SETTINGS tab, RESET ALL CHEATS

BUILT-IN CHEAT MENU FEATURES INCLUDED
-------------------------------------
The game's developer cheat menu was mapped live and its working
features are in Outlaw Menu categories:
  COMBAT: God Mode (Invincibility), Freeze Enemies (Enemy AI), Kill All
          Enemies, Refill Ammo, Reset Spell Cooldowns, No Spell CD.
  WORLD:  Reveal Map, Start/Stop Storm Event, time/weather.
  MISSION: Finish Objective, Call Extraction, Spawn Boss, Spawn
          Modifier, End Mission (Win), Add 10 Uranium, Add Disturbance
          Level, Return to Saloon.
  PROGRESS: Max Level, Unlock All Challenges, Unlock All Difficulties,
          add resources/XP equivalents.
  TELEPORT: Teleport to Objective / Boss; MOVEMENT: Freecam.
Not included honestly: End Game LOSE (no verified loss function/flag),
Reset Save File (destructive), Open Shader Map (developer tool), and
lobby shop/journal/list/recording/debug buttons (not gameplay cheats).
Add Disturbance Level calls the game function but had no visible effect
offline. Spawn Modifier verifies modifierMirage on this build.

NOCLIP / COMBAT NOCLIP NOTES
----------------------------
- Free-camera Noclip uses the game's own freecam; no zoom when toggled;
  exiting puts your character at the camera's spot and facing. Fly back
  to a safe spot before turning it off if you went through a wall.
- Combat Noclip flies your real character with weapons, spells and HUD.
  Toggle it with the default H hotkey or the MOVEMENT tab button. Rebind
  H in SETTINGS -> NOCLIP & COMBAT HOTKEYS (saved as combatKey=).
  Since v0.5.1, W/S fly smoothly along your full 3D camera look direction
  (look up/down and W climbs/descends there), A/D strafe, and Space/Left
  Ctrl remain direct vertical controls. Speed presets and R boost apply.
  Since v0.5.3, Combat Noclip moves once every rendered frame with the
  game's real frame time (the same smooth cadence as free-camera Noclip)
  instead of in 16 ms bursts; the enable log ends with frameLoop=1.
  While active, JumpZVelocity/GravityScale/JumpMaxCount are zeroed so
  Space only moves you up (no Falling/falling through ground) and
  restored when you switch it off, restoring normal jumping.
- Speed presets apply to both Noclip modes and are saved in
  ue4ss\Mods\OutlawMenu\config.txt as noclipSpeed= (default 5.0).
- Hotkeys and speed preset are saved in config.txt:
  noclipKey=N, noclipSpeed=5.0, teleportKey=J, combatKey=H. Delete
  config.txt to return to defaults.

SAFETY
------
- Works offline and in online co-op as host or guest. In online games,
  use it only with friends in their lobby — never in random lobbies.
- All changes are client-side. Do not disrupt other players' games.
- Back up saves before editing (%LOCALAPPDATA%\FarFarWest\Saved\SaveGames).
- The mod is tied to the tested game build (0.4.0.2, CL 5353).
- Menu language is English only.

DOCS
----
The OutlawMenu-Docs folder has:
  README.md             quick guide: features, install, controls, co-op
  docs\REFERENCE.md     full reference: how each feature works, limits,
                        troubleshooting, save safety, screenshots
  CHANGELOG.md          release notes for all versions
  TEST-EVIDENCE.md      exactly what was tested and what was not
  THIRD-PARTY-NOTICES.md
  LICENSE
  licenses\             third-party license texts
   screenshots\          tab screenshots plus feature screenshots

 HELP / DIAGNOSTICS
 ------------------
 - Keep the extracted folder intact; run INSTALL-OUTLAW-MENU.bat to install
   or repair, and DIAGNOSE-OUTLAW-MENU.bat to check an installation.
 - Installer log: %TEMP%\OutlawMenu-Install.log
 - Doctor report: Desktop\OutlawMenu-Diagnostics.txt
 - UE4SS log: <Win64>\ue4ss\UE4SS.log (look for [OutlawMenu] lines)
 - GitHub issues: github.com/jlaiii/far-far-west-outlaw-menu
 - Nexus Mods: www.nexusmods.com/farfarwest/mods/153
