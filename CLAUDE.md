# alexandria_plugins

Alexandria's connectors (MCP) for Claude: one plugin, `alexandria/`, with three servers. `README.md` says how a PC gets them and how to release a change. These are the rules for working here.

- **This repository is public.** No client names, logins, saved SquareCoil pages or anything from another repository. The SquareCoil tests hold client names, so they live in `alexandria_management/connector_tests/squarecoil/` and import the code from here.
- **Claude only.** No Grok, Cursor or other client's files or wording.
- **Connectors are edited here and nowhere else.** `alexandria_phoenix`, the hub and the office drive carry none; don't add an installer, a download or a toolbar button for them.
- **A change reaches the team only with a new version**, the same in `alexandria/VERSION`, `alexandria/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json`, zipped by `tools/make_zip.py` and uploaded to the Claude organization by Felipe.
- **`start.cmd` writes nothing to standard output**: that is the server's line to Claude. Messages go to standard error.
- **`install.ps1` stays ASCII, with CRLF line endings.** Windows PowerShell 5.1 reads a script without a BOM as ANSI.
- **The servers install to `%USERPROFILE%\.alexandria\claude_connectors`.** Keep that folder and its layout: every PC already set up has it.
- **Never run `install.ps1 -Uninstall` on Felipe's PC as a test**: it deletes his real SquareCoil login. Test with `-InstallHome <a scratch folder> -SkipDesktop -SkipClaudeCode`.
- **SquareCoil is read-only.** It deletes on a plain link, so `squarecoil.py` refuses any page not in `READ_PAGES`; a new page to read goes there first.
- After a change: `python tools/make_zip.py`, `python tools/check.py`, the SquareCoil tests in `alexandria_management`, and `claude plugin validate .`.
