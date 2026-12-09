"""Zip each plugin for uploading to the Claude organization: python tools/make_zip.py [plugin ...]

Writes dist/<plugin>.zip for every plugin in .claude-plugin/marketplace.json, or just the ones named, with
the plugin's files at the zip's top level, as Claude's plugin upload takes them. A plugin is zipped only when
the three places its version is written agree (its VERSION, its plugin.json and the marketplace list), it
starts nothing but its own start.cmd, and none of its files belongs to another client or could hold client
data. Every entry carries the same date, so a zip changes only when a file does. Standard library only.
"""
from __future__ import annotations

import json
import sys
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SKIP_FOLDERS = {"__pycache__", ".venv", "logs"}
REFUSED = (".grok-plugin", ".cursor-plugin", "fixtures", "test_")  # another client's files, or the private tests
START = ["/c", "${CLAUDE_PLUGIN_ROOT}\\start.cmd"]


def make(name: str, listed: dict) -> list[str]:
    """Zips one plugin. Returns what is wrong with it, and then writes nothing."""
    plugin = REPO / name
    if name not in listed or not (plugin / "VERSION").is_file():
        return [f"{name}: not a plugin in .claude-plugin/marketplace.json with a VERSION"]
    version = (plugin / "VERSION").read_text(encoding="utf-8").strip()
    about = json.loads((plugin / ".claude-plugin" / "plugin.json").read_text(encoding="utf-8"))
    wrong = []
    if about.get("name") != name:
        wrong.append(f"{name}: plugin.json names it {about.get('name')}")
    if about.get("version") != version:
        wrong.append(f"{name}: plugin.json says {about.get('version')}, VERSION says {version}")
    if listed[name].get("version") != version:
        wrong.append(f"{name}: marketplace.json says {listed[name].get('version')}, VERSION says {version}")
    if listed[name].get("source") != f"./{name}":
        wrong.append(f"{name}: marketplace.json's source should be ./{name}")
    mcp = plugin / ".mcp.json"  # a skills-only plugin, such as permits, has none
    servers = json.loads(mcp.read_text(encoding="utf-8"))["mcpServers"] if mcp.is_file() else {}
    for server, how in servers.items():
        if how.get("command") != "cmd" or how.get("args") != START:
            wrong.append(f"{name}: .mcp.json's {server} doesn't start through start.cmd")
    files = sorted(p for p in plugin.rglob("*") if p.is_file() and not SKIP_FOLDERS & set(p.relative_to(plugin).parts))
    for path in files:
        if any(word in path.relative_to(plugin).as_posix() for word in REFUSED):
            wrong.append(f"{path.relative_to(REPO)} doesn't belong in a plugin")
    if wrong:
        return wrong
    out = REPO / "dist" / f"{name}.zip"
    out.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for path in files:
            info = zipfile.ZipInfo(path.relative_to(plugin).as_posix(), date_time=(2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, path.read_bytes())
    print(f"dist/{name}.zip: {name} {version}, {len(files)} files, {max(1, out.stat().st_size // 1024)} KB")
    return []


def main() -> int:
    listing = json.loads((REPO / ".claude-plugin" / "marketplace.json").read_text(encoding="utf-8"))
    listed = {p["name"]: p for p in listing["plugins"]}
    wrong = [line for name in (sys.argv[1:] or list(listed)) for line in make(name, listed)]
    if wrong:
        print("make_zip: not zipped:\n  " + "\n  ".join(wrong), file=sys.stderr)
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
