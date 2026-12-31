# Vsgn.CAD

Ribbon tools for AutoCAD 2025 and 2026. Installs per user by copying one folder. No admin rights, no installer, no registry changes, no internet access.

## Update

1. Download [Vsgn.CAD.zip](https://github.com/t2narch-hub/Vsgn.CAD/releases/latest/download/Vsgn.CAD.zip) and extract it.
2. Copy `Vsgn.CAD.bundle` into `%APPDATA%\Autodesk\ApplicationPlugins` and choose **Replace the files**. AutoCAD can stay open.
3. Click **Reload** on the Vsgn.CAD tab.

Do not delete the installed folder first: the download holds only scripts and icons, not the loader DLL.

## First install on a new computer

1. Close AutoCAD. Download the [full bundle](https://github.com/t2narch-hub/Vsgn.CAD/releases/download/v2.0.17/Vsgn.CAD.zip) (it includes the loader DLL), extract it and copy `Vsgn.CAD.bundle` into `%APPDATA%\Autodesk\ApplicationPlugins`.
2. Start AutoCAD. Choose **Always Load** if asked.
3. Do the update above.

Do not use `C:\ProgramData`; bundles there may not load in AutoCAD 2026.

## Tools (Vsgn.CAD tab)

| Button | Command | What it does |
|---|---|---|
| PDF to CAD | `PDF2CAD` | Turns one or more vector PDFs into 1:1 DWGs in millimeters without solid fills, saved next to the PDF. Lists the PDFs of any folder you paste. The scale is measured from the dimensions on the sheet, or from two points you pick |
| Drawing Units | `QUICKUNITS` | Changes the drawing unit, with an option to rescale model space |
| Scale by 2 Points | `SCALE2P` | Scales objects so that a picked distance matches an exact value |
| Quick Dim Style | `QUICKDIM` | Sets dimension text size, tick mark and precision (overall scale 1, Arial text in style `VSGN-ARIAL`, aligned, tick, offset and line extensions = text size / 2), saves them as a new current style, and puts the dimensions on layer `VSGN-DIM` |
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
