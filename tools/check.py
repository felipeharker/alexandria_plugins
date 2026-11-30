"""Where the connectors stand on this PC: python tools/check.py

Changes nothing. It says, in this order:

1. Which of Alexandria's three plugins Claude has here, and whether each is the version in this repository.
2. Whether each plugin's server is set up (Rhino, CorelDRAW, SquareCoil), from its setup.ps1 -Check.
3. Whether McNeel's Rhino-MCP-Platform package is the newest.
4. Anything that starts a connector a second time, or is left from before the plugins carried their own
   servers: entries in Claude's settings, a Claude Desktop extension, old folders, the Alexandria packages
   in Rhino and on the office drive.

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
PLUGINS = {  # each a folder here, a plugin in Claude and a server: its name, and its setup's launcher
    "rhino-mcp-platform": "Set Up Rhino Connector",
    "coreldraw-live": "Set Up CorelDRAW Connector",
    "squarecoil": "Set Up SquareCoil Connector",
}
APPDATA = Path(os.environ.get("APPDATA", ""))
LOCALAPPDATA = Path(os.environ.get("LOCALAPPDATA", ""))
INSTALLED = Path.home() / ".alexandria" / "claude_connectors"  # where each setup.ps1 puts its server
RHINO_PACKAGES = APPDATA / "McNeel" / "Rhinoceros" / "packages" / "8.0"
DESKTOP = [Path(p) for p in glob.glob(str(LOCALAPPDATA / "Packages" / "Claude_*" / "LocalCache" / "Roaming" / "Claude"))]
DESKTOP.append(APPDATA / "Claude")  # the Claude Desktop that isn't from the Microsoft Store
OFFICE = r"\\aria-design\Aria Projects\ARIA LLC\12_Aria_Architectural Design Standards Files\alexandria_packages"
UPLOAD = "the Claude organization's plugins"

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


def check_plugins() -> None:
    print("\nThe plugins in Claude")
    seen: dict[str, set[str]] = {}
    grok: set[str] = set()
    for folder in DESKTOP:
        for path in folder.glob("rpm/*/*/plugin_*/.claude-plugin/plugin.json"):
            about = read_json(path)
            name = about.get("name")
            if name in PLUGINS or name == "alexandria":
                seen.setdefault(name, set()).add(str(about.get("version", "?")))
                if (path.parent.parent / ".grok-plugin").exists():
                    grok.add(name)
    for name in PLUGINS:
        want = first_line(REPO / name / "VERSION")
        manifest = read_json(REPO / name / ".claude-plugin" / "plugin.json").get("version")
        if manifest != want:
            say("x", f"{name}/VERSION says {want} and its plugin.json says {manifest}: make them the same")
        have = seen.get(name, set())
        if want in have:
            say("ok", f"{name} {want}")
        elif have:
            say("x", f"{name}: Claude has {', '.join(sorted(have))}, this repository {want}"
                     + (", and Claude's copy carries Grok's files" if name in grok else "")
                     + f": upload dist/{name}.zip (python tools/make_zip.py) over it in {UPLOAD}")
        else:
            say("x", f"{name}: Claude doesn't have it on this PC: upload dist/{name}.zip (python tools/make_zip.py)"
                     f" to {UPLOAD}, on by default")
    if "alexandria" in seen:
        say("x", f"Claude has a combined `alexandria` plugin, which starts all three a second time: delete it from {UPLOAD}")


def check_servers() -> None:
    print(f"\nThe servers on this PC ({INSTALLED})")
    for name, launcher in PLUGINS.items():
        want, have = first_line(REPO / name / "VERSION"), first_line(INSTALLED / f"{name}.version")
        _, out = run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(REPO / name / "setup.ps1"), "-Check"])
        state, _, what = (out.splitlines() or [""])[-1].partition("\t")
        if state == "ok" and have == want:
            say("ok", f"{name}: set up by plugin {have}")
        elif state == "ok":
            say("x", f"{name}: set up by plugin {have or '(none)'}, this repository has {want}:"
                     f" run \"{REPO / name / (launcher + '.cmd')}\"")
        elif state in ("absent", "skipped"):
            say("-", f"{name}: {what}")
        elif state in ("todo", "failed"):
            say("x", f"{name}: {what}. To fix it, double-click {launcher} in {INSTALLED / 'source' / name}")
        else:
            say("x", f"{name}: setup.ps1 -Check said: {out[:200]}")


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
    """Whether a settings entry runs something from the servers' folder: one the old installer wrote up to 2.21."""
    words = [str(server.get("command", ""))] + [str(a) for a in server.get("args", [])]
    return any(".alexandria\\claude_connectors" in w.lower() for w in words)


def check_twice() -> None:
    print("\nStarted twice, or left over from before")
    before = problems
    configs = [("Claude Code's settings", Path.home() / ".claude.json")]
    configs += [("Claude Desktop's settings", folder / "claude_desktop_config.json") for folder in DESKTOP]
    for label, path in configs:
        servers = read_json(path).get("mcpServers") or {}
        for name, server in sorted(servers.items()):
            if from_our_folder(server):
                say("x", f"{label} still start {name}, beside its plugin: take that entry out"
                         + (f" (claude mcp remove {name} -s user)" if "Code" in label else f" of {path}"))
            elif name == "rhino":
                say("x", f"{label} start `rhino`, the community rhinomcp server: a second Rhino connector, which"
                         " can't reach Rhino without its own Rhino plugin. Remove it: claude mcp remove rhino -s user")
    for folder in DESKTOP:
        for ext in sorted((folder / "Claude Extensions").glob("*")):
            twin = next((name for name in PLUGINS if name in ext.name.lower()), None)
            if twin:
                say("x", f"Claude Desktop's extension {ext.name} starts {twin} beside its plugin: remove it in"
                         " Claude Desktop, Settings, Extensions")
    for name in PLUGINS:
        local = Path.home() / ".cursor" / "plugins" / "local" / name
        if local.is_dir():
            say("x", f"{local} is a plugin copy made for Grok, which Alexandria no longer serves: delete it")
    old = APPDATA / "Claude" / "mcp-servers" / "corel-mcp"
    if old.is_dir():
        say("x", f"{old} is the CorelDRAW server from before the plugins, which nothing starts: delete it")
    for package in sorted(RHINO_PACKAGES.glob("Alexandria*/*/shared/claude_connectors")) if RHINO_PACKAGES.exists() else []:
        say("x", f"{package.parents[2].name} {package.parents[1].name} in Rhino still carries the connectors:"
                 " update the Alexandria packages to 2.23 or later")
    office = exists(os.path.join(OFFICE, "claude_connectors"))
    if office:
        say("x", "the office drive's alexandria_packages still has claude_connectors/, which the 2.23 release removes")
    elif office is None:
        say("?", "the office drive wasn't reached, so it wasn't looked at")
    if problems == before:
        say("ok", "nothing: each connector starts once, from its plugin")


def main() -> int:
    check_plugins()
    check_servers()
    check_rhino_package()
    check_twice()
    print(f"\n{problems} to fix." if problems else "\nAll in order.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
