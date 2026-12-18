# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

Primary users (confirmed): casual players pairing an Android phone quickly over Wi-Fi or Android USB tethering to play browser games (such as Slow Roads and Chrome web games) or Windows XInput controller games.

Secondary users (supported by existing backend): sim racers using vJoy 4-axis DirectInput mode, extended telemetry/sim gear reads, and Assetto Corsa Competizione (`ACC`) keyboard shortcuts.

## Product Purpose

Racepad turns an Android phone into a low-latency virtual racing wheel or dual-stick gamepad over UDP (`:5555`). The localhost PC Companion (`http://localhost:8765`) exists so a player can pair their phone cleanly, switch Windows controller output (`Xbox 360 ViGEmBus`, `vJoy`, or `Both`), verify live inputs on screen before entering a game, and adjust steering response or `ACC` shortcuts when needed.

## Positioning

A lightweight zero-hardware phone-to-PC controller companion that pairs by QR code or local IP over Wi-Fi hotspot or USB tethering, mirrors custom Android screen layouts live on desktop, and switches seamlessly between plug-and-play Xbox 360 XInput (for browser and arcade games) and 4-axis DirectInput (`vJoy`).

## Operating Context

Players launch the companion on a Windows PC desktop browser alongside a browser game tab or full-screen game setup. Pairing clarity, live input confirmation (steering arc, pedals, face buttons, gear shifters, sticks), and straightforward Xbox/vJoy status matter immediately; curve tuning (`Gamma`, `Deadzone`, `Smoothing`), bitmask telemetry, and `ACC` shortcuts act as supporting controls.

## Capabilities and Constraints

- Served directly as a single self-contained HTML/CSS/JS response from Python (`pc/web_ui.py`) over `HTTP/1.1` keep-alive with zero local npm/bundler build step; client animation uses `GSAP 3.14.2` (`Flip`, `quickTo`, `matchMedia`) via ESM CDN with safe fallback.
- Live backend endpoints: `GET /api/state`, `GET /api/qr?ip=...`, `POST /api/config`, and localhost-guarded `GET|POST /api/acc-shortcuts`.
- Local Demo mode synthesizes telemetry (`steer`, pedals, gear shifts, RPM) so animations and input response can be checked without a phone connected.
- 2D phone controller mirror (`phoneStage`) only; 3D WebGL cockpit rendering is explicitly excluded by user requirement.
- Preserves multi-IP network selection (`Wi-Fi` and USB tethering IPs), driver availability checks (`vJoy`, `Xbox 360 ViGEmBus`), XInput pedal mode (`Arcade` vs `Analog R-Stick Y`), response curve graph, and ACC shortcut keybinding editor.

## Brand Commitments

- Name: **Racepad** (`Racepad PC Companion`).
- Visual originality (explicit user constraint): completely distinct visual identity, layout architecture, and graphic grammar — no likeness, chrome, or layout borrowing from Gyropad or generic dark-neon AI-slop dashboards.

## Evidence on Hand

- Live localhost companion backend (`pc/server.py`, `pc/drivers.py`, `pc/protocol.py`, `pc/sim_telemetry.py`, `pc/web_ui.py`) and paired Android Flutter controller app (`mobile/lib/`).
- No commercial marketing copy, testimonials, pricing, or third-party benchmarks exist; none are to be invented.

## Product Principles

1. **Pair and play in seconds**: A casual player should immediately spot which network IP to pick, scan or copy the `racepad://` link, and know whether `Xbox 360` or `vJoy` is ready.
2. **Unmistakable live input truth**: Pedals, steering angle, gear paddles, sticks, and buttons mirror phone motion smoothly at 60fps via GSAP so readiness is obvious before launching a game.
3. **Casual-ready defaults, sim depth on demand**: Emphasize quick XInput pairing and live test feedback first while keeping gamma/deadzone/smoothing, response curves, and `ACC` shortcuts cleanly reachable without visual clutter.
4. **Original non-derivative identity**: Distinct editorial/functional craft grounded in physical and graphic references rather than copied companion screenshots or cliché neon card grids.
