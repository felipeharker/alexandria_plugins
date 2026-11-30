"""Zip the plugin for uploading to the Claude organization: python tools/make_zip.py

Writes dist/alexandria.zip, with the plugin's files at the zip's top level, as Claude's plugin upload takes
them. It first checks that the three places a version is written agree (alexandria/VERSION, the plugin's
plugin.json and the marketplace list), that the plugin starts nothing but its own start.cmd, and that no
file belongs to another client or could hold client data. Every entry carries the same date, so the zip
changes only when a file does. Python standard library only.
"""
from __future__ import annotations

import json
import sys
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
PLUGIN = REPO / "alexandria"
OUT = REPO / "dist" / "alexandria.zip"
SKIP_FOLDERS = {"__pycache__", ".venv", "logs"}
REFUSED = (".grok-plugin", ".cursor-plugin", "fixtures", "test_")  # another client's files, or the private tests


def main() -> int:
    version = (PLUGIN / "VERSION").read_text(encoding="utf-8").strip()
    about = json.loads((PLUGIN / ".claude-plugin" / "plugin.json").read_text(encoding="utf-8"))
    listing = json.loads((REPO / ".claude-plugin" / "marketplace.json").read_text(encoding="utf-8"))
    listed = {p["name"]: p for p in listing["plugins"]}
    wrong = []
    if about.get("version") != version:
        wrong.append(f"plugin.json says {about.get('version')}, VERSION says {version}")
    if listed.get("alexandria", {}).get("version") != version:
        wrong.append(f"marketplace.json says {listed.get('alexandria', {}).get('version')}, VERSION says {version}")
    if set(listed) != {"alexandria"}:
        wrong.append("marketplace.json should list the alexandria plugin and nothing else")
    servers = json.loads((PLUGIN / ".mcp.json").read_text(encoding="utf-8"))["mcpServers"]
    for name, server in servers.items():
        if server.get("command") != "cmd" or server.get("args", [])[:2] != ["/c", "${CLAUDE_PLUGIN_ROOT}\\start.cmd"]:
            wrong.append(f".mcp.json: {name} doesn't start through start.cmd")
    files = sorted(p for p in PLUGIN.rglob("*") if p.is_file() and not SKIP_FOLDERS & set(p.relative_to(PLUGIN).parts))
    for path in files:
        if any(word in path.relative_to(PLUGIN).as_posix() for word in REFUSED):
            wrong.append(f"{path.relative_to(REPO)} doesn't belong in the plugin")
    if wrong:
        print("make_zip: not zipped.\n  " + "\n  ".join(wrong), file=sys.stderr)
        return 1
    OUT.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as z:
        for path in files:
            info = zipfile.ZipInfo(path.relative_to(PLUGIN).as_posix(), date_time=(2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, path.read_bytes())
    print(f"{OUT.relative_to(REPO)}: alexandria {version}, {len(files)} files, {OUT.stat().st_size // 1024} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
