"""Where the connectors stand on this PC: python tools/check.py

Changes nothing. It says, in this order:

1. Which Alexandria plugin Claude has here, and whether it is the version in this repository.
2. Whether the servers the plugin starts are set up (Rhino, CorelDRAW, SquareCoil), from install.ps1 -Status.
3. Whether McNeel's Rhino-MCP-Platform package is the newest.
4. Anything that starts a connector a second time, or still carries the connectors from before they came
   with the plugin: old plugins, entries in Claude's settings, a Claude Desktop extension, old folders,
   the Alexandria packages in Rhino and on the office drive.

A line starting with x is something to fix, and says how. Python standard library only.
"""
from __future__ import annotations

import glob
import json
import os
import subprocess
import sys
import threading
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
PLUGIN = REPO / "alexandria"  # the plugin: its servers, its setup and what starts them
APPDATA = Path(os.environ.get("APPDATA", ""))
LOCALAPPDATA = Path(os.environ.get("LOCALAPPDATA", ""))
INSTALLED = Path.home() / ".alexandria" / "claude_connectors"  # where install.ps1 puts the servers
RHINO_PACKAGES = APPDATA / "McNeel" / "Rhinoceros" / "packages" / "8.0"
DESKTOP = [Path(p) for p in glob.glob(str(LOCALAPPDATA / "Packages" / "Claude_*" / "LocalCache" / "Roaming" / "Claude"))]
DESKTOP.append(APPDATA / "Claude")  # the Claude Desktop that isn't from the Microsoft Store
CONNECTORS = ("rhino-mcp-platform", "coreldraw-live", "squarecoil")  # the servers' names, and the old plugins'
OFFICE = r"\\aria-design\Aria Projects\ARIA LLC\12_Aria_Architectural Design Standards Files\alexandria_packages"
SETUP = "double-click Set Up Connectors in " + str(INSTALLED / "source")

problems = 0


def say(mark: str, text: str) -> None:
    global problems
    problems += mark == "x"
    print(f"  {mark:<2} {text}")


def run(args: list[str], timeout: int = 120) -> tuple[int, str]:
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return p.returncode, (p.stdout + p.stderr).strip()
    except (OSError, subprocess.TimeoutExpired) as e:
        return -1, str(e)


def read_json(path: Path) -> dict:
    try:
        return json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError):
        return {}


def first_line(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8").split()[0]
    except (OSError, IndexError):
        return ""


def exists(path: str, seconds: int = 8) -> bool | None:
    """Whether a path exists, or None when it can't be reached in time (the office drive, off the network)."""
    found: list[bool] = []
    worker = threading.Thread(target=lambda: found.append(os.path.exists(path)), daemon=True)
    worker.start()
    worker.join(seconds)
    return found[0] if found else None


def check_plugin() -> None:
    want = first_line(PLUGIN / "VERSION")
    manifest = read_json(PLUGIN / ".claude-plugin" / "plugin.json").get("version")
    print(f"\nThe plugin in Claude (this repository has alexandria {want})")
    if manifest != want:
        say("x", f"alexandria/VERSION says {want} and plugin.json says {manifest}: make them the same")
    seen: dict[str, set[str]] = {}
    grok = False
    for folder in DESKTOP:
        for path in folder.glob("rpm/*/*/plugin_*/.claude-plugin/plugin.json"):
            about = read_json(path)
            if about.get("name") == "alexandria" or about.get("name") in CONNECTORS:
                seen.setdefault(about["name"], set()).add(str(about.get("version", "?")))
                grok = grok or (path.parent.parent / ".grok-plugin").exists()
    have = seen.pop("alexandria", set())
    if want in have:
        say("ok", f"Claude has alexandria {want}")
    elif have:
        say("x", f"Claude has alexandria {', '.join(sorted(have))}, not {want}: upload dist/alexandria.zip"
                 " (python tools/make_zip.py) to the Claude organization's plugins")
    else:
        say("x", "Claude doesn't have the alexandria plugin on this PC: upload dist/alexandria.zip"
                 " (python tools/make_zip.py) to the Claude organization's plugins, on by default")
    for name, versions in sorted(seen.items()):
        say("x", f"Claude still has the old plugin {name} {', '.join(sorted(versions))}, which starts the same"
                 " connector a second time: delete it from the Claude organization's plugins")
    if grok:
        say(" ", "(the old plugins carry Grok's files, which go with them)")


def check_servers() -> None:
    want, have = first_line(PLUGIN / "VERSION"), first_line(INSTALLED / "VERSION")
    print(f"\nThe servers on this PC ({INSTALLED})")
    if have == want:
        say("ok", f"set up by alexandria {have}")
    else:
        say("x", f"set up by alexandria {have or 'nothing yet'}, and this repository has {want}: run"
                 f" \"{PLUGIN / 'Set Up Connectors.cmd'}\"")
    code, out = run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(PLUGIN / "install.ps1"), "-Status"])
    rows = [line.split("\t") for line in out.splitlines() if line.count("\t") == 2]
    if not rows:
        say("x", "install.ps1 -Status said nothing: " + out[:200])
    for key, state, what in rows:
        if state == "ok":
            say("ok", f"{key}: {what}")
        elif state in ("absent", "skipped"):
            say("-", f"{key}: {what}")
        else:
            say("x", f"{key}: {what}. To fix it, {SETUP}")


def check_rhino_package() -> None:
    print("\nMcNeel's Rhino-MCP-Platform package in Rhino 8")
    have = first_line(RHINO_PACKAGES / "Rhino-MCP-Platform" / "manifest.txt")
    if not have:
        say("-", "not installed")
        return
    yak = next((p for p in (r"C:\Program Files\Rhino 8\System\Yak.exe", r"C:\Program Files\Rhino 9\System\Yak.exe")
                if os.path.exists(p)), "")
    newest = ""
    if yak:
        _, out = run([yak, "search", "Rhino-MCP-Platform"])
        for line in out.splitlines():
            if line.startswith("Rhino-MCP-Platform ("):
                newest = line.split("(")[1].rstrip(")")
    if newest and newest != have:
        say("x", f"{have} installed, {newest} on McNeel's server: update it in Rhino's Package Manager")
    else:
        say("ok", f"{have} installed" + (", the newest" if newest else " (McNeel's server wasn't reached)"))


def from_our_folder(server: dict) -> bool:
    """Whether a settings entry runs something from the servers' folder: one the setup wrote up to 2.21."""
    words = [str(server.get("command", ""))] + [str(a) for a in server.get("args", [])]
    return any(".alexandria\\claude_connectors" in w.lower() for w in words)


def check_twice() -> None:
    print("\nStarted twice, or left over from before the plugin")
    before = problems
    configs = [("Claude Code's settings", Path.home() / ".claude.json")]
    configs += [("Claude Desktop's settings", folder / "claude_desktop_config.json") for folder in DESKTOP]
    for label, path in configs:
        servers = read_json(path).get("mcpServers") or {}
        for name, server in sorted(servers.items()):
            if from_our_folder(server):
                say("x", f"{label} still start {name}, beside the plugin. To take it out, {SETUP}")
            elif name == "rhino":
                say("x", f"{label} start `rhino`, the community rhinomcp server: a second Rhino connector, which"
                         " can't reach Rhino without its own Rhino plugin. Remove it: claude mcp remove rhino -s user")
    for folder in DESKTOP:
        for ext in sorted((folder / "Claude Extensions").glob("*")):
            twin = next((name for name in CONNECTORS if name in ext.name.lower()), None)
            if twin:
                say("x", f"Claude Desktop's extension {ext.name} starts {twin} beside the plugin: remove it in"
                         " Claude Desktop, Settings, Extensions")
    for name in CONNECTORS:
        local = Path.home() / ".cursor" / "plugins" / "local" / name
        if local.is_dir():
            say("x", f"{local} is a plugin copy made for Grok, which Alexandria no longer serves: delete it")
    old = APPDATA / "Claude" / "mcp-servers" / "corel-mcp"
    if old.is_dir():
        say("x", f"{old} is the CorelDRAW server from before the plugin, which nothing starts: delete it")
    for package in sorted(RHINO_PACKAGES.glob("Alexandria*/*/shared/claude_connectors")) if RHINO_PACKAGES.exists() else []:
        say("x", f"{package.parents[2].name} {package.parents[1].name} in Rhino still carries the connectors:"
                 " update the Alexandria packages to 2.23 or later")
    office = exists(os.path.join(OFFICE, "claude_connectors"))
    if office:
        say("x", "the office drive's alexandria_packages still has claude_connectors/, which the 2.23 release removes")
    elif office is None:
        say("?", "the office drive wasn't reached, so it wasn't looked at")
    if problems == before:
        say("ok", "nothing: each connector starts once, from the plugin")


def main() -> int:
    check_plugin()
    check_servers()
    check_rhino_package()
    check_twice()
    print(f"\n{problems} to fix." if problems else "\nAll in order.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
