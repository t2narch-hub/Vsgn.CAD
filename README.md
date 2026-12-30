# Vsgn.CAD

Ribbon tools for AutoCAD 2025 and 2026. Installs per user by copying one folder. No admin rights, no installer, no registry changes, no internet access.

## Install (once)

1. Download [Vsgn.CAD.zip](https://github.com/t2narch-hub/Vsgn.CAD/releases/latest/download/Vsgn.CAD.zip) and extract it.
2. Close AutoCAD. Delete any older `Vsgn.CAD.bundle`, then copy the new one into `%APPDATA%\Autodesk\ApplicationPlugins`.
3. Start AutoCAD. Choose **Always Load** if asked.

Do not use `C:\ProgramData`; bundles there may not load in AutoCAD 2026.

## Update

1. Download [Vsgn.CAD.Tools.zip](https://github.com/t2narch-hub/Vsgn.CAD/releases/latest/download/Vsgn.CAD.Tools.zip) and extract it.
2. Copy the `Tools` folder into `Vsgn.CAD.bundle` and replace the files. AutoCAD can stay open.
3. Click **Reload** on the Vsgn.CAD tab.

The Tools package holds only scripts, a ribbon file and icons.

## Tools (Vsgn.CAD tab)

| Button | Command | What it does |
|---|---|---|
| Drawing Units | `QUICKUNITS` | Changes the drawing unit, with an option to rescale model space |
| Scale by 2 Points | `SCALE2P` | Scales objects so that a picked distance matches an exact value |
| Quick Dim Style | `QUICKDIM` | Sets dimension text and arrow size, saves them as a new current style, and puts the dimensions on layer `VSGN-DIM` |
| Remove Solids | `REMOVESOLIDS` | Finds and deletes solid hatches in model space, layouts and block definitions |
| Reload | `VSGNRELOAD` | Loads the Tools folder again after it is replaced |

After rescaling model space, check viewport scales and dimension text size.

## Development

- `Tools/Vsgn.CAD.lsp`: the tools, in AutoLISP. `Tools/Vsgn.CAD.dcl`: their dialogs.
- `Tools/Ribbon.xml`: panels, buttons and tooltips.
- `Tools/Icons`: `<name>_<dark|light>_<100|125|150|200>_<32|16>.png`, drawn by `src/IconMaker`.
- `src/Loader`: the one DLL. It builds the ribbon and loads the script, and should rarely change.
- `tests/test_tools.py`: runs the script in a simulator. Run it before every push.

Every push to `main` publishes a public release. Use a branch for unfinished work.
