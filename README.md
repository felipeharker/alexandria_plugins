# alexandria_plugins

Alexandria's connectors for Claude, at Aria Signs. This repository is the one place they live: the plugin Claude gets, the servers it starts, and the setup that puts them on a PC.

A connector lets Claude work inside a program or system. There are three, and they come as one plugin, `alexandria`:

| Connector | Lets Claude work in | Needs on the PC |
|---|---|---|
| `rhino-mcp-platform` | Rhino 8 and Grasshopper | Rhino 8.19 or later |
| `coreldraw-live` | The document open in CorelDRAW | CorelDRAW |
| `squarecoil` | Aria's projects in SquareCoil, read-only | Your own SquareCoil login |

## How a PC gets them

Nobody installs anything. The plugin is on by default in the team's Claude organization, and it carries everything it needs.

1. Claude starts, and with it the plugin.
2. The first time on a PC, a window called **Set Up Connectors** opens by itself. It installs what each connector needs, skips a connector whose program isn't on the PC, and asks for your SquareCoil username and password once.
3. When the window says Done, quit Claude from its tray icon (right-click, Quit) and open it again. The connectors are there.

The same window opens again, by itself, whenever a newer plugin arrives.

Rhino, the Alexandria packages, the office drive and the hub carry no connectors. Claude is the only way they reach a PC.

## If something is off

Everything the setup installs is in one folder: `%USERPROFILE%\.alexandria\claude_connectors`.

- **Run the setup again:** open that folder's `source` folder and double-click **Set Up Connectors**. It only does what is missing.
- **SquareCoil password changed, or you skipped the login:** the same, and it asks again.
- **See what happened:** `install.log` in that folder.
- **Remove them:** turn the Alexandria plugin off in Claude first, or it sets them up again. Then, in PowerShell:

  ```powershell
  powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\.alexandria\claude_connectors\source\install.ps1" -Uninstall
  ```

  That deletes the folder and takes your SquareCoil login out of Windows Credential Manager. McNeel's Rhino-MCP-Platform package stays in Rhino; uninstall it in Rhino's Package Manager.

## What is in here

```
alexandria_plugins/
  alexandria/                 the plugin: this folder is what Claude gets
    .claude-plugin/plugin.json  its name and version
    .mcp.json                   the three connectors, each started through start.cmd
    start.cmd                   starts a connector, or opens the setup when the PC isn't set up for this version
    install.ps1                 the setup
    Set Up Connectors.cmd       runs the setup in a window
    VERSION                     the plugin's version, which start.cmd compares with the PC's
    coreldraw/                  the CorelDRAW server
    squarecoil/                 the SquareCoil server
  .claude-plugin/marketplace.json   the list Claude reads when this repository is added as a marketplace
  tools/check.py              where the connectors stand on this PC
  tools/make_zip.py           zips the plugin for the Claude organization
```

Rhino's server is McNeel's own Rhino-MCP-Platform package, which the setup installs into Rhino from McNeel's server, so it has no folder here.

## Changing a connector

1. Edit it in `alexandria/`.
2. Write the new version in three places, all the same: `alexandria/VERSION`, `alexandria/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json`. Without a new version, PCs keep what they have.
3. Run `python tools/make_zip.py`. It refuses to zip when the versions differ, and writes `dist/alexandria.zip`.
4. In the Claude organization's plugin settings, upload `dist/alexandria.zip` over the `alexandria` plugin, on by default.
5. Commit and push.
6. Run `python tools/check.py` on a PC to see that it took.

To try a change before uploading it, start Claude Code with the folder: `claude --plugin-dir alexandria`. Claude Code can also take the plugin straight from this repository:

```
/plugin install alexandria --marketplace felipeharker/alexandria_plugins
```

## What stays out

This repository is public, so nothing private goes in it: no client names, no logins, no saved SquareCoil pages. The SquareCoil server's tests run against saved pages that hold client names, so they are in the private `alexandria_management` repository, in `connector_tests/squarecoil/`. Each person's SquareCoil login is in Windows Credential Manager on their own PC, never in a file.

Claude is the only client. There are no Grok files here.
