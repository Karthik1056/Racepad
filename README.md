<div align="center">

# 🏎️ Racepad

**Turn your Android phone into a low-latency wireless sim-racing steering wheel, pedal box, and Xbox 360 gamepad over Wi-Fi or USB tethering.**

[![PC Tests](https://img.shields.io/badge/PC%20Tests-pytest-10B981?style=for-the-badge&logo=python&logoColor=white)](#testing)
[![Flutter App](https://img.shields.io/badge/Mobile-Flutter%20Android-A78BFA?style=for-the-badge&logo=flutter&logoColor=white)](#android-app-setup)
[![Windows Companion](https://img.shields.io/badge/PC%20Companion-vJoy%20%2B%20ViGEmBus-22D3EE?style=for-the-badge&logo=windows&logoColor=white)](#pc-companion-local-setup)
[![Release Workflow](https://img.shields.io/badge/Releases-.exe%20%2B%20.apk-F59E0B?style=for-the-badge&logo=githubactions&logoColor=white)](#building--uploading-the-windows-exe--android-apk)

</div>

---

## Table of Contents

1. [Overview & Architecture](#overview--architecture)
2. [Project Structure](#project-structure)
3. [PC Companion Local Setup (Python)](#pc-companion-local-setup-python)
4. [Local Web Dashboard (`localhost:8765`) & Auto-Start](#local-web-dashboard-localhost8765--auto-start)
5. [Android App Setup & Pairing](#android-app-setup--pairing)
6. [Complete Settings Reference (What Every Setting Does)](#complete-settings-reference-what-every-setting-does)
   - [Mobile App Settings](#mobile-app-settings)
   - [In-Drive & Layout Editor Controls](#in-drive--layout-editor-controls)
   - [PC Companion Settings (GUI & Web UI)](#pc-companion-settings-gui--web-ui)
7. [Assetto Corsa Competizione (ACC) & Telemetry Setup](#assetto-corsa-competizione-acc--telemetry-setup)
8. [Building & Uploading the Windows `.exe` & Android `.apk`](#building--uploading-the-windows-exe--android-apk)
9. [UDP Wire Protocol Reference](#udp-wire-protocol-reference)
10. [Testing & Troubleshooting](#testing--troubleshooting)

---

## Overview & Architecture

**Racepad** consists of two real-time components communicating over UDP on your local network (Wi-Fi or Android USB tethering):

1. **Android App (`mobile/`)** — A Flutter + native Android Kotlin application using `TYPE_GAME_ROTATION_VECTOR` (with `TYPE_ROTATION_VECTOR` fallback) for gravity-aligned, continuously unwrapped steering (`180°`–`1080°`), multi-touch spring-loaded analog pedals, customizable drag-and-drop layouts, haptic feedback, driving screen-pinning/DND lock, and a live telemetry dash.
2. **Windows PC Companion (`pc/`)** — A Python server that receives 60–120 Hz UDP input packets, enforces a **500 ms fail-safe watchdog** (automatically zeroing all axes and releasing buttons if packets stop), feeds virtual Windows controllers (**vJoy DirectInput** and/or **ViGEmBus Xbox 360 XInput**), fires focus-checked **ACC keyboard shortcuts**, streams live **ACC / iRacing RPM & gear telemetry** back to the phone, and serves a live mirrored **Web UI** at `http://localhost:8765`.

```mermaid
flowchart LR
    Phone["📱 Android App<br/>Sensors + Multi-Touch"] -->|"24B UDP Frames (60-120 Hz)<br/>+ Layout & Shortcuts (:5555)"| Server["🖥️ PC Companion<br/>pc/server.py + 500ms Watchdog"]
    Sim["🏁 ACC Shared Memory / iRacing IRSDK"] -->|"Gear, RPM, Shift Light"| Server
    Server -->|"RT Telemetry Echo"| Phone
    Server -->|"DirectInput (4-Axis + 32 Btns)"| vJoy["🎛️ vJoy Driver"]
    Server -->|"XInput (Xbox 360 Pad)"| ViGEm["🎮 ViGEmBus Driver"]
    Server -->|"SendInput (ACC Focus Only)"| ACCKeys["⌨️ ACC Hotkeys"]
    Server <-->|"Live Mirror + Config + QR"| WebUI["🌐 http://localhost:8765<br/>+ Tkinter Desktop GUI"]
```

---

## Project Structure

```text
racepad/
├── .github/workflows/
│   └── release.yml                  # Auto-builds Windows .exe + Android .apk and uploads to GitHub Releases
├── .gitignore                       # Keeps build caches, APKs, and __pycache__ out of git
├── AGENTS.md                        # Repository developer & style guidelines
├── README.md                        # Project documentation (this file)
├── racepad-driving-preview.html     # Standalone browser mockup to preview pedal & button interaction
├── mobile/                          # Flutter Android application
│   ├── assets/acc_actions.json      # 64-slot ACC action catalog (Electronics, Pit, Lights, MFD, Camera, VR)
│   ├── android/app/src/main/kotlin/com/racepad/racepad/
│   │   └── MainActivity.kt          # Native Android sensor fusion, haptics, wake-lock, task pinning & DND lock
│   ├── lib/
│   │   ├── main.dart                # App bootstrap & OLED dark theme
│   │   ├── models/                  # ControllerSettings, InputState + PacketEncoder, LayoutConfig
│   │   ├── screens/                 # ControllerScreen, SetupModal, AccActionPicker, QrScannerScreen
│   │   ├── services/                # UdpService, SensorService, StorageService, NativeBridge
│   │   ├── utils/tuning_math.dart   # Deadzone, saturation, gamma, EMA smoothing & pedal curves
│   │   └── widgets/                 # SpringPedal, SteeringArc, AccWheelFace/TelemetryDash, Thumbstick, EditableControl
│   └── test/protocol_and_math_test.dart
└── pc/                              # Windows PC Companion (Python)
    ├── app.py                       # Main entry point (Tkinter Desktop GUI + Web UI + CLI flags)
    ├── server.py                    # Threaded UDP listener, LAN discovery, 500 ms watchdog, telemetry snapshot
    ├── protocol.py                  # Binary packet pack/unpack + sequence deduplication tracker
    ├── drivers.py                   # VJoyBackend (native DLL / pyvjoy) & ViGEmXInputBackend (vgamepad)
    ├── curves.py                    # PC-side deadzone, gamma curve, and EMA smoothing helpers
    ├── web_ui.py                    # Built-in HTTP server (http://localhost:8765) with live layout mirror
    ├── acc_shortcuts.py             # Focus-gated Windows SendInput hotkey dispatcher for ACC
    ├── sim_telemetry.py             # Reads ACC shared memory (acpmf_*) & iRacing IRSDK for phone gear/RPM dash
    ├── build_exe.bat                # One-click local PyInstaller script -> pc/dist/RacepadCompanion.exe
    ├── Install_AutoStart.bat        # Installs silent background auto-start into Windows Startup
    ├── Racepad_Background.vbs       # Launches `pythonw.exe app.py --web` silently with no console window
    ├── requirements.txt             # Python dependencies
    └── tests/                       # pytest unit & integration tests
```

---

## PC Companion Local Setup (Python)

### 1. Install Virtual Controller Drivers (Windows)

Install one or both Windows kernel drivers depending on your games:

| Driver | Best For | Setup Notes |
| :--- | :--- | :--- |
| **ViGEmBus** (`Xbox 360 Controller`) | Forza Horizon, F1, arcade racers, general XInput games | Installed automatically with `vgamepad` unless skipped; works plug-and-play in any Xbox-controller game. |
| **vJoy** (`DirectInput Wheel`) | Assetto Corsa, Assetto Corsa Competizione, iRacing, ETS2/ATS | Open **Configure vJoy** → enable **Device 1** → enable axes **X, Y, Z, Rx, Ry** (and Slider0 if needed) and set **Number of Buttons = 32**. |

> **Note:** Check driver status live inside the PC Companion under **VIRTUAL DRIVERS** (`READY` in green vs `MISSING` in red).

### 2. Install Python Dependencies

Requires **Python 3.10+** (tested on Python 3.12) on Windows:

```powershell
cd D:\racepad\pc
# Optional: skip bundled ViGEmBus installer if ViGEmBus is already installed on your PC
$env:VGAMEPAD_SKIP_VIGEMBUS_INSTALL = "true"
python -m pip install -r requirements.txt
```

### 3. Run the PC Companion Locally

| Command | What It Launches |
| :--- | :--- |
| `python app.py` | **Tkinter Desktop GUI** + **UDP server (`:5555`)** + **Web Dashboard (`http://localhost:8765`)** |
| `python app.py --web` | **Headless mode** (no Tkinter window): runs UDP server (`:5555`) + Web Dashboard (`http://localhost:8765`) |
| `python app.py --port 5555 --web-port 8765` | Customizes the UDP listening port and localhost Web UI port |

### 4. Allow UDP Port 5555 in Windows Firewall (First Run)

If the phone cannot auto-discover or reach your PC over Wi-Fi, allow inbound UDP traffic on port `5555` in an **Administrator PowerShell**:

```powershell
New-NetFirewallRule -DisplayName "Racepad UDP 5555" -Direction Inbound -Protocol UDP -LocalPort 5555 -Action Allow
```

> **USB Tethering Tip:** Plug the phone in via USB, enable **USB Tethering** on Android, select the `192.168.42.x` / USB adapter IP from the IP dropdown in the PC Companion, and scan the QR code for near-zero jitter.

---

## Local Web Dashboard (`localhost:8765`) & Auto-Start

Whenever `app.py` runs (with or without `--web`), it serves a local control panel at:

👉 **`http://localhost:8765`** *(bound strictly to `127.0.0.1` for local PC safety)*

What you can do on the Web Dashboard:
- **Live Phone Layout Mirror:** Displays your exact phone button positions, custom labels, steering dial, pedal fill percentages, thumbsticks, and active buttons in real time (`45 ms` poll).
- **QR Code & Network Adapter Picker:** Switch between Wi-Fi, Ethernet, or USB Tethering IPv4 addresses and scan the generated `racepad://<ip>:<port>` QR code.
- **Driver Switching & Tuning:** Toggle `Xbox 360 (XInput)`, `vJoy (4-Axis Wheel)`, or `Both`, adjust `PC Gamma`, `PC Deadzone`, and `PC Smoothing` with a live SVG response curve preview.
- **ACC Keyboard Shortcuts:** Enable keyboard shortcuts for the currently connected phone and customize key combinations (e.g., `Shift+T`, `Ctrl+B`, `Alt+L`).

### Silent Windows Startup (Optional)

Run the companion silently in the background every time you log into Windows:

1. Verify `D:\racepad\pc\Racepad_Background.vbs` points to your repository path (`pythonw.exe D:\racepad\pc\app.py --web`).
2. Double-click **`pc\Install_AutoStart.bat`** (or run it from CMD/PowerShell).
3. It copies `Racepad_Background.vbs` into `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup` and starts the background web companion immediately at `http://localhost:8765`.

> To preview UI pedal/button behavior in any browser without Python or Android running, open [`racepad-driving-preview.html`](racepad-driving-preview.html).

---

## Android App Setup & Pairing

### Build & Install from Source

```powershell
cd D:\racepad\mobile
flutter pub get
flutter run                   # Install & launch directly on USB-debugging Android device
flutter build apk --release   # Build release APK at mobile/build/app/outputs/flutter-apk/app-release.apk
```

*(Or download the pre-built `Racepad-Android.apk` from [GitHub Releases](https://github.com/Karthik1056/Racepad/releases).)*

### Connect Phone to PC

1. Start the PC Companion (`python app.py`, `python app.py --web`, or `RacepadCompanion.exe`).
2. Ensure your phone and PC are on the **same Wi-Fi network** or connected via **USB Tethering**.
3. Open **Racepad** on Android → tap **SETUP** → under **1. PC Connection & Controller Mode**, either:
   - Tap **QR** and scan the QR code shown on the PC Companion / `http://localhost:8765`, **or**
   - Tap **Auto-Find** to broadcast a LAN discovery probe on port `5555`, **or**
   - Enter the PC IP address and port manually.
4. Tap **Save**, then tap the **Power** button (`Power / Recenter`) on the main screen to start streaming.
   - If `PC IP` is left at the default `192.168.1.100`, tapping **Power** automatically runs LAN discovery first.
   - Hold the phone straight in landscape when connecting if **Auto-Recenter on Connect** is enabled.

---

## Complete Settings Reference (What Every Setting Does)

### Mobile App Settings

Opened via **SETUP** on the controller screen (`mobile/lib/screens/setup_modal.dart`). Settings are saved locally on the device via `SharedPreferences`.

#### 1. PC Connection & Controller Mode

| Setting | Range / Options | What It Does |
| :--- | :--- | :--- |
| **PC IP Address** | IPv4 string (default `192.168.1.100`) | Destination IP of the Windows PC running the Racepad companion. |
| **UDP Port** | Integer (default `5555`) | UDP port used for input frames, ping RTT, LAN discovery, telemetry, and layout sync. |
| **Auto-Find** | Action button | Broadcasts a 4-byte `0x5252` probe to `255.255.255.255` and fills in the responding PC's IP. |
| **QR** | Action button | Opens camera scanner to parse `racepad://<ip>:<port>` QR codes from the PC GUI/Web UI. |
| **Controller Layout** | `Racepad (Wheel + pedals)` / `Gamepad (Dual sticks)` | Switches between motion-steered sim racing wheel mode (`mode=0`) and dual-thumbstick controller mode (`mode=1`). |
| **Purple accent lighting** | `On` / `Off` (default `Off`) | Switches Racepad appearance to the accented `v2Appearance` theme (`AccWheelFace` / purple trim vs reference flat OLED theme). |
| **UDP Polling Rate** | `60 Hz` / `90 Hz` (default) / `120 Hz` | Controls how many UDP input frames per second the phone transmits. Higher Hz lowers latency on clean Wi-Fi/USB; `60 Hz` reduces Wi-Fi congestion. |
| **Auto-Recenter on Connect** | `On` (default) / `Off` | Automatically sets the phone's current tilt angle to `0°` straight whenever you start streaming. |

#### 2. Layout Editor & Saved Presets

| Setting / Action | Options | What It Does |
| :--- | :--- | :--- |
| **Combine gear shifters** | `On` / `Off` | When **On** (default), `GEAR v` and `GEAR ^` move together as one capsule. When **Off**, they split into independent left/right paddle shifters (`gear_down`, `gear_up`). |
| **Open Layout Editor** | Action button | Enters live **Edit Mode** over your active controller screen. |
| **Save as New / Update** | Preset dialog | Saves the current control placements, scales, visibility, custom buttons/sliders, custom labels, and steering/pedal tuning as a named preset. |
| **Use Assetto Corsa Competizione layout** | Preset button (Racepad mode) | Installs and loads the built-in **Assetto Corsa Competizione Wheel** layout with 19 dedicated racing buttons (`TC +/-`, `ABS +/-`, `BIAS +/-`, `MAP +/-`, `PIT LIM`, `IGNITION`, `STARTER`, `WIPERS`, `LIGHTS`, `FLASH`, `RAIN`, `LOOK BACK`, `MFD`, `DOWN`, `UP`), pedals, and round telemetry dash. |
| **Reset to Default** | Action button | Restores all positions, scales, labels, and custom controls for the active mode back to defaults. |
| **Saved Layouts** | Chips (Tap to load / `×` to delete) | Switches between saved layout + tuning presets for the current mode. |

#### 3. Steering Presets & Calibration

Quick-apply chips configure steering angle and curve together:
- **Sim Racing (`900°`)**: `900°` display lock, `135°` physical tilt, `1.0%` deadzone, `100%` saturation, `1.00` gamma, `8%` smoothing, `linear` pedals.
- **F1 / GT3 (`360°`)**: `360°` display lock, `90°` physical tilt, `1.5%` deadzone, `100%` saturation, `1.15` gamma, `5%` smoothing, `linear` pedals.
- **Arcade / Forza (`270°`)**: `270°` display lock, `65°` physical tilt, `4.0%` deadzone, `95%` saturation, `1.35` gamma, `15%` smoothing, `progressive` pedals.
- **Truck Sim (`900°`)**: `900°` display lock, `270°` physical tilt, `3.5%` deadzone, `100%` saturation, `1.60` gamma, `20%` smoothing, `progressive` pedals.

| Setting | Range / Options | What It Does |
| :--- | :--- | :--- |
| **Set center** | Action button | Zeroes the unwrapped gyro roll sensor to your current phone angle (`0°`). |
| **Use current tilt for full lock** | Action button (`>= 30°` tilt) | Captures your current physical wrist angle as `Sensitivity (Physical Tilt for Full Lock)`. |
| **Displayed Steering Lock Angle** | `180°`, `270°`, `360°`, `540°`, `900°` (def), `1080°` | Sets the visual on-screen wheel degree range (`±halfLock`). Match this to your in-game steering lock setting. |
| **Sensitivity (Physical Tilt for Full Lock)** | `30°`–`360°` (default `90°`) | How many physical degrees you rotate the phone left/right to reach 100% steering output. Lower = sharper/faster steering; higher = finer precision. |
| **Center Deadzone** | `0.0%`–`20.0%` (default `2.0%`) | Ignores tiny hand wobbles around `0°` straight and smoothly rescales remaining travel from `0%`. |
| **Outer Saturation** | `50%`–`100%` (default `100%`) | Reaches 100% lock earlier than your full physical tilt (e.g., `85%` hits full lock at `85%` of `physicalMaxTiltDeg`). |
| **Linearity / Gamma Curve** | `0.50`–`2.50` (default `1.00`) | Shapes steering response (`sign * |x|^gamma`). `1.00` is linear; `>1.00` softens center sensitivity for high-speed straights; `<1.00` sharpens initial turn-in. |
| **Smoothing / Damping** | `0%`–`80%` (default `10%`) | Exponential moving average (EMA) low-pass filter on the phone. `0%` = zero added latency; higher = steadier hand motion. |
| **Invert Steering Axis** | `On` / `Off` (default `Off`) | Reverses left/right steering polarity. |

#### 4. Pedals, Thumbsticks & Haptics

| Setting | Range / Options | What It Does |
| :--- | :--- | :--- |
| **Pedal Test Preview** | Interactive widgets | Live Brake & Throttle test sliders inside Settings so you can feel curves, travel, and relative mode before driving. |
| **Relative throttle** | `On` / `Off` (default `Off`) | When **On**, touching anywhere on the Throttle pedal starts at `0%` and dragging adds throttle relative to touch start. When **Off**, position along the pedal maps directly (`0–100%`). |
| **Relative brake** | `On` (default) / `Off` | Same relative touch-drag modulation for the Brake pedal, preventing sudden 100% brake lockups when tapping quickly. |
| **Maximum brake output** | `1%`–`100%` (default `100%`) | Caps peak brake output (useful if a car/sim locks wheels before 100% pedal travel). |
| **Brake curve** | `Linear` / `Progressive` (def) | Overrides the shared pedal curve for the Brake pedal only (`Progressive` raises output to power `1.45` for finer trail-braking). |
| **Brake start deadzone** | `0.0%`–`15.0%` (default `0.0%`) | Brake-specific initial deadzone before braking registers. |
| **Brake end saturation** | `70%`–`100%` (default `90%`) | Brake-specific upper limit where full `maxBrakePct` is reached early. |
| **Analog brake travel** | `30%`–`100%` (default `100%`) | Scales the physical drag distance needed on the Brake slider to reach full input. |
| **Reverse Pedal Slide** | `On` (default) / `Off` | **On**: drag top → bottom (`pull down`) = `0% → 100%`. **Off**: drag bottom → top (`slide up`) = `0% → 100%`. Applies to `H-BRAKE`, `CLUTCH`, `BRAKE`, and `SPEED`. |
| **Pedal Start Deadzone** | `0.0%`–`15.0%` (default `2.0%`) | Shared deadzone for `H-BRAKE`, `CLUTCH`, and `SPEED` (and Brake if brake-specific deadzone is unset). |
| **Pedal End Saturation** | `70%`–`100%` (default `100%`) | Shared outer saturation where pedals reach `100%` before the physical edge. |
| **Thumbstick Deadzone (Gamepad Mode)** | `0%`–`25%` (default `6%`) | Center deadzone for the dual virtual analog sticks (`LS`, `RS`) in Gamepad mode. |
| **Shared pedal response curve** | `Linear` (default) / `Progressive` | Selects linear (`1:1`) or progressive (`x^1.45`) curve for throttle, clutch, and handbrake. |
| **Haptic Feedback (Master)** | `On` (default) / `Off` | Master switch for Android vibration effects. Sub-toggles: **0° Center Tick**, **Gear Shift**, **100% Pedal Limit**, and **Button Tap**. |
| **Keep Screen On (WakeLock)** | `On` (default) / `Off` | Sets Android `FLAG_KEEP_SCREEN_ON` so the display never dims or sleeps mid-race. |

---

### In-Drive & Layout Editor Controls

- **Telemetry Dash & `Drive / Pit` Toggle (`controller_screen.dart`)**:
  - Tap **`• RACEPAD •`** (or the center badge) to toggle the round **Telemetry Dash** showing live **Gear**, **RPM LEDs**, **Shift Light flash**, and signed **Steering Angle**.
  - In **Reference Racepad** mode, tap **Drive / Pit controls** to switch between driving buttons (`LIGHTS`, `HORN`, `CAM`, D-pad, `Y/X/A/B`) and pit/secondary controls.
- **Driving Lock (`🔒 Lock controls`)**:
  - Locks Setup/Power/Edit buttons during a race, hides system navigation/status bars (`IMMERSIVE_STICKY`), starts Android **Screen Pinning (`startLockTask`)**, and activates **Do Not Disturb** (if DND Policy Access is granted via the prompt) so notifications and accidental swipes never interrupt a stint.
- **Layout Editor (`Edit Mode`)**:
  - **Drag** any built-in or custom control anywhere (`xPct: 0.05..0.95`, `yPct: 0.06..0.94`) with optional **Grid Snap**.
  - **Scale** any selected control from `0.60x` to `1.60x`.
  - **Double-tap** or select **Edit Labels / Rename** to customize button labels (including `Y/X/A/B`, `D-Pad`, pedals, and custom buttons).
  - **Hide / Restore** built-in controls (`Setup` stays protected so you can never lock yourself out).
  - **Add** custom **Round Buttons** (mapped to vJoy buttons `20–32` or `LB/RB/L3/R3`), **Analog Sliders** (`H-Brake`, `Clutch`, `Brake`, `Speed`, or `Axis 0–3`), or **ACC Actions** (`vJoy Button` or `Keyboard Shortcut`).

---

### PC Companion Settings (GUI & Web UI)

| Setting | Range / Options | What It Does |
| :--- | :--- | :--- |
| **Pairing IP Selector** | Detected non-loopback IPv4 interfaces | Selects which PC network adapter (Wi-Fi, LAN, or USB tether) is encoded into the QR code (`racepad://<ip>:<port>`). |
| **Active Output Driver** | `Xbox 360 (XInput)` / `vJoy (4-Axis Wheel)` / `Both` | Chooses which virtual Windows controller(s) receive live frames. Unselected ViGEmBus pads are cleanly unplugged to avoid duplicate controller conflicts in games. |
| **XInput Pedals Preset** *(Racepad Mode on Xbox 360)* | `Arcade (LB / RB)` / `Analog R-Stick Y` | **Arcade**: Brake → `LT`, Throttle → `RT`, Clutch (`>50%`) → `LB`, H-Brake (`>50%`) → `RB`, Shifters → `X`/`B`. **Analog R-Stick Y**: keeps analog Clutch (`+RY`) and Handbrake (`-RY`) on the Right Stick Y-axis, moving Shifters to `LB`/`RB`. |
| **PC Gamma** | `0.50`–`2.50` (default `1.00`) | Additional PC-side gamma curve applied to `axis0` (steering / left stick X) after phone processing. Keep at `1.00` if tuning on the phone. |
| **PC Deadzone** | `0.0%`–`20.0%` (default `0.0%`) | Additional PC-side center deadzone applied to `axis0`. |
| **PC Smoothing** | `0%`–`80%` (default `0%`) | Additional PC-side EMA smoothing applied to `axis0`. |
| **ACC Keyboard Shortcuts** | `Enable ACC shortcuts` + Action/Chord editor | When enabled for the connected phone in Racepad mode, maps custom shortcut buttons (`0x5254` frames) to Windows `SendInput` keystrokes (`Ctrl`/`Shift`/`Alt` + key). **Safety check:** keys are only sent while `AC2-Win64-Shipping.exe` or `acc.exe` is the foreground window. Saved to `%LOCALAPPDATA%\Racepad\acc-shortcuts.json`. |

---

## Assetto Corsa Competizione (ACC) & Telemetry Setup

### Option A: vJoy 32-Button Wheel Setup (Recommended for Hold Controls like Starter)
1. Open **Configure vJoy** → set **Device 1** to **32 buttons** with **X, Y, Z, Rx, Ry** axes enabled, then restart the PC companion and select **vJoy (4-Axis Wheel)**.
2. On the phone, open **Settings → Use Assetto Corsa Competizione layout** (or open **Layout Editor → Add → ACC Actions** and bind controls to **vJoy Button**).
3. In **ACC → Options → Controls**, map:
   - **Steer** → vJoy `X` axis
   - **Throttle** → vJoy `Y` axis (`SPEED` pedal)
   - **Brake** → vJoy `Z` axis (`BRAKE` pedal)
   - **Clutch** → vJoy `Rx` axis (`CLUTCH` pedal)
   - **Handbrake** (if used) → vJoy `Ry` axis (`H-BRAKE` pedal)
   - Press each Racepad button (`TC+`, `TC-`, `ABS+`, `Pit Limiter`, `Starter`, etc.) to bind its vJoy button number (`1–32`).

### Option B: ACC Keyboard Shortcuts (One-Shot Hotkeys)
1. In **Layout Editor → Add → ACC Actions**, pick an action (e.g., `TC Increase`, `Pit Limiter`, `Flash Headlights`) and choose **Keyboard shortcut**.
2. Connect the phone in **Racepad** mode, open `http://localhost:8765` → expand **ACC keyboard shortcuts** → check **Enable ACC shortcuts**.
3. Adjust key combinations in the dashboard if your ACC bindings differ from `mobile/assets/acc_actions.json` defaults.
4. *Note:* Shortcuts trigger a one-shot key press while ACC is focused. Always use a **vJoy button** for hold-to-activate actions such as **Starter**.

### Live Telemetry (Gear, RPM & Shift Light)
`pc/sim_telemetry.py` automatically reads local shared memory while driving on track:
- **Assetto Corsa / Assetto Corsa Competizione:** Reads `Local\acpmf_graphics`, `Local\acpmf_physics`, and `Local\acpmf_static` (shift light triggers at `95%` of max RPM).
- **iRacing:** Reads live `Gear`, `RPM`, and `PlayerCarSLShiftRPM` via `pyirsdk` when `IsOnTrack` is active.

---

## Building & Uploading the Windows `.exe` & Android `.apk`

> **Why binaries aren't committed into git:** Android APKs (~170 MB) exceed GitHub's 100 MB per-file git limit, and build artifacts belong in **GitHub Releases**. This repo includes both a local `.exe` builder and a GitHub Actions workflow that builds and uploads both `.exe` and `.apk` automatically.

### Method 1: Automated Build & Upload via GitHub Actions (Recommended)

The workflow [`.github/workflows/release.yml`](.github/workflows/release.yml) builds `RacepadCompanion.exe` on `windows-latest` and `Racepad-Android.apk` on `ubuntu-latest`, then creates a GitHub Release with both files attached.

**From GitHub Web UI (zero CLI setup):**
1. Go to your repo on GitHub → **Actions** tab → **Build & Release Racepad**.
2. Click **Run workflow**, enter a version tag (e.g., `v1.0.0`), and click **Run workflow**.
3. Once complete, download `RacepadCompanion.exe` and `Racepad-Android.apk` from the **Releases** page.

**Or by pushing a git tag:**
```powershell
git tag v1.0.0
git push origin v1.0.0
```

### Method 2: Build the `.exe` Locally & Upload Manually

1. Run the PyInstaller build script from PowerShell or Command Prompt:
   ```powershell
   cd D:\racepad\pc
   .\build_exe.bat
   ```
   This installs PyInstaller and creates **`D:\racepad\pc\dist\RacepadCompanion.exe`** with `acc_actions.json`, `vgamepad` (`ViGEmClient.dll`), `pyvjoy`, `qrcode`, and `Tkinter` bundled inside.

2. **Run the `.exe` locally:**
   - Double-click `RacepadCompanion.exe` for the Desktop GUI + Web Dashboard (`http://localhost:8765`).
   - Or run `.\RacepadCompanion.exe --web` for headless Web UI mode only.

3. **Upload the `.exe` (and `.apk`) to GitHub Releases manually:**
   - **Web UI:** Open **Releases → Draft a new release**, enter tag `v1.0.0`, drag & drop `pc\dist\RacepadCompanion.exe` (and optionally `mobile\build\app\outputs\flutter-apk\app-release.apk`), then click **Publish release**.
   - **Or via GitHub CLI (`gh`):**
     ```powershell
     gh auth login
     gh release create v1.0.0 D:\racepad\pc\dist\RacepadCompanion.exe --title "Racepad v1.0.0" --notes "Windows PC Companion executable"
     ```

---

## UDP Wire Protocol Reference

All multi-byte integers are **little-endian**.

| Packet Type | Magic | Payload Format | Direction | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| **Input Frame** | `0x5250` (`RP`) | `<HBB I hhhh BBBB I` (`24 B`) | Phone → PC | Mode (`0` Racepad / `1` Gamepad), `seq`, 4 signed int16 axes (`-32767..32767`), 4 pedal bytes (`0..100`), 32-bit button mask |
| **Ping / Hostname** | `0x5251` (`RQ`) | `<HIH` (`8 B`) + UTF-8 hostname | Bidirectional | Measures RTT latency (2 Hz) & displays PC hostname on phone Status Pill |
| **LAN Discovery** | `0x5252` (`RR`) | `<HH` → `<HHH` + hostname | Broadcast → PC | Auto-Find PC IP (`255.255.255.255:5555`) |
| **Layout Sync** | `0x5253` (`RS`) | `<HBB` + UTF-8 JSON | Phone → PC | Mirrors custom positions, labels, and added controls to `http://localhost:8765` |
| **ACC Shortcuts** | `0x5254` (`RT`) | `<HBBIII` (`16 B`) | Phone → PC | Sequence + 64-bit shortcut slot state (rising-edge triggered) |
| **Sim Telemetry** | `RT?` / `RT+` | `4 B` or `8 B` (`RT` + gear, light, RPM, shift RPM) | Phone ↔ PC | Drives live phone Gear / RPM / Shift Light dial (`10 Hz`) |

---

## Testing & Troubleshooting

### Run Tests

```powershell
# PC companion unit & integration tests
cd D:\racepad\pc
python -m pytest -v

# Flutter mobile tests & lint
cd D:\racepad\mobile
flutter analyze
flutter test
```

### Troubleshooting

- **Phone says "No PC found via broadcast":** Ensure phone and PC are on the same subnet (avoid guest Wi-Fi client isolation), allow **UDP port `5555`** in Windows Firewall, or use **QR** scan / USB Tethering.
- **`vJoy Wheel` shows `MISSING`:** Verify vJoy is installed at `C:\Program Files\vJoy\x64` (`vJoyInterface.dll`), enabled in **Configure vJoy**, and Device 1 is not already acquired by another app.
- **`ViGEmBus Xbox 360` shows `MISSING`:** Reinstall `vgamepad` without `VGAMEPAD_SKIP_VIGEMBUS_INSTALL=true` or install the ViGEmBus driver manually.
- **Controls keep steering after phone disconnects:** The PC Companion watchdog resets all axes and releases all buttons automatically within **500 ms** of packet timeout.
- **ACC shortcuts don't trigger keys:** Verify **Enable ACC shortcuts** is checked in `http://localhost:8765`, the phone is in **Racepad** mode, and **Assetto Corsa Competizione** (`AC2-Win64-Shipping.exe`) is the focused foreground window.
