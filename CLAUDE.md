# alexandria_plugins

Alexandria's connectors (MCP) for Claude: three plugins, `rhino-mcp-platform/`, `coreldraw-live/` and `squarecoil/`. `README.md` says how a PC gets them and how to release a change. These are the rules for working here.

- **Three plugins, each on its own** (Felipe, 2026-11-30: "i want to be able to work with them and add to them individually"). Never merge them into one plugin, and never make one depend on another's files: each folder is zipped and uploaded by itself. The same helper code in each `setup.ps1` is deliberate.
- **This repository is public.** No client names, logins, saved SquareCoil pages or anything from another repository. The SquareCoil tests hold client names, so they live in `alexandria_management/connector_tests/squarecoil/` and import the code from `squarecoil/app/` here.
- **Claude only.** No Grok, Cursor or other client's files or wording.
- **`permits/` is skills only**: `skills/<name>/SKILL.md`, a `plugin.json` and a `VERSION`, with no server, `start.cmd` or setup. Its examples use made-up jobs and names; the real ones are client names. The team's other assistants take this plugin from the repository too, so its skills say how to reach the tracker through any OneDrive connector; the connectors stay Claude only.
- **Connectors are edited here and nowhere else.** `alexandria_phoenix`, the hub and the office drive carry none; don't add an installer, a download or a toolbar button for them.
- **A change reaches the team only with a new version** of that plugin, the same in its `VERSION`, its `.claude-plugin/plugin.json` and its row in `.claude-plugin/marketplace.json`, zipped by `tools/make_zip.py` and uploaded to the Claude organization by Felipe.
- **`start.cmd` writes nothing to standard output**: that is the server's line to Claude. Messages go to standard error.
- **`setup.ps1` stays ASCII, with CRLF line endings.** Windows PowerShell 5.1 reads a script without a BOM as ANSI.
- **The servers install to `%USERPROFILE%\.alexandria\claude_connectors`**, which the three share (`rhino-mcp.cmd`, `coreldraw\`, `squarecoil\`, and `uv\` and `python\` for the two that need Python). Keep that layout: every PC already set up has it.
- **Never run a `setup.ps1 -Uninstall` on Felipe's PC as a test**: SquareCoil's deletes his real login. Test with `-InstallHome <a scratch folder>`.
- **SquareCoil is read-only.** It deletes on a plain link, so `squarecoil.py` refuses any page not in `READ_PAGES`; a new page to read goes there first.
- After a change: `python tools/make_zip.py`, `python tools/check.py`, the SquareCoil tests in `alexandria_management`, and `claude plugin validate .`.
