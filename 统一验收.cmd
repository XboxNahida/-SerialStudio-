@echo off
setlocal
set "PATH=C:\Qt\6.11.1\mingw_64\bin;%~dp0deps\qt\bin;C:\Qt\Tools\mingw1310_64\bin;%PATH%"
if not exist "%~dp0build\SerialStudio.exe" (
    echo build\SerialStudio.exe is missing. Build the workspace first.
    pause
    exit /b 1
)
start "" "%~dp0build\SerialStudio.exe" --config-dir "%~dp0build\unified-review-config"
