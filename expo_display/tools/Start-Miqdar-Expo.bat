@echo off
rem Windows: opens the display full screen in Chrome (or Edge). Keep this file next to Miqdar-Expo.html.
rem Esc or Alt+F4 closes it. Set Windows to never turn off the screen while it runs.
set "PAGE=%~dp0Miqdar-Expo.html"
where chrome >nul 2>nul && (start "" chrome --kiosk --no-first-run "%PAGE%" & exit /b)
if exist "%ProgramFiles%\Google\Chrome\Application\chrome.exe" (start "" "%ProgramFiles%\Google\Chrome\Application\chrome.exe" --kiosk --no-first-run "%PAGE%" & exit /b)
if exist "%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe" (start "" "%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe" --kiosk --no-first-run "%PAGE%" & exit /b)
start "" msedge --kiosk "%PAGE%" --edge-kiosk-type=fullscreen
