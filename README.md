# alexandria_plugins

Alexandria's connectors for Claude, at Aria Signs. A connector lets Claude work inside a program or system. There are three, and each is its own plugin, in its own folder, with its own version:

| Plugin | Lets Claude work in | Needs on the PC |
|---|---|---|
| [`rhino-mcp-platform`](rhino-mcp-platform/) | Rhino 8 and Grasshopper | Rhino 8.19 or later |
| [`coreldraw-live`](coreldraw-live/) | The document open in CorelDRAW | CorelDRAW |
| [`squarecoil`](squarecoil/) | Aria's projects in SquareCoil, read-only | Your own SquareCoil login |

This repository is the one place they live. A plugin carries everything it needs, so changing, releasing or turning off one never touches the other two.

## How a PC gets them

Nobody installs anything. The three plugins are on by default in the team's Claude organization.

1. Claude starts, and with it the plugins.
2. The first time on a PC, each plugin opens its own setup window by itself: **Set Up Rhino Connector**, **Set Up CorelDRAW Connector**, **Set Up SquareCoil Connector**. They take turns. A connector whose program isn't on the PC says so and does nothing. SquareCoil's asks for your username and password once.
3. When the windows say Done, quit Claude from its tray icon (right-click, Quit) and open it again.

A plugin's window opens again, by itself, whenever a newer version of that plugin arrives.

Rhino, the Alexandria packages, the office drive and the hub carry no connectors. Claude is the only way they reach a PC.

## If something is off

Everything the setups install is in one folder: `%USERPROFILE%\.alexandria\claude_connectors`. Its `source` folder has a folder for each plugin.

- **Run a setup again:** in `source\<plugin>`, double-click its **Set Up … Connector**. It only does what is missing.
- **SquareCoil password changed, or you skipped the login:** the same, in `source\squarecoil`, and it asks again.
- **See what happened:** `install.log` in that folder.
- **Remove one:** turn its plugin off in Claude first, or it sets itself up again. Then, in PowerShell, with the plugin's name:

  ```powershell
  powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\.alexandria\claude_connectors\source\squarecoil\setup.ps1" -Uninstall
  ```

  SquareCoil's also takes your login out of Windows Credential Manager. Rhino's leaves McNeel's Rhino-MCP-Platform package in Rhino; uninstall that in Rhino's Package Manager.

## What is in here

Every plugin has the same few files, and its server in `app/` when it carries one:

```
alexandria_plugins/
  rhino-mcp-platform/           the Rhino plugin
  coreldraw-live/               the CorelDRAW plugin
  squarecoil/                   the SquareCoil plugin
    .claude-plugin/plugin.json    its name, description and version
    .mcp.json                     the connector, started through start.cmd
    start.cmd                     starts the server, or opens the setup when the PC isn't set up for this version
    setup.ps1                     the setup, for this connector only
    Set Up SquareCoil Connector.cmd   runs the setup in a window
    VERSION                       the plugin's version, which start.cmd compares with the PC's
    app/                          the server (CorelDRAW and SquareCoil; Rhino's is McNeel's own package)
  .claude-plugin/marketplace.json   the list of the three, for adding this repository to Claude as a marketplace
  tools/check.py                where the connectors stand on this PC
  tools/make_zip.py             zips each plugin for the Claude organization
```

## The skills plugin

[`permits`](permits/) is a plugin with no connector: two skills, in `permits/skills/`, that read the office's Permit Tracker, from its SharePoint copy or from the X: drive.

| Skill | What it does |
|---|---|
| `permit-query` | Says where a permit stands, or lists the permits waiting on something. Read-only. |
| `permit-request` | Checks the job isn't tracked already, gathers the details and hands back a filled-in Permit Request form link for the person to submit. |

It has a `plugin.json` and a `VERSION` and nothing else: no server, no setup window, nothing installed on the PC, so `tools/check.py` doesn't list it. A new skill is a new folder, `permits/skills/<name>/SKILL.md`, and a new version.

## Changing a plugin

1. Edit it in its folder. Anything a Claude plugin can hold goes there too: a `skills/` folder, commands, more servers in `.mcp.json`.
2. Give it a new version, the same in three places: its `VERSION`, its `.claude-plugin/plugin.json`, and its row in `.claude-plugin/marketplace.json`. Without a new version, PCs keep what they have.
3. Run `python tools/make_zip.py`, or `python tools/make_zip.py squarecoil` for one. It refuses a plugin whose versions differ, and writes `dist/<plugin>.zip`.
4. In the Claude organization's plugin settings, upload that zip over the plugin, on by default.
5. Commit and push.
6. Run `python tools/check.py` on a PC to see that it took.

To try a change before uploading it, start Claude Code with the folder: `claude --plugin-dir squarecoil`. Claude Code can also take a plugin straight from this repository:

```
/plugin install squarecoil --marketplace felipeharker/alexandria_plugins
```

## Adding a plugin

Copy the smallest one, `rhino-mcp-platform/`, to a new folder named for the plugin. Change its `plugin.json`, `.mcp.json`, `VERSION`, the name at the top of `start.cmd`, and what `setup.ps1` installs. Add its row to `.claude-plugin/marketplace.json` and to `PLUGINS` in `tools/check.py`.

## What stays out

This repository is public, so nothing private goes in it: no client names, no logins, no saved SquareCoil pages. The SquareCoil server's tests run against saved pages that hold client names, so they are in the private `alexandria_management` repository, in `connector_tests/squarecoil/`. Each person's SquareCoil login is in Windows Credential Manager on their own PC, never in a file.

Claude is the only client. There are no Grok files here.
