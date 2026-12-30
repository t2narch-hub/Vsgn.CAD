# Vsgn.CAD

Ribbon tools for AutoCAD 2025, 2026 and 2027. Installs per user, no admin rights needed.

## Install or update

1. Download `Vsgn.CAD.zip` from [Releases](https://github.com/t2narch-hub/Vsgn.CAD/releases/latest) and extract it.
2. Close AutoCAD and run `Install.bat`.
3. Start AutoCAD. Choose **Always Load** if asked.

Manual install: copy `Vsgn.CAD.bundle` into `%APPDATA%\Autodesk\ApplicationPlugins`.
Do not use `C:\ProgramData`; bundles there may not load in AutoCAD 2026.

## Tools (Vsgn.CAD tab)

| Button | Command | What it does |
|---|---|---|
| Drawing Units | `QUICKUNITS` | Changes the drawing unit, with an option to rescale model space |
| Scale by 2 Points | `SCALE2P` | Scales objects so that a picked distance matches an exact value |

After rescaling model space, check viewport scales and dimension text size.

## Build

GitHub Actions builds every push. Pushing a `v*` tag publishes a release.
