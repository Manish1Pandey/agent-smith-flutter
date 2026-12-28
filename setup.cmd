@echo off
rem Sets up AgentMaster on Windows, repairs what goes wrong, and starts it. Double-click this file. Run it again at any time.
if not exist "%~dp0setup.ps1" (
  echo The other files of AgentMaster are not here. Right-click the ZIP file, choose Extract All, and double-click setup.cmd in the new folder.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" %*
if "%errorlevel%"=="0" exit /b 0
echo.
echo If it says above that running scripts is disabled, the administrator of this computer does not allow it. Please ask them.
pause
