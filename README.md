# Vsgn.CAD

Ribbon tools for AutoCAD 2025, 2026 and 2027. Installs per user by copying one folder. No admin rights, no scripts, no registry changes.

## Install (once)

1. Download [Vsgn.CAD.zip](https://github.com/t2narch-hub/Vsgn.CAD/releases/latest/download/Vsgn.CAD.zip) and extract it.
2. Close AutoCAD. Delete any older `Vsgn.CAD.bundle`, then copy the new one into `%APPDATA%\Autodesk\ApplicationPlugins`.
3. Start AutoCAD. Choose **Always Load** if asked.

Do not use `C:\ProgramData`; bundles there may not load in AutoCAD 2026.

## Update

1. Download [Vsgn.CAD.Tools.zip](https://github.com/t2narch-hub/Vsgn.CAD/releases/latest/download/Vsgn.CAD.Tools.zip) and extract it.
2. Copy the `Tools` folder into `Vsgn.CAD.bundle` and replace the files. AutoCAD can stay open.
3. Click **Reload** on the Vsgn.CAD tab.

The add-in never connects to the internet. It only writes to `Vsgn.CAD.bundle\Cache`, where it keeps the copy that AutoCAD loads.

## Tools (Vsgn.CAD tab)

| Button | Command | What it does |
|---|---|---|
| Drawing Units | `QUICKUNITS` | Changes the drawing unit, with an option to rescale model space |
| Scale by 2 Points | `SCALE2P` | Scales objects so that a picked distance matches an exact value |
| Remove Solids | `REMOVESOLIDS` | Finds and deletes solid hatches in model space, layouts and block definitions |
| Reload | `VSGNRELOAD` | Loads the tools again after the files are replaced |

After rescaling model space, check viewport scales and dimension text size.

## Development

- `src/Loader`: small DLL that AutoCAD loads. It owns the tab and the Reload button and should rarely change.
- `src/Tools`: all tools. Add new commands and buttons in `Plugin.cs`.

Every push to `main` publishes a public release. Use a branch for unfinished work.
