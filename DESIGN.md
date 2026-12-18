---
name: "Racepad"
description: "Tactile Braun-inspired Daylight Putty desk instrument for zero-friction Android phone pairing and live Windows controller telemetry."
colors:
  vermilion-accent: "#B83A08"
  vermilion-edge: "#862804"
  vermilion-focus: "#EA580C"
  telemetry-orange: "#F97316"
  signal-green: "#136B33"
  signal-green-live: "#22C55E"
  signal-amber: "#B45309"
  signal-red: "#A61818"
  putty-canvas: "#EAE8E1"
  putty-rail: "#DFDDD4"
  putty-sidebar: "#E3E1D9"
  putty-inset: "#F5F4EE"
  putty-rule: "#C2BFB4"
  putty-rule-strong: "#A7A397"
  putty-lip: "#B5B1A3"
  putty-ink: "#181A1D"
  putty-muted: "#4F4D47"
  slate-well: "#141619"
  slate-well-border: "#2B313B"
  slate-well-rule: "#2D3440"
  slate-well-ink: "#E8ECF2"
  slate-well-muted: "#9BA5B4"
  qr-paper: "#FFFFFF"
typography:
  display:
    fontFamily: "JetBrains Mono, ui-monospace, Cascadia Mono, monospace"
    fontSize: "30px"
    fontWeight: 700
    lineHeight: 1
    letterSpacing: "0em"
    fontFeature: "tnum"
  headline:
    fontFamily: "Archivo, system-ui, -apple-system, Segoe UI, sans-serif"
    fontSize: "21px"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "-0.02em"
  title:
    fontFamily: "Archivo, system-ui, -apple-system, Segoe UI, sans-serif"
    fontSize: "18px"
    fontWeight: 800
    letterSpacing: "-0.015em"
  body:
    fontFamily: "Archivo, system-ui, -apple-system, Segoe UI, sans-serif"
    fontSize: "12.5px"
    fontWeight: 600
    lineHeight: 1.3
  label:
    fontFamily: "Archivo, system-ui, -apple-system, Segoe UI, sans-serif"
    fontSize: "11px"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "0.12em"
  keycap:
    fontFamily: "Archivo, system-ui, -apple-system, Segoe UI, sans-serif"
    fontSize: "12.5px"
    fontWeight: 700
    lineHeight: 1
    letterSpacing: "0.01em"
  mono-telemetry:
    fontFamily: "JetBrains Mono, ui-monospace, Cascadia Mono, monospace"
    fontSize: "12px"
    fontWeight: 700
    lineHeight: 1
    fontFeature: "tnum"
rounded:
  xs: "4px"
  sm: "5px"
  md: "6px"
  keycap: "7px"
  lg: "8px"
  xl: "10px"
  well: "12px"
  full: "999px"
spacing:
  2xs: "4px"
  xs: "6px"
  sm: "10px"
  md: "12px"
  lg: "18px"
  xl: "24px"
  2xl: "28px"
  sidebar: "360px"
components:
  keycap-default:
    backgroundColor: "{colors.putty-inset}"
    textColor: "{colors.putty-ink}"
    typography: "{typography.keycap}"
    rounded: "{rounded.keycap}"
    padding: "0 15px"
    height: "38px"
  keycap-active:
    backgroundColor: "{colors.vermilion-accent}"
    textColor: "{colors.qr-paper}"
    typography: "{typography.keycap}"
    rounded: "{rounded.keycap}"
    padding: "0 15px"
    height: "38px"
  keycap-demo:
    backgroundColor: "{colors.signal-green}"
    textColor: "{colors.qr-paper}"
    typography: "{typography.keycap}"
    rounded: "{rounded.keycap}"
    padding: "0 15px"
    height: "38px"
  telem-strip:
    backgroundColor: "{colors.putty-inset}"
    textColor: "{colors.putty-ink}"
    typography: "{typography.mono-telemetry}"
    rounded: "{rounded.md}"
    padding: "4px 12px"
    height: "34px"
  addr-plate:
    backgroundColor: "{colors.slate-well}"
    textColor: "{colors.slate-well-ink}"
    typography: "{typography.mono-telemetry}"
    rounded: "{rounded.lg}"
    padding: "10px 12px"
  deck-bar:
    backgroundColor: "{colors.putty-rail}"
    textColor: "{colors.putty-ink}"
    padding: "12px 28px"
  slate-bay:
    backgroundColor: "{colors.slate-well}"
    textColor: "{colors.slate-well-ink}"
    rounded: "{rounded.well}"
    padding: "14px 18px"
  pedal-pill:
    backgroundColor: "#111419"
    textColor: "{colors.slate-well-ink}"
    rounded: "{rounded.xl}"
    width: "72px"
    height: "152px"
  modal-card:
    backgroundColor: "{colors.putty-inset}"
    textColor: "{colors.putty-ink}"
    rounded: "{rounded.well}"
    padding: "18px 20px"
    width: "460px"
---

# Design System: Racepad

## Overview
**Creative North Star: "Putty Desk Atelier"**

Racepad treats PC controller pairing and live telemetry verification like a single-finish Braun desk instrument resting beside the monitor. Instead of floating cards, multi-theme switches, or explanatory helper essays, an exposed architectural grid locks warm Daylight Putty housing (`#EAE8E1` / `#DFDDD4` / `#E3E1D9`) around one permanently dark, recessed Anodized Slate telemetry bay (`#141619`).

This system explicitly rejects Gyropad chrome, nested stage cards, dark-neon SaaS dashboards, inline tuning sliders or drawers, synthetic CSS inset bevels, and decorative prose. Every primary bench surface sits flat against `1px` construction rules, physical mechanical keycaps depress across fixed pixel ledges, International Vermilion marks active physical state, and secondary configuration (`USB Tethering`, `XInput Pedals`, `ACC Shortcuts`) opens inside centered GSAP-animated hardware modals over `#modalBackdrop`.

**Key Characteristics:**
- Locked single-palette Daylight Putty (`#EAE8E1` / `#DFDDD4` / `#E3E1D9`) bench frame anchored around a permanently dark Anodized Slate test bay (`#141619`).
- Exposed `1px` construction rules partition the edge-to-edge header rail, left pairing sidebar, and right telemetry stage with zero nested cards or footer rails.
- Mechanical keycap ledges supply tactile click travel (`translateY(2px)` on press) while centered hardware modals (`USB Tethering`, `XInput Pedals`, `ACC Shortcuts`) animate over a blurred dark `#modalBackdrop`.
- Self-hosted `Archivo` headings and tabular `JetBrains Mono` readouts prevent numeric jitter during 90 Hz telemetry streaming, with zero AI-slop helper essays.
- Saturated International Vermilion and Signal Green appear strictly on active hardware switches, live LEDs, and real-time controller telemetry.

## Colors
Restrained matte Daylight Putty neutrals carry the outer desk housing so International Vermilion switches, Signal Green readiness, and Anodized Slate telemetry channels read instantaneously without visual noise.

### Primary
- **International Vermilion** (`#B83A08`): Reserved for checked driver/preset keycaps, active slate well buttons and capsules, the URI `Copy` tag, text selection tint (`rgba(184, 58, 8, 0.24)`), native caret/accent color, and live gear readout (`#hudGear`).
- **Vermilion Edge** (`#862804`): Border and depressed `1px` contact ledge beneath active vermilion keycaps.
- **Vermilion Focus** (`#EA580C`): Keyboard `:focus-visible` outlines, analog stick rim accents, active stage button borders, and URI row hover borders.

### Secondary
- **Telemetry Orange** (`#F97316`): Steering arc sweep stroke and wheel indicator dot inside the dark slate dial.
- **Signal Green** (`#136B33`): Active `Demo Drive` toggle fill, live streaming perimeter border around `slateBay`, `hw-led.live` border, and `READY` / `BTN` driver status (`--status-ok`).
- **Signal Green Live** (`#22C55E`): Active UDP packet status LED fill, live power glyph state, `SPEED` pedal channel fill, and transient gear-shift kick flash.
- **Signal Amber** (`#B45309`): Idle/waiting UDP link LED fill before packets arrive.
- **Signal Red** (`#A61818`): Watchdog trip LED fill and perimeter border, missing-driver alert strip (`errata-strip`), and `MISSING` driver status (`--status-bad`).
- **Channel Telemetry Literals**: Inside the dark slate well only, pedal channels encode Handbrake (`#F59E0B`), Clutch (`#38BDF8`), Brake (`#EF4444`), and Speed (`#22C55E`), while gamepad face glyphs use Xbox legend tints (`Y` `#FBBF24`, `X` `#60A5FA`, `A` `#34D399`, `B` `#F87171`).

### Neutral
- **Daylight Putty Shell**: Warm stone canvas (`#EAE8E1`), header rail (`#DFDDD4`), pairing sidebar (`#E3E1D9`), raised inset chips/keycaps/modals (`#F5F4EE`), keycap ledge (`#B5B1A3`), `1px` construction rules (`#C2BFB4` / `#A7A397`), primary ink (`#181A1D`), and muted labels (`#4F4D47`).
- **Anodized Slate Well**: Recessed well background (`#141619`), perimeter border (`#2B313B`), internal hairlines (`#2D3440`), instrument ink (`#E8ECF2`), muted sublabels (`#9BA5B4`), and recessed control sub-tones (`#1D222B` select, `#0D1014` URI plate, `#171B22` capsules/badges, `#111419` pedal well, `#101318` stick ring, `#1E242D` stick knob).
- **QR Optical Paper** (`#FFFFFF`): Pure matte white backing behind the QR matrix, `.usb-num` numerals, and active vermilion/green keycap text (`#FFFFFF`).

### Named Rules
**The Action-Only Saturation Rule.** Never paint decorative panels, headings, or inactive backgrounds in vermilion or telemetry accents; keep chromatic pigment restricted to engaged switches, status LEDs, and active controller telemetry.

**The Putty-and-Slate Contrast Rule.** Keep the entire outer workbench locked to light Daylight Putty (`#EAE8E1` / `#DFDDD4` / `#E3E1D9`, `color-scheme: light`) so the permanent Anodized Slate telemetry bay (`#141619`) and dark pairing address plate (`#141619`) carry immediate optical contrast without dual-theme switching.

## Typography
**Display / Body / Label-Mono Fonts:** Self-hosted `Archivo` (weights `500–800`, Latin and Latin-ext `.woff2` served from `/fonts/`) pairs geometric precision with industrial clarity for headings, keycaps, and step labels, while self-hosted `JetBrains Mono` (weights `500–700`, `.woff2`) enforces `tabular-nums` alignment across every live readout.

### Hierarchy
- **Display Readout** (`JetBrains Mono`, `700`, `30px`, `1.0` line-height, `tabular-nums`): Steering percentage readout centered under the arc dial (`steer-deg`).
- **Headline** (`Archivo`, `800`, `21px` desktop / `18px` mobile, `1.0` line-height, `-0.02em` tracking): Top rail brand wordmark (`Racepad`).
- **Title** (`Archivo`, `800`, `18px` desktop / `16px` mobile, `-0.015em` tracking): Dynamic stage status title (`Idle · UDP :5555`, `Demo · 90 Hz`, client address/Hz) and `15px` modal dialog headings (`.modal-title`).
- **Keycap & Input** (`Archivo`, `700`, `12.5px` desktop / `11.5px` mobile, `1.0` line-height, `0.01em` tracking): Physical mode keycaps, modal triggers, and preset switches.
- **Body & Ledger** (`Archivo`, `600`, `12px–13px`, `1.2–1.35` line-height): Driver ledger labels (`13px`), `shortcut-check` (`13px` `700`), USB modal steps and shortcut controls (`12.5px`), and driver/shortcut alerts (`12px`).
- **Section Label** (`Archivo`, `800`, `11px`, `1.0` line-height, `0.12em` tracking, uppercase): Standalone sidebar section headers (`PAIR PHONE`, `DRIVERS`).
- **Mono Telemetry** (`JetBrains Mono`, `600–700`, `11.5px–12px`, `1.0` line-height, `tabular-nums`): Host chip (`11.5px`), IP select (`12px`), URI plate (`11.5px`), driver state (`11.5px`), telemetry status strip (`12px` desktop / `10.5px` mobile), and hex button mask (`btnMask`).
- **Stage Micro-Legend** (`JetBrains Mono` / `Archivo`, `600–700`, `8px–10px` base scaled by `--stage-k`): Scaled capsule pills, pedal captions, stick labels, and custom button tags inside `phoneStage` (pedal/utility labels bump to `12px`/`11px` at `<=980px`).

### Named Rules
**The Tabular Telemetry Rule.** Every numeric indicator that updates during UDP polling (`host-chip`, `telem-strip`, `pedal-num`, `steer-deg`, `btnMask`, `drv-state`) must set `font-variant-numeric: tabular-nums` in `JetBrains Mono` so digits never shift horizontally at 90 Hz.

## Layout
A full-viewport two-row workstation grid (`grid-template-rows: auto 1fr`, `min-height: 100vh`) pairs an edge-to-edge `12px 28px` header rail with a 2-column desktop bench: a `360px` pairing and driver ledger sidebar on the left beside a fluid `1fr` controller test stage on the right, with no footer rail.

Inside the right stage (`padding: 18px 26px`), `phoneStage` maintains a `2.12 / 1` aspect ratio (`max-width: 920px`) centered inside `slateBay` (`min-height: 360px` desktop, `220px` mobile), dynamically scaling controller items via `--stage-k` (`clamp(0.60, width / 620, 1.42)`). Secondary tools (`USB Tethering`, `XInput Pedals`, `ACC Shortcuts`) stay out of the main flow and open in centered modal cards (`max-width: 460px`) inside `#modalBackdrop`.

Below `980px`, `.bench` collapses to a single column (`1fr`), `.pair-col` switches to a compact `94px 1fr` grid placing an `80x80px` QR code beside the IP plate, `.key-cluster` spans full width, and `.telem-strip` wraps into a `100%` justified readout row above `slateBay`.

### Named Rules
**The Single-Frame Bench Rule.** Keep primary pairing (QR + IP + driver state) and live input verification side-by-side inside the two-row desktop viewport without scrolling, tucking USB pairing steps, `XInput Pedals`, and `ACC Shortcuts` into centered GSAP modal popups (`#modalBackdrop`).

## Elevation & Depth
Workbench surfaces separate by **flat matte tonal stepping** (`--bar` -> `--sidebar` -> `--bg` -> `--inset` -> recessed `--well-bg`) and `1px` construction dividers (`--rule` / `--rule-strong`), while mechanical keycaps carry crisp pixel ledges and transient modal cards lift over a dimmed blurred backdrop.

- **Flat Workbench Panels**: Header rail, sidebar, QR well, address plate, status chips, and `slateBay` sit completely flat (`box-shadow: none`).
- **Mechanical Keycap Ledges & Modal Elevation (Shadow Vocabulary)**:
  - Keycap rest state: `0 2px 0 var(--cap-lip)` (`#B5B1A3`) creating a `2px` bottom keycap thickness.
  - Checked / active keycap: `0 1px 0 var(--accent-edge)` (`#862804`) paired with `transform: translateY(1px)`.
  - Demo active keycap: `0 1px 0 #0B4621` paired with `transform: translateY(1px)`.
  - Active keycap press: `0 0 0 var(--cap-lip)` paired with `transform: translateY(2px)` for full physical travel.
  - Center modal card (`.modal-card`): `0 2px 0 var(--cap-lip), 0 18px 40px rgba(0, 0, 0, 0.28)` floating over `#modalBackdrop` (`rgba(16, 18, 22, 0.56)` with `backdrop-filter: blur(4px)`).
- **Focus Ring**: `2px solid var(--accent-bright)` (`#EA580C`) with `2px` offset on `:focus-visible`.

### Named Rules
**The Flat Bench, Elevated Modal Rule.** Keep all docked workbench panels flat (`box-shadow: none`) with `1px` rules and `0 2px 0` keycap ledges, reserving backdrop blur (`backdrop-filter: blur(4px)`) and ambient drop elevation (`0 18px 40px rgba(0, 0, 0, 0.28)`) strictly for centered `#modalBackdrop` / `.modal-card` dialogs.

## Shapes
Hardware geometry balances crisp utility corners across the Daylight Putty shell against round instrument targets inside the recessed Anodized Slate well:
- **Micro Utility (`4px–5px`)**: `Copy` tag (`4px`), `RACEPAD`/`GAMEPAD` badge (`4px`), `.usb-num` step badge (`4px`), and dark IP select/URI rows (`5px`).
- **Status & Keycaps (`6px–7px`)**: Host/telemetry strips, errata strip, and shortcut inputs (`6px`); brand badge, tactile hardware keycaps, and USB step rows (`7px`).
- **Plates, Bays & Modals (`8px–12px`)**: Pairing address plate (`8px`); QR housing and pedal bar pillars (`10px`); primary `slate-bay` viewport and centered `.modal-card` dialogs (`12px`).
- **Instrument Circulars (`999px` / `50%`)**: Hardware capsule pills (`999px`), circular `35px` stage buttons, `102px` analog stick rings, `34px` stick knobs, and `8px` status LEDs (`50%`).

## Components

### Deck Header Rail (`deck-bar`, `brand-badge`, `host-chip`)
Edge-to-edge top workstation bar uniting the steering-wheel emblem, host status LED chip, driver keycap cluster, and modal/demo triggers.
- **Shape & Padding**: `12px 28px` padding (`9px 14px` mobile), `--bar` (`#DFDDD4`) fill, `1px solid var(--rule)` bottom border; `32x32px` (`28x28px` mobile) `7px`-radius dark `.brand-badge` (`#141619`); `6px`-radius `.host-chip` (`#F5F4EE`, `6px 11px` padding).
- **LED & States**: `8px` circular `.hw-led` transitions between idle Amber (`#B45309`), live Green (`#22C55E` with `#136B33` border), and watchdog Red (`#A61818` with `#7F1D1D` border).

### Tactile Keycap Toggle (`keycap`, `keycap-radio`)
Sculpted mechanical switch cap used for driver mode selection (`Xbox 360`, `vJoy Wheel`, `Both`), modal triggers (`USB`, `Pedals`, `Shortcuts`, `Close`), modal primary confirms (`Use USB IP`, `Save`), and `Demo Drive`.
- **Shape & Padding**: `7px` radius, `38px` min-height (`34px` mobile), `0 15px` padding (`0 13px` on `.ghost`; compact `28px` / `30px` inline variants for `USB` and `Close`), `1px solid var(--rule-strong)`.
- **States**: Hover darkens perimeter border to `var(--ink)` on fine-pointer devices; `:active` depresses `translateY(2px)` clearing the `2px` lip; checked/active `.on` fills `#B83A08` with `#FFFFFF` text and `1px` depressed `#862804` ledge; `Demo Active` fills `#136B33` with `#0B4621` ledge; GSAP springs active toggle pops (`0.18s–0.2s back.out(1.7)`).

### Pairing Address Plate & QR Housing (`qr-well`, `addr-plate`, `ip-select`, `uri-row`)
Matte white QR housing paired with an anodized dark mounting plate holding the Windows network adapter dropdown and one-click `racepad://` pairing URI button.
- **Shape & Padding**: `10px`-radius `#FFFFFF` `.qr-well` (`14px` padding, `168x168px` QR; `6px` / `80x80px` mobile); `8px`-radius `#141619` `.addr-plate` (`1px solid #2B313B`, `10px 12px` padding) containing `5px`-radius dark controls (`#1D222B` select, `#0D1014` URI row) and a `4px`-radius vermilion `Copy` tag (`#B83A08`).
- **States**: Hover highlights URI border to `#EA580C`; click copies URI to clipboard and flashes `Copied` with GSAP scale/opacity settle for `1400ms`.

### Driver Readiness Ledger (`drv-ledger`, `drv-row`, `errata-strip`)
Flush ruled list reporting `vJoy` button count and `Xbox 360 (ViGEmBus)` availability without enclosing boxes.
- **Shape & Padding**: `10px 0` rows (`5px 0` mobile) separated by `1px solid var(--rule)`; `.drv-state` maps `--status-ok` (`#136B33`) and `--status-bad` (`#A61818`); `.errata-strip` expands at `6px` radius, `10px 12px` padding, `#A61818` background, and `#FFFFFF` copy whenever a selected driver is missing.

### Telemetry Status Strip (`telem-strip`, `gear-val`)
Compact mono readout strip paired with `.stage-title` showing stream mode/Hz, live gear, engine RPM, and 32-bit hex button mask (`btnMask`).
- **Shape & Padding**: `6px` radius, `min-height: 34px` (`30px` mobile), `4px 12px` padding (`4px 9px` mobile), `var(--inset)` (`#F5F4EE`) fill, `1px solid var(--rule)` border, `10px` item gap separated by `#A7A397` pipe glyphs.
- **States**: `#hudGear` animates vertical shift ticks (`y: ±6`, `scale: 1.24`, `#22C55E` flash settling back to `#B83A08`) via GSAP when gear changes.

### Anodized Slate Test Well (`slate-bay`, `phone-stage`)
Permanently dark diagnostic viewport housing the scaled 2D phone controller mirror (`phoneStage`).
- **Shape & Padding**: `12px` radius, `min-height: 360px` (`220px` mobile), `14px 18px` padding (`10px` mobile), `#141619` fill, `1px solid #2B313B`.
- **States**: Border transitions to `#136B33` (`live`) during active UDP or demo streaming and `#A61818` (`wd`) when the watchdog zeroes inputs; mode/layout swaps stagger `.ctrl` elements via GSAP (`0.2s power2.out`).

### Telemetry Pedal Gauge & Steering Dial (`pedal-pill`, `steer-box`, `stick-ring`, `cbtn`, `cap`)
Live 60fps phone control primitives positioned proportionally inside `phoneStage`.
- **Shape & Size**: `72x152px` (`10px` radius) vertical pedal bar with bottom-anchored `scaleY` gradient fill and `18px` mono percentage; `144x94` rendered (`166x108` viewBox) SVG steering arc (`-112deg` to `+112deg`) with `#F97316` sweep and `30px` readout; `102px` analog stick ring with `34px` knob; `35px` circular utility/face buttons; `999px` capsule pills (`cap`).
- **States**: Active pedals tint perimeter border to channel hue and scale `0.975`; active buttons/capsules fill `#B83A08` (`#FFFFFF` text) and scale `0.92–0.95`; `gsap.quickTo` smooths continuous telemetry at `60–75ms` while respecting `prefers-reduced-motion`.

### Center Hardware Modal Dialog (`modal-backdrop`, `modal-card`, `usb-steps`, `shortcut-stack`)
Centered modal overlay housing `USB Tethering`, `XInput Pedals`, and `ACC Shortcuts` without cluttering the primary workbench.
- **Shape & Padding**: `#modalBackdrop` covers viewport at `z-index: 40` (`rgba(16, 18, 22, 0.56)`, `backdrop-filter: blur(4px)`); `.modal-card` (`max-width: 460px`, `12px` radius, `#F5F4EE` fill, `1px solid #A7A397`, `18px 20px` padding, `0 2px 0 #B5B1A3, 0 18px 40px rgba(0, 0, 0, 0.28)`); `.usb-steps li` uses `7px` radius (`#EAE8E1` fill, `9px 11px` padding) with `20x20px` `#141619` step squares; `.shortcut-row` uses `38px`-tall `6px`-radius `#EAE8E1` controls.
- **States**: GSAP animates backdrop fade (`0.18s power2.out`) and card rise/scale (`y: 12, scale: 0.95 -> 0, 1` in `0.24s power3.out`, opacity-only under `prefers-reduced-motion`), closes via `Close` button, backdrop click, or `Escape`, and restores focus to the triggering button.

## Do's and Don'ts

### Do:
- **Do** keep the workbench locked to Daylight Putty (`#EAE8E1` / `#DFDDD4` / `#E3E1D9`) with `color-scheme: light` around the permanently dark Anodized Slate test bay (`#141619`).
- **Do** restrict International Vermilion (`#B83A08`) strictly to active keycaps, `Copy` tags, active well controls, and live `#hudGear` telemetry.
- **Do** keep docked workbench panels flat (`box-shadow: none`) with `1px` construction rules (`#C2BFB4`) and `0 2px 0` bottom ledges on tactile keycaps.
- **Do** house secondary configuration (`USB Tethering`, `XInput Pedals`, `ACC Shortcuts`) in centered GSAP-animated `.modal-card` dialogs over `#modalBackdrop`, restoring trigger focus on close.
- **Do** serve self-hosted `Archivo` and `JetBrains Mono` (`tabular-nums`) and drive continuous steering/pedal motion through `gsap.quickTo` with `prefers-reduced-motion` parity.

### Don't:
- **Don't** reintroduce a dark/light theme switcher (`#themeBtn` / Studio Graphite shell), inline tuning sliders (`Gamma`/`Deadzone`/`Smoothing`), a Response Curve drawer, or a footer rail (`deck-foot`).
- **Don't** write explanatory helper essays, marketing blurbs, or redundant instructional paragraphs anywhere in the sidebar or modals.
- **Don't** introduce Gyropad chrome, purple accents, nested stage cards, dark-neon gradients, or decorative card grids.
- **Don't** place kickers or eyebrows above headings, invent unsequenced section numbers, or replace consistent inline SVGs with emoji or Unicode symbol glyphs.
- **Don't** swap in system display fonts or omit `tabular-nums` on telemetry digits or UDP diagnostics.
