@echo off
set STARTUP=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup
copy /Y "D:\racepad\pc\Racepad_Background.vbs" "%STARTUP%\Racepad_Background.vbs" >nul
echo Installed Racepad silent auto-start to Windows Startup!
start "" wscript.exe "%STARTUP%\Racepad_Background.vbs"
echo Open http://localhost:8765 in your browser.
pause
