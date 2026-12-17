@echo off
setlocal enabledelayedexpansion

cd /d "%~dp0"

echo [1/3] Installing Python dependencies and PyInstaller...
set VGAMEPAD_SKIP_VIGEMBUS_INSTALL=true
python -m pip install --upgrade pip
python -m pip install -r requirements.txt pyinstaller

echo [2/3] Building standalone RacepadCompanion.exe...
python -m PyInstaller ^
  --noconfirm ^
  --clean ^
  --onefile ^
  --windowed ^
  --name RacepadCompanion ^
  --paths "%~dp0" ^
  --add-data "..\mobile\assets\acc_actions.json;mobile/assets" ^
  --hidden-import vgamepad ^
  --hidden-import pyvjoy ^
  --hidden-import irsdk ^
  --hidden-import PIL._tkinter_finder ^
  --collect-all vgamepad ^
  --collect-all pyvjoy ^
  --collect-all qrcode ^
  app.py

if errorlevel 1 (
  echo Build failed!
  exit /b 1
)

echo [3/3] Done! Executable created at:
echo %~dp0dist\RacepadCompanion.exe
endlocal
