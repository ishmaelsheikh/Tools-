@echo off
rem Launches CompareTool in its own app window (Microsoft Edge, built into Windows 11).
rem Nothing is installed; falls back to the default browser if Edge is not found.
setlocal
set "APP=%~dp0CompareTool.html"
set "URL=file:///%APP:\=/%"
set "EDGE=%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe"
if not exist "%EDGE%" set "EDGE=%ProgramFiles%\Microsoft\Edge\Application\msedge.exe"
if exist "%EDGE%" (
  start "" "%EDGE%" --app="%URL%" --window-size=1400,900
) else (
  start "" "%APP%"
)
endlocal
