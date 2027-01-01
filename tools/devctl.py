#!/usr/bin/env python3
"""Outlaw Menu dev control CLI (workspace-only; not shipped).

Talks to a running Far Far West game through the dev-only DevTest.lua bridge:
  test-command.txt  <- commands written by this CLI
  test-result.txt   <- command acknowledgement (written by DevTest)
  test-status.txt   <- periodic snapshot (pawn / lobby / mission / fast tasks)

The bridge runs inside the game, so no foreground window or mouse-coordinate
clicks are needed. Commands:
  status
  cmd <DevTest command> [--timeout SEC] [--log N]
  boot [--timeout SEC]              launch game if needed + fastboot -> saloon
  saloon [--timeout SEC]            mission -> saloon via CheatMenu.returnToLobby
  mission [filter] [--timeout SEC]  fastboot -> map -> visible contract -> start
  cycle [filter] [--timeout SEC]    mission, then return to saloon
  diag [--full]                     print Diagnostics snapshot
  log [-n N]

Start a dev build with DevTest.lua copied to:
  <Win64>/ue4ss/Mods/OutlawMenu/Scripts/DevTest.lua
Use --mod-dir or OUTLAW_MENU_DIR to override the default Steam path.
"""
import argparse
import os
import re
import subprocess
import sys
import time
import uuid
from pathlib import Path

DEFAULT_MOD_DIR = Path(
    r"C:\Program Files (x86)\Steam\steamapps\common\FarFarWest\FarFarWest"
    r"\Binaries\Win64\ue4ss\Mods\OutlawMenu"
)
STEAM_URI = "steam://rungameid/3124540"
GAME_IMAGE = "FarFarWest-Win64-Shipping.exe"
GAME_PROCESS = "FarFarWest-Win64-Shipping"


def mod_dir_from_args(args):
    value = getattr(args, "mod_dir", None) or os.environ.get("OUTLAW_MENU_DIR")
    return Path(value) if value else DEFAULT_MOD_DIR


def paths(mod_dir):
    return {
        "command": mod_dir / "test-command.txt",
        "result": mod_dir / "test-result.txt",
        "status": mod_dir / "test-status.txt",
        "snapshot": mod_dir / "diagnostics-last.txt",
        "ue4ss_log": mod_dir.parent.parent.parent / "UE4SS.log",
        "actions": mod_dir / "actions.log",
    }


def read_text(path):
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def write_text(path, text):
    for attempt in range(8):
        try:
            Path(path).write_text(text, encoding="utf-8")
            return True
        except OSError:
            time.sleep(0.03 * (attempt + 1))
    return False


def parse_kv(text):
    data = {}
    for line in text.splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            data[key.strip()] = value.strip()
    return data


def read_status(p):
    return parse_kv(read_text(p["status"]))


def game_running():
    try:
        out = subprocess.run(
            ["tasklist", "/FI", f"IMAGENAME eq {GAME_IMAGE}", "/NH"],
            capture_output=True, text=True, timeout=5, errors="replace",
        ).stdout.lower()
        return GAME_PROCESS.lower() in out
    except Exception:
        return False


def log_offset(p):
    try:
        return p["ue4ss_log"].stat().st_size
    except OSError:
        return 0


def new_log_lines(p, offset):
    data = read_text(p["ue4ss_log"])
    if offset > 0 and len(data.encode("utf-8", errors="replace")) >= offset:
        # Reading text after a byte offset is approximate with UTF-8; the log
        # is mostly ASCII, and starting a little early is harmless.
        data = data[-max(0, len(data) - offset):] if offset else data
    return data.splitlines()


def relevant_logs(lines, match=None):
    out = []
    for line in lines:
        if not any(tag in line for tag in ("[OutlawMenu]", "DevTest", "ERROR", "CRASH")):
            continue
        if match and match not in line:
            continue
        out.append(line.rstrip())
    return out


def print_status(status):
    for key in ("ready", "time", "pawn", "world", "inLobby", "inMission",
                "menu", "fastboot", "fastmission", "fastmissionPhase",
                "fastsaloon", "startupError"):
        if key in status:
            print(f"{key}={status[key]}")


def send_command(mod_dir, command, timeout=8.0, show_log=10):
    p = paths(mod_dir)
    if not game_running():
        print("Game is not running.", file=sys.stderr)
        return False
    cmd_id = "c" + uuid.uuid4().hex[:10]
    try:
        p["result"].unlink(missing_ok=True)
    except OSError:
        pass
    offset = log_offset(p)
    started = time.time()
    if not write_text(p["command"], f"@{cmd_id}|{command}"):
        print("Could not write test-command.txt", file=sys.stderr)
        return False
    result = None
    deadline = started + timeout
    while time.time() < deadline:
        data = parse_kv(read_text(p["result"]))
        if data.get("id") == cmd_id:
            result = data
            break
        time.sleep(0.05)
    elapsed = time.time() - started
    if result is None:
        print(f"TIMEOUT waiting for command ack ({command}) after {elapsed:.2f}s")
    else:
        ok = result.get("ok") == "1"
        print(f"command={command} ok={ok} ms={result.get('ms', '?')} elapsed={elapsed:.2f}s")
        if result.get("error"):
            print(f"error={result['error']}")
        if not ok:
            return False
    lines = new_log_lines(p, offset)
    picked = relevant_logs(lines)
    if picked and show_log > 0:
        for line in picked[-show_log:]:
            print(line)
    return result is not None and result.get("ok") == "1"


def wait_status(mod_dir, predicate, timeout, label):
    p = paths(mod_dir)
    started = time.time()
    last = {}
    while time.time() - started < timeout:
        last = read_status(p)
        try:
            if predicate(last):
                print(f"{label} after {time.time() - started:.2f}s")
                return True, last
        except Exception:
            pass
        time.sleep(0.1)
    print(f"TIMEOUT waiting for {label} after {timeout:.1f}s")
    if last:
        print_status(last)
    return False, last


def wait_bridge(mod_dir, timeout, not_before=None):
    p = paths(mod_dir)
    started = time.time()
    while time.time() - started < timeout:
        st = read_status(p)
        if st.get("ready") == "1":
            if not_before is None or float(st.get("time", "0") or 0) >= not_before - 2:
                return True, st
        time.sleep(0.2)
    return False, read_status(p)


def cmd_status(args):
    p = paths(mod_dir_from_args(args))
    st = read_status(p)
    if not st:
        print(f"No status file at {p['status']}")
        return 1
    print_status(st)
    return 0


def cmd_boot(args):
    mod_dir = mod_dir_from_args(args)
    p = paths(mod_dir)
    if not game_running():
        for key in ("status", "result", "command"):
            try:
                p[key].unlink(missing_ok=True)
            except OSError:
                pass
        launch_time = time.time()
        print("Launching Far Far West...")
        os.startfile(STEAM_URI)
        ok, st = wait_bridge(mod_dir, args.timeout, not_before=launch_time)
        if not ok:
            print("Timed out waiting for DevTest bridge (is DevTest.lua installed?)")
            return 1
        print(f"Bridge ready after {time.time() - launch_time:.1f}s")
    else:
        ok, st = wait_bridge(mod_dir, 10)
        if not ok:
            print("Game is running but DevTest bridge is not ready (install DevTest.lua and restart).")
            return 1
    if st.get("inLobby") == "1" or st.get("inMission") == "1":
        print("Already in game:")
        print_status(st)
        return 0
    t0 = time.time()
    send_command(mod_dir, "fastboot", timeout=5)
    ok, st = wait_status(
        mod_dir,
        lambda s: s.get("fastboot") == "0" and s.get("inLobby") == "1",
        args.timeout, "fastboot -> lobby")
    if not ok:
        return 1
    print(f"boot total {time.time() - t0:.2f}s from command")
    print_status(st)
    return 0


def cmd_saloon(args):
    mod_dir = mod_dir_from_args(args)
    if not game_running():
        print("Game is not running - booting first...")
        rc = cmd_boot(args)
        if rc != 0:
            return rc
    t0 = time.time()
    send_command(mod_dir, "fastsaloon", timeout=5)
    ok, st = wait_status(
        mod_dir,
        lambda s: s.get("fastsaloon") == "0" and s.get("inLobby") == "1",
        args.timeout, "return to saloon")
    if not ok:
        return 1
    print(f"saloon total {time.time() - t0:.2f}s")
    print_status(st)
    return 0


def cmd_mission(args):
    mod_dir = mod_dir_from_args(args)
    if not game_running():
        print("Game is not running - booting first...")
        rc = cmd_boot(args)
        if rc != 0:
            return rc
    command = "fastmission" + (f":{args.filter}" if args.filter else "")
    print(f"Sending {command}...")
    t0 = time.time()
    send_command(mod_dir, command, timeout=5)
    ok, st = wait_status(
        mod_dir,
        lambda s: s.get("fastmission") == "0" and s.get("inMission") == "1",
        args.timeout, "fastmission -> mission")
    if not ok:
        print("fastmission did not reach a mission (status above).")
        return 1
    print(f"mission total {time.time() - t0:.2f}s")
    print_status(st)
    return 0


def cmd_cycle(args):
    rc = cmd_mission(args)
    if rc != 0:
        return rc
    print("--- returning to saloon ---")
    return cmd_saloon(args)


def cmd_diag(args):
    mod_dir = mod_dir_from_args(args)
    p = paths(mod_dir)
    send_command(mod_dir, "diagwrite", timeout=5, show_log=4)
    # send_command only prints UE4SS.log; read snapshot after writeNow.
    time.sleep(0.2)
    if not args.full:
        text = read_text(p["snapshot"])
        for line in text.splitlines()[:48]:
            print(line)
        print(f"...\n(full snapshot: {p['snapshot']}; use --full to print it all)")
    else:
        sys.stdout.write(read_text(p["snapshot"]))
    return 0


def cmd_log(args):
    mod_dir = mod_dir_from_args(args)
    p = paths(mod_dir)
    print(f"--- {p['ue4ss_log']} ---")
    lines = read_text(p["ue4ss_log"]).splitlines()
    for line in lines[-args.n:]:
        print(line)
    if p["actions"].exists():
        print(f"--- {p['actions']} ---")
        for line in read_text(p["actions"]).splitlines()[-min(args.n, 40):]:
            print(line)
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description="Outlaw Menu dev control CLI")
    parser.add_argument("--mod-dir", default=None, help="Live OutlawMenu directory")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("status")
    p.set_defaults(func=cmd_status)

    p = sub.add_parser("cmd")
    p.add_argument("command")
    p.add_argument("--timeout", type=float, default=8.0)
    p.add_argument("--log", type=int, default=10)
    p.set_defaults(func=lambda a: 0 if send_command(mod_dir_from_args(a), a.command, a.timeout, a.log) else 1)

    p = sub.add_parser("boot")
    p.add_argument("--timeout", type=float, default=90.0)
    p.set_defaults(func=cmd_boot)

    p = sub.add_parser("saloon")
    p.add_argument("--timeout", type=float, default=35.0)
    p.set_defaults(func=cmd_saloon)

    p = sub.add_parser("mission")
    p.add_argument("filter", nargs="?", default=None)
    p.add_argument("--timeout", type=float, default=130.0)
    p.set_defaults(func=cmd_mission)

    p = sub.add_parser("cycle")
    p.add_argument("filter", nargs="?", default=None)
    p.add_argument("--timeout", type=float, default=130.0)
    p.set_defaults(func=cmd_cycle)

    p = sub.add_parser("diag")
    p.add_argument("--full", action="store_true")
    p.set_defaults(func=cmd_diag)

    p = sub.add_parser("log")
    p.add_argument("-n", type=int, default=30)
    p.set_defaults(func=cmd_log)

    args = parser.parse_args(argv)
    return int(args.func(args) or 0)


if __name__ == "__main__":
    sys.exit(main())
