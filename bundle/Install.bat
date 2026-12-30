@echo off
setlocal
set "DEST=%APPDATA%\Autodesk\ApplicationPlugins"
if not exist "%~dp0Vsgn.CAD.bundle\PackageContents.xml" (
  echo Extract the whole zip first, then run Install.bat again.
  pause & exit /b 1
)
tasklist /fi "imagename eq acad.exe" | find /i "acad.exe" >nul && (
  echo Please close AutoCAD, then run Install.bat again.
  pause & exit /b 1
)
if exist "%DEST%\T2Tools.bundle" rd /s /q "%DEST%\T2Tools.bundle"
if exist "%DEST%\Vsgn.CAD.bundle" rd /s /q "%DEST%\Vsgn.CAD.bundle"
xcopy "%~dp0Vsgn.CAD.bundle" "%DEST%\Vsgn.CAD.bundle\" /e /i /y >nul
if errorlevel 1 (
  echo Installation failed.
  pause & exit /b 1
)
echo Vsgn.CAD installed. Start AutoCAD and choose "Always Load" if asked.
pause
