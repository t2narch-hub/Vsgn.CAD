# Vsgn.CAD

Ribbon tools for AutoCAD 2025, 2026 and 2027. Installs per user by copying one folder. No admin rights, no scripts, no registry changes.

## Install (once)

1. Download [Vsgn.CAD.zip](https://github.com/t2narch-hub/Vsgn.CAD/releases/latest/download/Vsgn.CAD.zip) and extract it.
2. Close AutoCAD. Delete any older `Vsgn.CAD.bundle`, then copy the new one into `%APPDATA%\Autodesk\ApplicationPlugins`.
3. Start AutoCAD. Choose **Always Load** if asked.

Do not use `C:\ProgramData`; bundles there may not load in AutoCAD 2026.

## Update

Click **Update** on the Vsgn.CAD tab. The new tools are ready without restarting AutoCAD.

Update runs only when clicked. It downloads one DLL from this repository's latest release, checks its SHA-256 and saves it in `Vsgn.CAD.bundle\Contents\<year>\Updates`.

## Tools (Vsgn.CAD tab)

| Button | Command | What it does |
|---|---|---|
| Drawing Units | `QUICKUNITS` | Changes the drawing unit, with an option to rescale model space |
| Scale by 2 Points | `SCALE2P` | Scales objects so that a picked distance matches an exact value |
| Remove Solids | `REMOVESOLIDS` | Finds and deletes solid hatches in model space, layouts and block definitions |
| Update | `VSGNUPDATE` | Installs the latest tools from GitHub |

After rescaling model space, check viewport scales and dimension text size.

## Development

- `src/Loader`: small DLL that AutoCAD loads. It owns the tab and the Update button and should rarely change.
- `src/Tools`: all tools. Add new commands and buttons in `Plugin.cs`.

Every push to `main` publishes a public release, which is what the Update button installs. Use a branch for unfinished work.
