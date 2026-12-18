"""Built-in localhost Web UI server for Racepad PC Companion (live mirrored phone layout)."""

import base64
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
import json
from pathlib import Path
import socket
import threading
from typing import Any
from urllib.parse import parse_qs, urlparse

import qrcode

from drivers import ControllerBackend, ProcessingConfig
from protocol import MODE_GAMEPAD
from server import RacepadServer, get_local_ipv4_addresses

_FONT_DIR = Path(__file__).resolve().parent / "fonts"
_ALLOWED_FONTS = {
    "archivo-latin-ext.woff2",
    "archivo-latin.woff2",
    "jetbrains-mono-latin-ext.woff2",
    "jetbrains-mono-latin.woff2",
}


def _make_qr_data_uri(uri: str) -> str:
    img = qrcode.make(uri).resize((180, 180))
    buf = BytesIO()
    img.save(buf, format="PNG")
    b64 = base64.b64encode(buf.getvalue()).decode("ascii")
    return f"data:image/png;base64,{b64}"


_HTML_PAGE = """<!doctype html>
<html lang="en" data-theme="putty">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1" />
<meta name="color-scheme" content="light" />
<title>Racepad PC Companion</title>
<style>
  @font-face {
    font-family: "Archivo"; font-style: normal; font-weight: 500 800; font-display: swap;
    src: url("/fonts/archivo-latin-ext.woff2") format("woff2");
    unicode-range: U+0100-02BA, U+02BD-02C5, U+02C7-02CC, U+02CE-02D7, U+02DD-02FF, U+0304, U+0308, U+0329, U+1D00-1DBF, U+1E00-1E9F, U+1EF2-1EFF, U+2020, U+20A0-20AB, U+20AD-20C4, U+2113, U+2C60-2C7F, U+A720-A7FF;
  }
  @font-face {
    font-family: "Archivo"; font-style: normal; font-weight: 500 800; font-display: swap;
    src: url("/fonts/archivo-latin.woff2") format("woff2");
    unicode-range: U+0000-00FF, U+0131, U+0152-0153, U+02BB-02BC, U+02C6, U+02DA, U+02DC, U+0304, U+0308, U+0329, U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD;
  }
  @font-face {
    font-family: "JetBrains Mono"; font-style: normal; font-weight: 500 700; font-display: swap;
    src: url("/fonts/jetbrains-mono-latin-ext.woff2") format("woff2");
    unicode-range: U+0100-02BA, U+02BD-02C5, U+02C7-02CC, U+02CE-02D7, U+02DD-02FF, U+0304, U+0308, U+0329, U+1D00-1DBF, U+1E00-1E9F, U+1EF2-1EFF, U+2020, U+20A0-20AB, U+20AD-20C4, U+2113, U+2C60-2C7F, U+A720-A7FF;
  }
  @font-face {
    font-family: "JetBrains Mono"; font-style: normal; font-weight: 500 700; font-display: swap;
    src: url("/fonts/jetbrains-mono-latin.woff2") format("woff2");
    unicode-range: U+0000-00FF, U+0131, U+0152-0153, U+02BB-02BC, U+02C6, U+02DA, U+02DC, U+0304, U+0308, U+0329, U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD;
  }
  :root {
    --bg:#EAE8E1;
    --bar:#DFDDD4;
    --sidebar:#E3E1D9;
    --inset:#F5F4EE;
    --rule:#C2BFB4;
    --rule-strong:#A7A397;
    --ink:#181A1D;
    --muted:#4F4D47;
    --cap-bg:#F5F4EE;
    --cap-ink:#181A1D;
    --cap-lip:#B5B1A3;
    --well-bg:#141619;
    --well-border:#2B313B;
    --well-ink:#E8ECF2;
    --well-muted:#9BA5B4;
    --well-rule:#2D3440;
    --accent:#B83A08;
    --accent-edge:#862804;
    --accent-bright:#EA580C;
    --telem-accent:#B83A08;
    --green:#136B33;
    --green-glow:#22C55E;
    --amber:#B45309;
    --red:#A61818;
    --status-ok:#136B33;
    --status-bad:#A61818;
    --groove:#C6C3B7;
    --sans:'Archivo', system-ui, -apple-system, 'Segoe UI', sans-serif;
    --mono:'JetBrains Mono', ui-monospace, 'Cascadia Mono', monospace;
    --ease-out:cubic-bezier(0.22, 1, 0.36, 1);
  }
  * { box-sizing:border-box; scrollbar-width:thin; scrollbar-color:var(--rule-strong) var(--bar); }
  ::selection { background:rgba(184, 58, 8, 0.24); color:var(--ink); }
  html, body {
    margin:0; padding:0; min-height:100vh;
    background:var(--bg); color:var(--ink); font-family:var(--sans);
    -webkit-font-smoothing:antialiased;
    accent-color:var(--accent); caret-color:var(--accent);
  }
  .desk {
    min-height:100vh; display:grid; grid-template-rows:auto 1fr;
    background:var(--bg);
  }

  /* Top Navigation Bar (Centered) */
  .deck-bar {
    background:var(--bar); border-bottom:1px solid var(--rule);
    padding:0 28px; min-height:56px;
    display:grid; grid-template-columns:1fr auto 1fr; align-items:stretch; gap:16px;
  }
  .brand-unit { display:flex; align-items:center; gap:12px; padding:8px 0; justify-self:start; }
  .deck-spacer { justify-self:end; }
  .brand-badge {
    width:32px; height:32px; border-radius:7px; background:var(--well-bg);
    border:1px solid var(--well-border); color:#F5F4EE;
    display:inline-flex; align-items:center; justify-content:center;
  }
  .brand-name { font-size:21px; font-weight:800; letter-spacing:-0.02em; line-height:1; }

  .top-nav { display:flex; align-items:stretch; justify-self:center; }
  .nav-seg {
    position:relative; display:inline-flex; align-items:center; align-self:center; justify-self:end;
    background:var(--bg); border:1px solid var(--rule-strong); border-radius:7px; padding:2px;
  }
  .nav-tab { position:relative; cursor:pointer; }
  .nav-tab input { position:absolute; opacity:0; pointer-events:none; }
  .nav-tab span {
    display:inline-flex; align-items:center; justify-content:center; gap:5px;
    height:30px; padding:0 12px; border-radius:5px;
    font:700 12px/1 var(--sans); color:var(--muted); white-space:nowrap;
    transition:background-color 140ms var(--ease-out), color 140ms var(--ease-out);
  }
  .nav-tab input:checked + span { background:var(--accent); color:#FFFFFF; }
  .nav-caret { font-size:9px; opacity:0.75; }
  .nav-sub {
    position:absolute; right:0; left:auto; top:100%; padding-top:8px; z-index:35;
    opacity:0; visibility:hidden; transform:translateY(-4px); pointer-events:none;
    transition:opacity 160ms var(--ease-out), transform 160ms var(--ease-out), visibility 160ms;
  }
  .nav-seg:has([data-xinput-tab]:hover) .nav-sub,
  .nav-seg:has([data-xinput-tab]:focus-within) .nav-sub,
  .nav-sub:hover,
  .nav-sub:focus-within {
    opacity:1; visibility:visible; transform:translateY(0); pointer-events:auto;
  }
  .nav-sub-card {
    min-width:210px; background:var(--inset); border:1px solid var(--rule-strong); border-radius:9px;
    padding:8px; box-shadow:0 2px 0 var(--cap-lip), 0 12px 26px rgba(0, 0, 0, 0.16);
    display:flex; flex-direction:column; gap:4px;
  }
  .nav-sub-lbl {
    font:800 10px/1 var(--sans); letter-spacing:0.1em; text-transform:uppercase;
    color:var(--muted); padding:4px 8px 6px;
  }
  .nav-sub-opt { position:relative; cursor:pointer; }
  .nav-sub-opt input { position:absolute; opacity:0; pointer-events:none; }
  .nav-sub-opt span {
    display:flex; align-items:center; justify-content:space-between;
    padding:8px 10px; border-radius:6px; font:700 12px/1 var(--sans); color:var(--ink);
    transition:background-color 120ms var(--ease-out), color 120ms var(--ease-out);
  }
  .nav-sub-opt:hover span { background:rgba(24, 26, 29, 0.06); }
  .nav-sub-opt input:checked + span { background:var(--accent); color:#FFFFFF; }
  .nav-links {
    display:flex; align-items:stretch; gap:4px; flex-wrap:wrap;
  }
  .nav-link {
    position:relative; display:inline-flex; align-items:center; justify-content:center;
    padding:0 12px; border:none; border-bottom:2px solid transparent; background:transparent;
    color:var(--muted); font:700 12.5px/1 var(--sans); letter-spacing:0.01em;
    cursor:pointer; white-space:nowrap;
    transition:color 140ms var(--ease-out), border-color 140ms var(--ease-out), background-color 140ms var(--ease-out);
  }
  .nav-link:hover { color:var(--ink); background:rgba(24, 26, 29, 0.045); }
  .nav-link.active { color:var(--accent); border-bottom-color:var(--accent); }
  .nav-link.demo-on { color:var(--green); border-bottom-color:var(--green); background:rgba(19, 107, 51, 0.07); }
  .nav-tab input:focus-visible + span, .nav-link:focus-visible {
    outline:2px solid var(--accent-bright); outline-offset:2px;
  }
  .key-cluster { display:inline-flex; align-items:center; gap:6px; flex-wrap:wrap; }

  /* Tactile Hardware Keycaps */
  .keycap-radio { position:relative; cursor:pointer; }
  .keycap-radio input { position:absolute; opacity:0; pointer-events:none; }
  .keycap, .keycap-radio span {
    display:inline-flex; align-items:center; justify-content:center; gap:7px;
    min-height:38px; padding:0 15px; border-radius:7px;
    background:var(--cap-bg); color:var(--cap-ink);
    border:1px solid var(--rule-strong);
    box-shadow:0 2px 0 var(--cap-lip);
    font:700 12.5px/1 var(--sans); letter-spacing:0.01em; cursor:pointer; white-space:nowrap;
    transition:transform 110ms var(--ease-out), box-shadow 110ms var(--ease-out), background-color 150ms var(--ease-out), color 150ms var(--ease-out), border-color 150ms var(--ease-out);
  }
  .keycap:active, .keycap-radio:active span {
    transform:translateY(2px);
    box-shadow:0 0 0 var(--cap-lip);
  }
  .keycap-radio input:checked + span, .keycap.on {
    background:var(--accent); color:#FFFFFF; border-color:var(--accent-edge);
    transform:translateY(1px);
    box-shadow:0 1px 0 var(--accent-edge);
  }
  .keycap.demo-on {
    background:var(--green); color:#FFFFFF; border-color:#0F5A2B;
    transform:translateY(1px);
    box-shadow:0 1px 0 #0B4621;
  }
  .keycap.ghost { font-size:12px; padding:0 13px; }
  .keycap:focus-visible, .keycap-radio input:focus-visible + span,
  select:focus-visible, input:focus-visible, button:focus-visible {
    outline:2px solid var(--accent-bright); outline-offset:2px;
  }

  /* Full-Width Hardware Workbench */
  .bench {
    display:flex; flex-direction:column; align-items:center; justify-content:center;
    padding:18px 24px; min-height:0;
  }
  .sec-lbl {
    font:800 11px/1 var(--sans); letter-spacing:0.12em; text-transform:uppercase; color:var(--muted);
  }
  .sec-row { display:flex; justify-content:space-between; align-items:center; gap:8px; }

  .pair-stack { display:flex; flex-direction:column; gap:12px; }
  .qr-well {
    position:relative; overflow:hidden;
    background:#FFFFFF; border:1px solid var(--rule-strong); border-radius:10px; padding:18px;
    display:flex; flex-direction:column; align-items:center; gap:10px;
    transition:border-color 200ms var(--ease-out), box-shadow 200ms var(--ease-out);
  }
  .qr-well img { display:block; width:212px; height:212px; image-rendering:pixelated; }

  .addr-plate {
    background:var(--well-bg); border:1px solid var(--well-border); border-radius:10px; padding:12px 14px;
    display:flex; flex-direction:column; gap:10px;
  }
  .ip-select {
    width:100%; height:40px; padding:0 12px; border-radius:6px;
    background:#1D222B; color:#E8ECF2; border:1px solid #353D4B;
    font:600 13px/1 var(--mono); font-variant-numeric:tabular-nums; cursor:pointer;
  }
  .uri-row {
    display:flex; justify-content:space-between; align-items:center; gap:10px;
    background:#0D1014; border:1px solid #2B323D; border-radius:6px; padding:10px 12px;
    color:#E8ECF2; font:600 12.5px/1.2 var(--mono); font-variant-numeric:tabular-nums;
    cursor:pointer; text-align:left;
    transition:border-color 150ms var(--ease-out);
  }
  .copy-tag {
    flex-shrink:0; white-space:nowrap;
    font:700 10.5px/1 var(--sans); letter-spacing:0.06em; color:#FFFFFF;
    background:var(--accent); padding:4px 8px; border-radius:4px; text-transform:uppercase;
  }
  #uriTxt { min-width:0; white-space:nowrap; overflow:hidden; text-overflow:ellipsis; }

  .drv-ledger { border-top:1px solid var(--rule); padding-top:12px; }
  .drv-row {
    display:flex; justify-content:space-between; align-items:center;
    padding:10px 0; border-bottom:1px solid var(--rule);
    font:600 13px/1.2 var(--sans);
  }
  .drv-state { font:700 11.5px/1 var(--mono); font-variant-numeric:tabular-nums; }
  .ok { color:var(--status-ok); }
  .bad { color:var(--status-bad); }
  .errata-strip {
    display:none; padding:10px 12px; border-radius:6px; margin-top:10px;
    background:var(--red); color:#FFFFFF; font:600 12px/1.35 var(--sans);
  }
  .errata-strip.show { display:block; }

  /* Primary Test Well */
  .stage-col {
    width:100%; display:flex; flex-direction:column; justify-content:center; align-items:center; min-width:0;
  }

  .slate-bay {
    position:relative; width:100%; max-width:1160px; flex:0 0 auto; aspect-ratio:2.1667 / 1;
    border-radius:14px; background:#090B0E; border:1px solid var(--well-border);
    display:flex; align-items:center; justify-content:center; padding:8px 12px; overflow:hidden;
    transition:border-color 200ms var(--ease-out);
  }
  .slate-bay.live { border-color:var(--green); }
  .slate-bay.wd { border-color:var(--red); }

  .phone-stage {
    position:relative; width:100%; height:100%;
    background:transparent; border:none; border-radius:0; overflow:visible;
  }
  .demo-scene {
    position:absolute; inset:0; z-index:20; pointer-events:none; display:none;
    align-items:center; justify-content:center; padding:18px;
    background:rgba(12, 14, 18, 0.72); backdrop-filter:blur(3px);
  }
  .demo-scene.show { display:flex; }
  .demo-phone-card {
    width:min(380px, 92%); background:#181B22; border:1px solid #353D4B; border-radius:14px;
    padding:16px 18px; color:#EBEEF4; box-shadow:0 16px 36px rgba(0, 0, 0, 0.45);
  }
  .demo-card-head {
    display:flex; justify-content:space-between; align-items:center; margin-bottom:12px;
    padding-bottom:9px; border-bottom:1px solid #2B323E;
  }
  .demo-card-title { font:800 13.5px/1 var(--sans); letter-spacing:0.02em; color:#F4F6F9; }
  .demo-badge {
    font:700 10px/1 var(--mono); padding:4px 8px; border-radius:4px;
    background:#EA580C; color:#FFFFFF; letter-spacing:0.05em;
  }
  .demo-badge.ok { background:#15803D; }
  .demo-rows { display:flex; flex-direction:column; gap:8px; }
  .demo-row {
    display:flex; justify-content:space-between; align-items:center;
    padding:8px 10px; border-radius:7px; background:#111419; border:1px solid #282F3B;
    font:600 12px/1 var(--sans); color:#CFD6E0;
  }
  .demo-row.hi { border-color:#EA580C; background:#1E1917; color:#FFFFFF; }
  .demo-pill-val { font:700 11px/1 var(--mono); color:#FB923C; }
  .demo-scan-box {
    height:92px; border-radius:9px; background:#0D1014; border:1px dashed #3D4656;
    position:relative; display:flex; align-items:center; justify-content:center; margin-bottom:10px;
    font:700 11.5px/1 var(--mono); color:#9BA5B4; overflow:hidden;
  }
  .demo-scan-line {
    position:absolute; left:12px; right:12px; top:10px; height:2px;
    background:linear-gradient(90deg, transparent, #22C55E, transparent);
  }
  .demo-toast {
    position:absolute; top:14px; left:50%; transform:translateX(-50%); z-index:25;
    display:none; align-items:center; gap:8px; padding:7px 14px; border-radius:999px;
    background:#171B22; border:1px solid #353D4B; color:#F4F6F9;
    font:700 11px/1 var(--mono); letter-spacing:0.06em; pointer-events:none;
  }
  .demo-toast.show { display:inline-flex; }
  .demo-toast.saved { border-color:#22C55E; color:#4ADE80; }
  .ctrl {
    position:absolute; transform-origin:center center; user-select:none;
    transform:translate(-50%,-50%) scale(calc(var(--s, 1) * var(--stage-k, 1)));
  }
  .cap {
    display:inline-flex; border:1px solid var(--well-rule); border-radius:999px; overflow:hidden;
    background:#0F1117; white-space:nowrap;
  }
  .cap span {
    padding:7px 17px; font:600 10px/1 var(--mono); color:var(--well-ink); letter-spacing:0.06em;
    border-right:1px solid var(--well-rule); display:inline-flex; align-items:center; gap:5px;
    font-variant-numeric:tabular-nums;
    transition:background-color 110ms var(--ease-out), color 110ms var(--ease-out), transform 100ms var(--ease-out);
  }
  .cap span:last-child { border-right:none; }
  .cap span.on { background:var(--accent); color:#FFFFFF; transform:scale(0.95); }

  .pedal-pill {
    width:82px; height:174px; border-radius:999px; border:1px solid #2A2E39; background:#0C0E12;
    position:relative; overflow:hidden; display:flex; flex-direction:column; align-items:center; padding-top:16px;
    transition:border-color 140ms var(--ease-out), transform 110ms var(--ease-out);
  }
  .pedal-pill.active { transform:scale(0.975); }
  .pedal-lbl { font:700 8.5px/1 var(--sans); letter-spacing:0.1em; z-index:2; color:#9BA3B2; }
  .pedal-num { font:700 19px/1 var(--mono); color:#F4F6F9; margin-top:6px; z-index:2; font-variant-numeric:tabular-nums; }
  .pedal-ticks {
    position:absolute; left:24px; right:24px; top:50%; bottom:24px; z-index:2; pointer-events:none;
    display:flex; flex-direction:column; justify-content:space-between;
  }
  .pedal-ticks i { display:block; height:1px; background:#232732; }
  .pedal-fill {
    position:absolute; inset:0; z-index:1;
    transform-origin:50% 100%; transform:scaleY(0); will-change:transform;
  }

  .steer-box { display:flex; flex-direction:column; align-items:center; }
  .steer-deg { font:700 32px/1 var(--mono); color:#F4F6F9; font-variant-numeric:tabular-nums; margin-top:-42px; margin-bottom:14px; }
  .rp-badge {
    font:700 9px/1 var(--mono); letter-spacing:0.16em; color:#D4DBE5;
    padding:6px 26px; border-radius:999px; border:1px solid var(--well-rule); background:#101218;
  }
  .steer-sub-pills { display:flex; align-items:center; gap:8px; margin-top:8px; }
  .steer-mini-pill {
    display:inline-flex; align-items:center; gap:5px; padding:4px 10px; border-radius:999px;
    border:1px solid var(--well-rule); background:#101218; color:#B6BECB;
    font:700 8px/1 var(--mono); letter-spacing:0.08em;
  }
  .util-wrap { display:flex; flex-direction:column; align-items:center; gap:4px; }
  .util-sub { font:700 9px/1 var(--sans); letter-spacing:0.06em; color:var(--well-muted); text-transform:uppercase; }
  .cbtn {
    width:35px; height:35px; border-radius:50%; border:1px solid #353D4B; background:#171B22;
    display:flex; align-items:center; justify-content:center; font:700 11px/1 var(--sans); color:var(--well-ink);
    transition:transform 100ms var(--ease-out), border-color 120ms var(--ease-out), background-color 120ms var(--ease-out);
  }
  .cbtn.on { border-color:var(--accent-bright); background:var(--accent); color:#FFFFFF; transform:scale(0.92); }
  .custom-btn {
    box-sizing:border-box; width:35px; height:35px; padding:3px; border-radius:50%; border:1px solid #353D4B; background:#171B22;
    display:flex; align-items:center; justify-content:center; text-align:center; overflow-wrap:anywhere;
    font:700 8px/1 var(--sans); color:#CBD3DF;
    transition:transform 100ms var(--ease-out), border-color 120ms var(--ease-out), background-color 120ms var(--ease-out);
  }
  .custom-btn.on { border-color:var(--accent-bright); background:var(--accent); transform:scale(0.92); color:#FFFFFF; }
  .t-grid { display:flex; flex-direction:column; align-items:center; gap:4px; }
  .t-row { display:flex; gap:4px; }
  .stick-ring {
    width:102px; height:102px; border-radius:50%; border:1px solid #353D4B; background:#101318;
    position:relative; display:flex; align-items:center; justify-content:center;
  }
  .stick-ring::before, .stick-ring::after { content:''; position:absolute; background:#262C36; }
  .stick-ring::before { width:100%; height:1px; }
  .stick-ring::after { height:100%; width:1px; }
  .stick-knob {
    width:34px; height:34px; border-radius:50%; background:#1E242D; border:1.5px solid var(--accent-bright);
    position:relative; z-index:2; display:flex; align-items:center; justify-content:center;
    font:700 10px/1 var(--mono); color:#F4F6F9; will-change:transform;
  }

  /* Animated Hardware Modal Popups */
  .modal-backdrop {
    position:fixed; inset:0; z-index:40; display:none;
    align-items:center; justify-content:center; padding:16px;
    background:rgba(16, 18, 22, 0.56);
    backdrop-filter:blur(4px); -webkit-backdrop-filter:blur(4px);
  }
  .modal-backdrop.open { display:flex; }
  .modal-card {
    display:none; width:100%; max-width:580px;
    background:var(--inset); border:1px solid var(--rule-strong); border-radius:14px;
    padding:24px 28px; box-shadow:0 2px 0 var(--cap-lip), 0 18px 40px rgba(0, 0, 0, 0.28);
  }
  .modal-card.active { display:block; }
  .modal-head {
    display:flex; justify-content:space-between; align-items:center; gap:14px;
    padding-bottom:14px; margin-bottom:18px; border-bottom:1px solid var(--rule);
  }
  .modal-title { font:800 18px/1.1 var(--sans); letter-spacing:-0.015em; margin:0; color:var(--ink); }
  .usb-steps { list-style:none; margin:0 0 14px; padding:0; display:flex; flex-direction:column; gap:8px; }
  .usb-steps li {
    display:flex; align-items:center; gap:10px;
    padding:9px 11px; border-radius:7px; background:var(--bg); border:1px solid var(--rule);
    font:600 12.5px/1.3 var(--sans); color:var(--ink);
  }
  .usb-num {
    width:20px; height:20px; border-radius:4px; background:var(--well-bg); color:#FFFFFF;
    font:700 11px/20px var(--mono); text-align:center; flex-shrink:0;
  }
  .modal-actions { display:flex; justify-content:flex-end; align-items:center; gap:10px; flex-wrap:wrap; }
  .shortcut-stack { display:flex; flex-direction:column; gap:16px; }
  .shortcut-row { display:flex; align-items:center; flex-wrap:wrap; gap:12px; }
  .shortcut-row select, .shortcut-row input[type=text] {
    height:42px; padding:0 12px; border-radius:7px;
    background:var(--bg); color:var(--ink); border:1px solid var(--rule-strong);
    font:600 13.5px/1 var(--sans);
  }
  .shortcut-row select { flex:1; min-width:230px; }
  #shortcutKey { width:132px; font-family:var(--mono); text-align:center; }
  .shortcut-check { display:inline-flex; align-items:center; gap:9px; font:700 14px/1 var(--sans); cursor:pointer; }
  #shortcutMessage { font:600 12.5px/1.35 var(--sans); color:var(--muted); margin:0; min-height:18px; }

  @media (hover: hover) and (pointer: fine) {
    .keycap:hover:not(.on):not(.demo-on),
    .keycap-radio input:not(:checked) + span:hover { border-color:var(--ink); }
    .uri-row:hover { border-color:var(--accent-bright); }
  }
  @media (prefers-reduced-motion: reduce) {
    .keycap, .keycap-radio span, .hw-led, .pedal-pill, .cbtn, .custom-btn, .cap span, .slate-bay {
      transition-duration:1ms;
    }
  }
  @media (max-width:1080px) {
    .deck-bar { display:flex; flex-wrap:wrap; justify-content:space-between; padding:8px 14px; gap:8px; }
  }
  @media (max-width:980px) {
    .bench { padding:12px 14px; }
    .brand-badge { width:28px; height:28px; }
    .brand-name { font-size:18px; }
    .top-nav { width:100%; order:3; justify-content:space-between; }
    .nav-seg { margin-left:auto; }
    .nav-tab span { padding:0 10px; font-size:11.5px; }
    .nav-links { width:100%; justify-content:space-between; }
    .nav-link { min-height:34px; padding:0 8px; font-size:11.5px; }
    .key-cluster { width:100%; gap:6px; }
    .keycap, .keycap-radio span { min-height:34px; padding:0 10px; font-size:11.5px; }
    .slate-bay { aspect-ratio:2.1667 / 1; padding:6px 8px; }
    .pedal-lbl { font-size:12px; }
    .util-sub { font-size:11px; }
  }
</style>
<script type="importmap">
{
  "imports": {
    "gsap": "https://cdn.jsdelivr.net/npm/gsap@3.14.2/index.js"
  }
}
</script>
</head>
<body>
<div class="desk">
  <header class="deck-bar">
    <div class="brand-unit">
      <div class="brand-badge" aria-hidden="true">
        <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round">
          <circle cx="12" cy="12" r="9"/>
          <circle cx="12" cy="12" r="2.2" fill="currentColor"/>
          <line x1="12" y1="3" x2="12" y2="9"/>
          <line x1="4.4" y1="16.4" x2="9.8" y2="13.2"/>
          <line x1="19.6" y1="16.4" x2="14.2" y2="13.2"/>
        </svg>
      </div>
      <span class="brand-name">Racepad</span>
    </div>

    <nav class="top-nav" aria-label="Companion navigation">
      <div class="nav-links">
        <button type="button" id="btnPairModal" class="nav-link" aria-haspopup="dialog">Pair Phone</button>
        <button type="button" id="btnDriversModal" class="nav-link" aria-haspopup="dialog">Drivers</button>
        <button type="button" id="btnShortcutsModal" class="nav-link" aria-haspopup="dialog">Shortcuts</button>
        <button type="button" id="demoBtn" class="nav-link">Demo Drive</button>
      </div>
    </nav>

    <div class="nav-seg" role="group" aria-label="Windows virtual controller driver">
      <label class="nav-tab" data-xinput-tab><input type="radio" name="backend" value="xinput" /><span>Xbox 360 <em class="nav-caret">&#9662;</em></span></label>
      <label class="nav-tab"><input type="radio" name="backend" value="vjoy" /><span>vJoy Wheel</span></label>
      <label class="nav-tab" data-xinput-tab><input type="radio" name="backend" value="both" /><span>Both <em class="nav-caret">&#9662;</em></span></label>
      <div class="nav-sub" role="group" aria-label="XInput pedals mapping">
        <div class="nav-sub-card">
          <span class="nav-sub-lbl">XInput Pedals</span>
          <label class="nav-sub-opt"><input type="radio" name="preset" value="arcade" /><span>Arcade (LB / RB)</span></label>
          <label class="nav-sub-opt"><input type="radio" name="preset" value="analog_stick" /><span>Analog R-Stick Y</span></label>
        </div>
      </div>
    </div>
  </header>

  <main class="bench">
    <section class="stage-col" aria-label="Controller monitor">
      <div id="slateBay" class="slate-bay">
        <div id="phoneStage" class="phone-stage"></div>
        <div id="demoToast" class="demo-toast"></div>
        <div id="demoScene" class="demo-scene" aria-hidden="true"></div>
      </div>
    </section>
  </main>
</div>

<div id="modalBackdrop" class="modal-backdrop" aria-hidden="true">
  <section id="modalPair" class="modal-card" role="dialog" aria-modal="true" aria-labelledby="pairModalTitle">
    <div class="modal-head">
      <h2 id="pairModalTitle" class="modal-title">Pair Phone</h2>
      <button type="button" class="keycap ghost" style="min-height:30px;padding:0 11px;font-size:11.5px" data-close-modal>Close</button>
    </div>
    <div class="pair-stack">
      <div id="qrWell" class="qr-well">
        <img id="qrImg" width="176" height="176" alt="Scan QR with Racepad app" />
      </div>
      <div class="addr-plate">
        <select id="ipSelect" class="ip-select" aria-label="PC network IP address"></select>
        <button type="button" id="copyUriBtn" class="uri-row" title="Copy Racepad pairing URI">
          <span id="uriTxt">racepad://...</span>
          <span id="copyUriState" class="copy-tag">Copy</span>
        </button>
      </div>
      <div class="modal-actions" style="justify-content:space-between">
        <button type="button" id="useUsbIpBtn" class="keycap ghost" style="min-height:32px;padding:0 12px;font-size:11.5px">Use USB Tethering IP</button>
      </div>
    </div>
  </section>

  <section id="modalDrivers" class="modal-card" role="dialog" aria-modal="true" aria-labelledby="driversModalTitle">
    <div class="modal-head">
      <h2 id="driversModalTitle" class="modal-title">Windows Drivers</h2>
      <button type="button" class="keycap ghost" style="min-height:30px;padding:0 11px;font-size:11.5px" data-close-modal>Close</button>
    </div>
    <div id="driverList"></div>
    <div id="driverAlert" class="errata-strip"></div>
  </section>

  <section id="modalShortcuts" class="modal-card" role="dialog" aria-modal="true" aria-labelledby="shortcutsModalTitle">
    <div class="modal-head">
      <h2 id="shortcutsModalTitle" class="modal-title">ACC Shortcuts</h2>
      <button type="button" class="keycap ghost" style="min-height:30px;padding:0 11px;font-size:11.5px" data-close-modal>Close</button>
    </div>
    <div class="shortcut-stack">
      <label class="shortcut-check"><input type="checkbox" id="shortcutsEnabled" disabled /> Enable shortcuts</label>
      <div class="shortcut-row">
        <select id="shortcutAction" aria-label="ACC action"></select>
        <input type="text" id="shortcutKey" aria-label="Key combination" maxlength="32" placeholder="Shift+T" />
        <button type="button" id="saveShortcut" class="keycap on" style="min-height:38px;padding:0 16px">Save</button>
      </div>
      <p id="shortcutMessage" role="status"></p>
    </div>
  </section>
</div>

<script type="module">
let gsap = null;
const reduceMotionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');
let isReducedMotion = reduceMotionQuery.matches;
reduceMotionQuery.addEventListener('change', (e) => { isReducedMotion = e.matches; });

import('gsap')
  .then((gsapMod) => {
    gsap = gsapMod.gsap || gsapMod.default || null;
    if (gsap) {
      const mm = gsap.matchMedia();
      mm.add({ reduce: '(prefers-reduced-motion: reduce)' }, (context) => {
        isReducedMotion = context.conditions.reduce;
      });
      if (typeof bindStageQuickDrivers === 'function') bindStageQuickDrivers();
    }
    window.__racepadGsapReady = Boolean(gsap);
  })
  .catch(() => {
    gsap = null;
    window.__racepadGsapReady = false;
  });

const DEFAULT_RACEPAD = {
  power_recenter:{x:0.1575,y:0.0917,s:1,v:true}, status_pill:{x:0.50,y:0.0917,s:1,v:true},
  gear_shifters:{x:0.8425,y:0.0917,s:1,v:true}, pedal_hbrake:{x:0.0953,y:0.4870,s:1,v:true},
  pedal_clutch:{x:0.2197,y:0.4870,s:1,v:true}, steering_arc:{x:0.50,y:0.4667,s:1,v:true},
  pedal_brake:{x:0.7803,y:0.4870,s:1,v:true}, pedal_speed:{x:0.9047,y:0.4870,s:1,v:true},
  util_lights:{x:0.0765,y:0.8903,s:1,v:true}, util_horn:{x:0.1573,y:0.8903,s:1,v:true},
  dpad:{x:0.3226,y:0.8125,s:1,v:true}, face_buttons:{x:0.6774,y:0.8125,s:1,v:true},
  util_cam:{x:0.8427,y:0.8903,s:1,v:true}, util_setup:{x:0.9235,y:0.8903,s:1,v:true}
};
const DEFAULT_GAMEPAD = {
  power_recenter:{x:0.16,y:0.085,s:1,v:true}, status_pill:{x:0.50,y:0.085,s:1,v:true},
  menu_buttons:{x:0.84,y:0.085,s:1,v:true}, triggers_left:{x:0.15,y:0.25,s:1,v:true},
  triggers_right:{x:0.85,y:0.25,s:1,v:true}, left_stick:{x:0.15,y:0.57,s:1,v:true},
  dpad:{x:0.36,y:0.77,s:1,v:true}, lock_badge:{x:0.50,y:0.42,s:1,v:true},
  face_buttons:{x:0.64,y:0.77,s:1,v:true}, right_stick:{x:0.85,y:0.57,s:1,v:true},
  util_setup:{x:0.50,y:0.84,s:1,v:true}
};

const SVG_ICONS = {
  power: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M18.36 6.64a9 9 0 1 1-12.73 0"/><line x1="12" y1="2" x2="12" y2="12"/></svg>',
  pin: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 21s-6-5.3-6-10a6 6 0 1 1 12 0c0 4.7-6 10-6 10z"/><circle cx="12" cy="11" r="2.2"/></svg>',
  lights: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"><path d="M11 4C3 4 3 20 11 20Z"/><line x1="15" y1="7" x2="21" y2="7"/><line x1="15" y1="12" x2="21" y2="12"/><line x1="15" y1="17" x2="21" y2="17"/></svg>',
  horn: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><polygon points="3 9 8 9 14 4 14 20 8 15 3 15"/><path d="M18 8a5 5 0 0 1 0 8"/></svg>',
  cam: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9"><circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="3" fill="currentColor"/></svg>',
  setup: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"><circle cx="12" cy="12" r="3.5"/><path d="M12 2v3m0 14v3M4.93 4.93l2.12 2.12m9.9 9.9 2.12 2.12M2 12h3m14 0h3M4.93 19.07l2.12-2.12m9.9-9.9 2.12-2.12"/></svg>',
  dUp: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><polyline points="18 15 12 9 6 15"/></svg>',
  dDown: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 12 15 18 9"/></svg>',
  dLeft: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><polyline points="15 18 9 12 15 6"/></svg>',
  dRight: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><polyline points="9 18 15 12 9 6"/></svg>'
};

const ipSel = document.getElementById('ipSelect');
const stage = document.getElementById('phoneStage');
const slateBay = document.getElementById('slateBay');
const demoBtn = document.getElementById('demoBtn');
const copyUriBtn = document.getElementById('copyUriBtn');
const copyUriState = document.getElementById('copyUriState');

let initDone = false;
let lastSig = '';
let lastPushTs = 0;
let demoMode = false;
let prevGearBtnMask = 0;
let activeModalId = null;
let lastTriggerEl = null;

const stageQuick = new Map();

function bindStageQuickDrivers() {
  stageQuick.clear();
  if (!gsap) return;
  for (const id of ['p0', 'p1', 'p2', 'p3']) {
    const fillEl = document.getElementById('fill_' + id);
    if (fillEl) {
      stageQuick.set('fill_' + id, gsap.quickTo(fillEl, 'scaleY', { duration: 0.065, ease: 'power2.out' }));
    }
  }
  const steerArm = document.getElementById('steerArm');
  if (steerArm) {
    gsap.set(steerArm, { svgOrigin: '83 79' });
    stageQuick.set('steerRot', gsap.quickTo(steerArm, 'rotation', { duration: 0.06, ease: 'power2.out' }));
  }
  const apexRing = document.getElementById('demoApexRing');
  if (apexRing) {
    stageQuick.set('apexDash', gsap.quickTo(apexRing, 'strokeDashoffset', { duration: 0.09, ease: 'power2.out' }));
  }
  stageQuick.set('stageX', gsap.quickTo(stage, 'x', { duration: 0.14, ease: 'power2.out' }));
  stageQuick.set('stageY', gsap.quickTo(stage, 'y', { duration: 0.14, ease: 'power2.out' }));
  stageQuick.set('stageRot', gsap.quickTo(stage, 'rotation', { duration: 0.16, ease: 'power2.out' }));
  const lsKnob = document.getElementById('lsKnob');
  const rsKnob = document.getElementById('rsKnob');
  if (lsKnob) {
    stageQuick.set('lsX', gsap.quickTo(lsKnob, 'x', { duration: 0.06, ease: 'power2.out' }));
    stageQuick.set('lsY', gsap.quickTo(lsKnob, 'y', { duration: 0.06, ease: 'power2.out' }));
  }
  if (rsKnob) {
    stageQuick.set('rsX', gsap.quickTo(rsKnob, 'x', { duration: 0.06, ease: 'power2.out' }));
    stageQuick.set('rsY', gsap.quickTo(rsKnob, 'y', { duration: 0.06, ease: 'power2.out' }));
  }
}

const modalBackdrop = document.getElementById('modalBackdrop');

function openModal(modalId, triggerEl) {
  const card = document.getElementById(modalId);
  if (!card) return;
  if (gsap) gsap.killTweensOf([modalBackdrop, card]);
  lastTriggerEl = triggerEl || document.activeElement;
  for (const el of modalBackdrop.querySelectorAll('.modal-card')) {
    el.classList.toggle('active', el.id === modalId);
  }
  activeModalId = modalId;
  modalBackdrop.classList.add('open');
  modalBackdrop.setAttribute('aria-hidden', 'false');
  if (modalId === 'modalShortcuts') loadShortcuts();

  if (gsap) {
    gsap.fromTo(modalBackdrop, { opacity: 0 }, { opacity: 1, duration: 0.18, ease: 'power2.out' });
    if (isReducedMotion) {
      gsap.fromTo(card, { opacity: 0 }, { opacity: 1, duration: 0.16, clearProps: 'opacity' });
    } else {
      gsap.fromTo(card, { opacity: 0, y: 12, scale: 0.95 }, {
        opacity: 1, y: 0, scale: 1, duration: 0.24, ease: 'power3.out', clearProps: 'transform,opacity'
      });
    }
  } else {
    modalBackdrop.style.opacity = '1';
  }
}

function closeModal() {
  if (!activeModalId) return;
  const card = document.getElementById(activeModalId);
  const finishClose = () => {
    modalBackdrop.classList.remove('open');
    modalBackdrop.setAttribute('aria-hidden', 'true');
    if (card) card.classList.remove('active');
    activeModalId = null;
    if (lastTriggerEl && typeof lastTriggerEl.focus === 'function') lastTriggerEl.focus();
  };
  if (gsap && card) {
    gsap.killTweensOf([modalBackdrop, card]);
    if (isReducedMotion) {
      gsap.to(modalBackdrop, { opacity: 0, duration: 0.12, onComplete: finishClose });
    } else {
      gsap.to(card, { opacity: 0, y: 6, scale: 0.96, duration: 0.15, ease: 'power2.in' });
      gsap.to(modalBackdrop, { opacity: 0, duration: 0.16, ease: 'power2.in', onComplete: finishClose });
    }
  } else {
    finishClose();
  }
}

document.getElementById('btnPairModal').addEventListener('click', (e) => openModal('modalPair', e.currentTarget));
document.getElementById('btnDriversModal').addEventListener('click', (e) => openModal('modalDrivers', e.currentTarget));
document.getElementById('btnShortcutsModal').addEventListener('click', (e) => openModal('modalShortcuts', e.currentTarget));
modalBackdrop.querySelectorAll('[data-close-modal]').forEach(btn => btn.addEventListener('click', closeModal));
modalBackdrop.addEventListener('click', (e) => {
  if (e.target === modalBackdrop) closeModal();
});
document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && activeModalId) closeModal();
});

document.getElementById('useUsbIpBtn').addEventListener('click', () => {
  const usbOpt = Array.from(ipSel.options).find(o => o.value.startsWith('192.168.42.') || o.value.startsWith('172.'));
  if (usbOpt) {
    ipSel.value = usbOpt.value;
    loadQr(usbOpt.value);
  }
});

let lastStateFrame = null;
let demoRafId = null;
let demoStartTs = 0;
let lastDemoStage = -1;
const qrWellEl = document.getElementById('qrWell');
const qrBeamEl = document.getElementById('qrScanBeam');
const demoSceneEl = document.getElementById('demoScene');
const demoToastEl = document.getElementById('demoToast');

function clearDemoVisuals() {
  lastDemoStage = -1;
  if (qrWellEl) qrWellEl.classList.remove('tour-focus');
  if (qrBeamEl) {
    if (gsap) gsap.killTweensOf(qrBeamEl);
    qrBeamEl.style.opacity = '0';
  }
  if (demoSceneEl) {
    demoSceneEl.classList.remove('show');
    demoSceneEl.innerHTML = '';
  }
  if (demoToastEl) {
    demoToastEl.className = 'demo-toast';
    demoToastEl.textContent = '';
  }
}

function showDemoCard(title, badge, okBadge, bodyHtml) {
  demoSceneEl.innerHTML = `<div class="demo-phone-card">
    <div class="demo-card-head">
      <span class="demo-card-title">${title}</span>
      <span class="demo-badge ${okBadge ? 'ok' : ''}">${badge}</span>
    </div>
    ${bodyHtml}
  </div>`;
  demoSceneEl.classList.add('show');
  if (gsap && !isReducedMotion) {
    gsap.fromTo(demoSceneEl.firstElementChild, { y: 12, scale: 0.94, opacity: 0 }, {
      y: 0, scale: 1, opacity: 1, duration: 0.24, ease: 'power3.out', clearProps: 'transform,opacity'
    });
  }
}

function enterDemoStage(stageIdx) {
  if (stageIdx === lastDemoStage) return;
  lastDemoStage = stageIdx;
  if (qrWellEl) qrWellEl.classList.toggle('tour-focus', stageIdx === 0);
  if (qrBeamEl) {
    if (gsap) gsap.killTweensOf(qrBeamEl);
    if (step0OrBeam(stageIdx) && gsap && !isReducedMotion) {
      qrBeamEl.style.opacity = '1';
      gsap.fromTo(qrBeamEl, { y: 0 }, { y: 168, duration: 0.85, repeat: -1, yoyo: true, ease: 'sine.inOut' });
    } else {
      qrBeamEl.style.opacity = '0';
    }
  }
  if (stageIdx === 0) {
    demoToastEl.className = 'demo-toast';
    showDemoCard('Pair PC Companion', 'SCANNING QR', false, `
      <div class="demo-scan-box"><div id="demoScanLine" class="demo-scan-line"></div>192.168.50.23 : 5555</div>
      <div class="demo-rows"><div class="demo-row hi"><span>Wi-Fi / USB Tether</span><span class="demo-pill-val">LINKED</span></div></div>
    `);
    const line = document.getElementById('demoScanLine');
    if (line && gsap && !isReducedMotion) {
      gsap.fromTo(line, { y: 0 }, { y: 70, duration: 0.75, repeat: -1, yoyo: true, ease: 'sine.inOut' });
    }
  } else if (stageIdx === 1) {
    demoToastEl.className = 'demo-toast';
    showDemoCard('Racepad Settings', 'SETUP', false, `
      <div class="demo-rows">
        <div class="demo-row"><span>Output Driver</span><span class="demo-pill-val">XBOX 360 / VJOY</span></div>
        <div class="demo-row"><span>Steering Lock</span><span class="demo-pill-val">360&deg;</span></div>
        <div class="demo-row hi"><span>Customize Layout &amp; Pedals</span><span class="demo-pill-val">OPENING</span></div>
      </div>
    `);
  } else if (stageIdx === 2) {
    demoSceneEl.classList.remove('show');
    demoSceneEl.innerHTML = '';
    demoToastEl.className = 'demo-toast show';
    demoToastEl.textContent = 'LAYOUT EDITOR · RESIZE PEDALS';
    const p2 = document.getElementById('box_p2')?.closest('.ctrl');
    const p3 = document.getElementById('box_p3')?.closest('.ctrl');
    if (gsap && !isReducedMotion && p2 && p3) {
      gsap.timeline()
        .to([p2, p3], { scale: 1.14, duration: 0.5, ease: 'power2.out' })
        .call(() => {
          demoToastEl.className = 'demo-toast show saved';
          demoToastEl.textContent = 'LAYOUT SAVED · READY TO DRIVE';
        }, null, '+=0.35')
        .to([p2, p3], { scale: 1, duration: 0.35, ease: 'power2.inOut', clearProps: 'transform' }, '+=0.25');
    }
  } else {
    demoSceneEl.classList.remove('show');
    demoSceneEl.innerHTML = '';
    demoToastEl.className = 'demo-toast';
  }
}

function step0OrBeam(stageIdx) { return stageIdx === 0; }

function stopDemoLoop() {
  if (demoRafId !== null) {
    cancelAnimationFrame(demoRafId);
    demoRafId = null;
  }
  clearDemoVisuals();
  if (gsap) {
    gsap.to(stage, { x: 0, y: 0, rotation: 0, duration: 0.28, ease: 'power3.out', clearProps: 'transform' });
  } else {
    stage.style.transform = '';
  }
}

function demoTick() {
  if (!demoMode) {
    demoRafId = null;
    return;
  }
  const base = lastStateFrame || {
    selected_backend: 'xinput',
    config: { xinput_preset: 'arcade' },
    drivers: {},
    udp_port: 5555,
    watchdog_tripped: false,
    shortcuts_low: 0,
    shortcuts_high: 0,
  };
  const elapsed = (performance.now() - demoStartTs) * 0.001;
  const cycleT = elapsed % 14.5;
  let stageIdx = 3;
  if (cycleT < 2.6) stageIdx = 0;
  else if (cycleT < 5.2) stageIdx = 1;
  else if (cycleT < 8.2) stageIdx = 2;
  else stageIdx = 3;

  applyFrameToUi({ ...base, ...synthesizeDemoTelemetry(), phone_layout: null });
  enterDemoStage(stageIdx);
  demoRafId = requestAnimationFrame(demoTick);
}

demoBtn.addEventListener('click', () => {
  demoMode = !demoMode;
  demoBtn.classList.toggle('demo-on', demoMode);
  demoBtn.textContent = demoMode ? 'Demo Active' : 'Demo Drive';
  if (gsap && !isReducedMotion) {
    gsap.fromTo(demoBtn, { scale: 0.94 }, { scale: 1, duration: 0.2, ease: 'back.out(1.7)', overwrite: 'auto' });
  }
  if (demoMode) {
    demoStartTs = performance.now();
    if (demoRafId === null) demoRafId = requestAnimationFrame(demoTick);
  } else {
    stopDemoLoop();
    if (lastStateFrame) applyFrameToUi(lastStateFrame);
  }
});

copyUriBtn.addEventListener('click', async () => {
  const uri = document.getElementById('uriTxt').textContent;
  try { await navigator.clipboard.writeText(uri); } catch (_) {}
  copyUriState.textContent = 'Copied';
  if (gsap && !isReducedMotion) {
    gsap.fromTo(copyUriState, { scale: 0.85, opacity: 0.45 }, { scale: 1, opacity: 1, duration: 0.18, ease: 'power3.out', overwrite: 'auto' });
  }
  setTimeout(() => { copyUriState.textContent = 'Copy'; }, 1400);
});

async function loadQr(ip) {
  const r = await fetch('/api/qr?ip=' + encodeURIComponent(ip));
  const j = await r.json();
  document.getElementById('qrImg').src = j.data_uri;
  document.getElementById('uriTxt').textContent = j.uri;
}

async function pushConfig() {
  lastPushTs = Date.now();
  const backend = document.querySelector('input[name="backend"]:checked')?.value || 'xinput';
  const preset = document.querySelector('input[name="preset"]:checked')?.value || 'arcade';
  await fetch('/api/config', {
    method: 'POST', headers: {'Content-Type':'application/json'},
    body: JSON.stringify({ backend, xinput_preset: preset })
  });
}

ipSel.addEventListener('change', () => loadQr(ipSel.value));
document.querySelectorAll('input[name="backend"], input[name="preset"]').forEach(el => {
  el.addEventListener('change', () => {
    pushConfig();
    if (gsap && !isReducedMotion && el.nextElementSibling) {
      gsap.fromTo(el.nextElementSibling, { scale: 0.95 }, { scale: 1, duration: 0.18, ease: 'back.out(1.7)', overwrite: 'auto' });
    }
  });
});

const shortcutSelect = document.getElementById('shortcutAction');
const shortcutKey = document.getElementById('shortcutKey');
const shortcutToggle = document.getElementById('shortcutsEnabled');
const shortcutMessage = document.getElementById('shortcutMessage');
const shortcutSave = document.getElementById('saveShortcut');
let shortcutActions = new Map();

function showShortcutKey() {
  shortcutKey.value = shortcutActions.get(Number(shortcutSelect.value))?.key || '';
}

async function loadShortcuts() {
  try {
    const response = await fetch('/api/acc-shortcuts');
    if (!response.ok) throw Error('Could not load ACC shortcuts.');
    const status = await response.json();
    shortcutToggle.checked = status.enabled;
    shortcutToggle.disabled = !status.available;
    shortcutSave.disabled = !status.available;
    shortcutActions = new Map(status.actions.map(action => [action.slot, action]));
    const selected = shortcutSelect.value;
    shortcutSelect.replaceChildren(...status.actions.map(action =>
      new Option(action.group + ' · ' + action.name, action.slot)
    ));
    if (selected && shortcutActions.has(Number(selected))) shortcutSelect.value = selected;
    showShortcutKey();
    shortcutMessage.textContent = status.enabled ? 'Enabled for ' + status.phone : '';
  } catch (error) {
    shortcutMessage.textContent = error.message;
  }
}

async function updateShortcuts(update) {
  const response = await fetch('/api/acc-shortcuts', {
    method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(update),
  });
  const result = await response.json();
  if (!response.ok) throw Error(result.error);
  return result;
}

shortcutSelect.addEventListener('change', showShortcutKey);
shortcutToggle.addEventListener('change', async () => {
  const enabled = shortcutToggle.checked;
  shortcutToggle.disabled = true;
  try {
    const status = await updateShortcuts({enabled});
    shortcutMessage.textContent = enabled ? 'Enabled for ' + status.phone : 'Disabled';
  } catch (error) {
    shortcutToggle.checked = !enabled;
    shortcutMessage.textContent = error.message;
  } finally {
    shortcutToggle.disabled = false;
  }
});
shortcutSave.addEventListener('click', async () => {
  const slot = Number(shortcutSelect.value);
  const action = shortcutActions.get(slot);
  if (!action) return;
  shortcutSave.disabled = true;
  try {
    const result = await updateShortcuts({slot, key: shortcutKey.value});
    action.key = result.key;
    if (Number(shortcutSelect.value) === slot) showShortcutKey();
    shortcutMessage.textContent = action.name + (result.key ? ' saved' : ' cleared');
    if (gsap && !isReducedMotion) {
      gsap.fromTo(shortcutMessage, { y: 4, opacity: 0.4 }, { y: 0, opacity: 1, duration: 0.2, ease: 'power2.out', overwrite: 'auto' });
    }
  } catch (error) {
    shortcutMessage.textContent = error.message;
  } finally {
    shortcutSave.disabled = false;
  }
});

function pedalHtml(id, label, color, labelColor) {
  return `<div class="pedal-pill" id="box_${id}">
    <div class="pedal-fill" id="fill_${id}" style="background:linear-gradient(0deg, ${color}88, ${color}1F);"></div>
    <span class="pedal-lbl" style="color:${labelColor || '#9BA3B2'}">${label}</span>
    <span class="pedal-num" id="num_${id}">0</span>
    <div class="pedal-ticks"><i></i><i></i><i></i></div>
  </div>`;
}

function steerTickMarkup() {
  let out = '';
  for (let a = -112; a <= 112; a += 14) {
    const rad = (a - 90) * Math.PI / 180.0;
    const isZero = a === 0;
    const r0 = isZero ? 72 : 70;
    const r1 = isZero ? 61 : 65;
    const x1 = (83 + r0 * Math.cos(rad)).toFixed(1);
    const y1 = (79 + r0 * Math.sin(rad)).toFixed(1);
    const x2 = (83 + r1 * Math.cos(rad)).toFixed(1);
    const y2 = (79 + r1 * Math.sin(rad)).toFixed(1);
    out += `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${isZero ? '#9BA5B4' : '#3C4452'}" stroke-width="${isZero ? 2 : 1.1}" stroke-linecap="round"/>`;
  }
  return out;
}

function dpadHtml(prefix) {
  return `<div class="t-grid">
    <div class="cbtn" id="${prefix}_du">${SVG_ICONS.dUp}</div>
    <div class="t-row"><div class="cbtn" id="${prefix}_dl">${SVG_ICONS.dLeft}</div><div class="cbtn" id="${prefix}_dd">${SVG_ICONS.dDown}</div><div class="cbtn" id="${prefix}_dr">${SVG_ICONS.dRight}</div></div>
  </div>`;
}

function escHtml(s) {
  return String(s).replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
}

function faceHtml(prefix, labels) {
  const ly = escHtml((labels && labels.face_y) || 'Y');
  const lx = escHtml((labels && labels.face_x) || 'X');
  const la = escHtml((labels && labels.face_a) || 'A');
  const lb = escHtml((labels && labels.face_b) || 'B');
  return `<div class="t-grid">
    <div class="cbtn" id="${prefix}_y" style="color:#FBBF24;font-size:${ly.length>2?'9px':''}">${ly}</div>
    <div class="t-row"><div class="cbtn" id="${prefix}_x" style="color:#60A5FA;font-size:${lx.length>2?'9px':''}">${lx}</div><div class="cbtn" id="${prefix}_a" style="color:#34D399;font-size:${la.length>2?'9px':''}">${la}</div><div class="cbtn" id="${prefix}_b" style="color:#F87171;font-size:${lb.length>2?'9px':''}">${lb}</div></div>
  </div>`;
}

function utilBtnHtml(btnId, iconSvg, subLabel) {
  return `<div class="util-wrap"><div class="cbtn" id="${btnId}" title="${subLabel}">${iconSvg}</div><span class="util-sub">${subLabel}</span></div>`;
}

function builtInMarkup(id, labels) {
  const L = labels || {};
  switch (id) {
    case 'power_recenter': return `<div class="cap"><span id="st_pwr">${SVG_ICONS.power}</span><span>${SVG_ICONS.pin}</span></div>`;
    case 'status_pill': return `<div class="cap"><span id="rpStatus">IDLE</span></div>`;
    case 'gear_shifters': return `<div class="cap" id="gearCaps"><span id="b_gd">${escHtml(L.gear_down || 'GEAR \u2228')}</span><span id="b_gu">${escHtml(L.gear_up || 'GEAR \u2227')}</span></div>`;
    case 'menu_buttons': return `<div class="cap"><span id="b_back">${escHtml(L.menu_back || 'BACK')}</span><span id="b_start">${escHtml(L.menu_start || 'START')}</span></div>`;
    case 'triggers_left': return `<div class="cap"><span id="gp_lt">${escHtml(L.trig_lt || 'LT')}: 0%</span><span id="b_lb">${escHtml(L.trig_lb || 'LB')}</span></div>`;
    case 'triggers_right': return `<div class="cap"><span id="b_rb">${escHtml(L.trig_rb || 'RB')}</span><span id="gp_rt">${escHtml(L.trig_rt || 'RT')}: 0%</span></div>`;
    case 'pedal_hbrake': return pedalHtml('p0', escHtml(L.pedal_hbrake || 'H-BRAKE'), '#F59E0B', '#9BA3B2');
    case 'pedal_clutch': return pedalHtml('p1', escHtml(L.pedal_clutch || 'CLUTCH'), '#22D3EE', '#9BA3B2');
    case 'pedal_brake': return pedalHtml('p2', escHtml(L.pedal_brake || 'BRAKE'), '#EF4444', '#9BA3B2');
    case 'pedal_speed': return pedalHtml('p3', escHtml(L.pedal_speed || 'SPEED'), '#10B981', '#9BA3B2');
    case 'steering_arc': return `<div class="steer-box">
      <svg width="152" height="98" viewBox="0 0 166 108">
        <path d="M 14 91 A 72 72 0 1 1 152 91" fill="none" stroke="#181C24" stroke-width="2" stroke-linecap="round"/>
        <path id="demoApexRing" d="M 14 91 A 72 72 0 1 1 152 91" fill="none" stroke="#10B981" stroke-width="2" stroke-linecap="round" stroke-dasharray="284" stroke-dashoffset="284"/>
        <path d="M 21 86 A 64 64 0 1 1 145 86" fill="none" stroke="#2D3440" stroke-width="7" stroke-linecap="round"/>
        ${steerTickMarkup()}
        <path id="steerSweep" d="" fill="none" stroke="#A78BFA" stroke-width="7" stroke-linecap="round"/>
        <g id="steerArm"><circle cx="83" cy="15" r="8" fill="#A78BFA" opacity="0.28"/><circle cx="83" cy="15" r="4.5" fill="#C4B5FD" /></g>
      </svg>
      <div id="steerDeg" class="steer-deg">0%</div>
      <div class="rp-badge">&bull;&nbsp;&nbsp;RACEPAD&nbsp;&nbsp;&bull;</div>
      <div class="steer-sub-pills">
        <span class="steer-mini-pill">LOCK</span>
        <span class="steer-mini-pill">RECENTER</span>
      </div>
    </div>`;
    case 'left_stick': return `<div class="stick-ring"><div id="lsKnob" class="stick-knob">${escHtml(L.left_stick || 'LS')}</div></div>`;
    case 'right_stick': return `<div class="stick-ring"><div id="rsKnob" class="stick-knob">${escHtml(L.right_stick || 'RS')}</div></div>`;
    case 'lock_badge': return `<div class="rp-badge">${escHtml(L.lock_badge || 'GAMEPAD')}</div>`;
    case 'util_lights': return utilBtnHtml('b_lights', SVG_ICONS.lights, escHtml(L.util_lights || 'LIGHTS'));
    case 'util_horn': return utilBtnHtml('b_horn', SVG_ICONS.horn, escHtml(L.util_horn || 'HORN'));
    case 'util_cam': return utilBtnHtml('b_cam', SVG_ICONS.cam, escHtml(L.util_cam || 'CAM'));
    case 'util_setup': return utilBtnHtml('b_setup', SVG_ICONS.setup, escHtml(L.util_setup || 'SETUP'));
    case 'dpad': return dpadHtml('b');
    case 'face_buttons': return faceHtml('b', L);
    default: return '';
  }
}

function argbToHex(c) {
  return '#' + (c & 0xFFFFFF).toString(16).padStart(6, '0');
}

function updateStageScale() {
  const w = stage.clientWidth;
  if (w > 0) stage.style.setProperty('--stage-k', Math.min(1.85, Math.max(0.56, w / 620)).toFixed(4));
}
if (window.ResizeObserver) new ResizeObserver(updateStageScale).observe(stage);
window.addEventListener('resize', updateStageScale);
updateStageScale();

function buildStage(isGp, phoneLayout) {
  const defaults = isGp ? DEFAULT_GAMEPAD : DEFAULT_RACEPAD;
  const builtIn = (phoneLayout && phoneLayout.builtIn) ? phoneLayout.builtIn : defaults;
  const labels = (phoneLayout && phoneLayout.labels) ? phoneLayout.labels : {};
  const customs = (phoneLayout && Array.isArray(phoneLayout.custom)) ? phoneLayout.custom : [];

  let html = '';
  for (const [id, defP] of Object.entries(defaults)) {
    const p = builtIn[id] || defP;
    if (p.v === false) continue;
    const scale = p.s || 1;
    html += `<div class="ctrl" style="left:${(p.x*100).toFixed(2)}%;top:${(p.y*100).toFixed(2)}%;--s:${scale};">${builtInMarkup(id, labels)}</div>`;
  }
  for (const c of customs) {
    if (c.v === false) continue;
    const col = argbToHex(c.color || 0xFFEA580C);
    const scale = c.s || 1;
    const id = escHtml(c.id);
    const inner = c.kind === 'slider'
      ? pedalHtml(id, escHtml(c.label || 'SLIDER'), col)
      : `<div class="custom-btn" id="cbtn_${id}">${escHtml(c.label || 'BTN')}</div>`;
    html += `<div class="ctrl" style="left:${(c.x*100).toFixed(2)}%;top:${(c.y*100).toFixed(2)}%;--s:${scale};">${inner}</div>`;
  }
  stage.innerHTML = html;
  updateStageScale();
  bindStageQuickDrivers();
  if (gsap && !isReducedMotion) {
    gsap.fromTo(stage.querySelectorAll('.ctrl'), { opacity: 0.4, scale: 0.94 }, {
      opacity: 1, scale: 1, duration: 0.2, stagger: 0.01, ease: 'power2.out', clearProps: 'opacity,transform'
    });
  }
}

function setOn(id, active) {
  const el = document.getElementById(id);
  if (el) el.classList.toggle('on', !!active);
}

function updatePedal(id, val, color) {
  const f = document.getElementById('fill_' + id);
  const n = document.getElementById('num_' + id);
  const b = document.getElementById('box_' + id);
  const frac = Math.max(0, Math.min(1, val / 100));
  const qFn = stageQuick.get('fill_' + id);
  if (qFn && !isReducedMotion) qFn(frac);
  else if (f) f.style.transform = `scaleY(${frac})`;
  if (n) n.textContent = val;
  if (b) {
    b.style.borderColor = val > 0 ? color : '#303540';
    b.classList.toggle('active', val > 0);
  }
}

function updateSteerArcPath(norm) {
  const sweepEl = document.getElementById('steerSweep');
  if (!sweepEl) return;
  const clamped = Math.max(-1, Math.min(1, norm));
  if (Math.abs(clamped) < 0.015) {
    sweepEl.setAttribute('d', '');
    return;
  }
  const cx = 83, cy = 79, r = 64;
  const endAng = (clamped * 112 - 90) * Math.PI / 180.0;
  const ex = (cx + r * Math.cos(endAng)).toFixed(1);
  const ey = (cy + r * Math.sin(endAng)).toFixed(1);
  const sweepFlag = clamped >= 0 ? 1 : 0;
  sweepEl.setAttribute('d', `M 83 15 A 64 64 0 0 ${sweepFlag} ${ex} ${ey}`);
}

function synthesizeDemoTelemetry() {
  const t = performance.now() * 0.001;
  const lapPhase = (t * 0.95) % 6.0;
  let speed = 0, brake = 0, clutch = 0, hBrake = 0, gear = 1, btns = 0, steerNorm = 0;
  let phaseLabel = 'DEMO · LAUNCH';
  if (lapPhase < 2.2) {
    const p = lapPhase / 2.2;
    phaseLabel = 'DEMO · FULL GAS';
    steerNorm = Math.sin(p * Math.PI * 2) * 0.14;
    gear = 1 + Math.floor(p * 4);
    speed = Math.round(35 + 65 * Math.pow(p, 0.72));
    if ((lapPhase % 0.48) > 0.36) btns |= (1 << 1);
    if (p > 0.55 && p < 0.78) btns |= (1 << 10);
  } else if (lapPhase < 3.4) {
    const p = (lapPhase - 2.2) / 1.2;
    phaseLabel = 'DEMO · BRAKE';
    steerNorm = -0.22 * Math.sin(p * Math.PI);
    gear = Math.max(2, 5 - Math.floor(p * 3.2));
    brake = Math.round(96 * Math.sin(p * Math.PI));
    clutch = p > 0.3 && p < 0.75 ? Math.round(62 * Math.sin(((p - 0.3) / 0.45) * Math.PI)) : 0;
    speed = Math.round(35 * (1 - p));
    if ((lapPhase % 0.28) > 0.18) btns |= (1 << 0);
  } else if (lapPhase < 5.1) {
    const p = (lapPhase - 3.4) / 1.7;
    phaseLabel = 'DEMO · APEX';
    steerNorm = Math.sin(p * Math.PI * 2.1) * 0.84;
    gear = 3;
    brake = p < 0.32 ? Math.round(40 * (1 - p / 0.32)) : 0;
    speed = Math.round(38 + 54 * p);
    if (p > 0.65) btns |= (1 << 6);
    if (p > 0.35 && p < 0.55) btns |= (1 << 12);
  } else {
    const p = (lapPhase - 5.1) / 0.9;
    phaseLabel = 'DEMO · EXIT';
    steerNorm = 0.42 * Math.sin(p * Math.PI);
    gear = 2;
    hBrake = Math.round(68 * Math.sin(p * Math.PI));
    speed = Math.round(52 + 40 * p);
    if (p > 0.4 && p < 0.7) btns |= (1 << 7);
  }
  const rpm = Math.round(2400 + speed * 54 + (gear === 5 ? 800 : 0));
  return {
    connected: true,
    watchdog: false,
    packet_hz: 90,
    mode_name: 'Racepad',
    axis0: Math.round(steerNorm * 32767),
    axis1: 0, axis2: 0, axis3: 0,
    p0: hBrake, p1: clutch, p2: brake, p3: speed,
    buttons: btns,
    sim: { gear, rpm, shift_rpm: 7400, shift_light: rpm >= 7000 },
    _demo: true,
    _demoLabel: phaseLabel
  };
}

function gearText(g) {
  if (g === null || g === undefined) return '-';
  if (g === -1) return 'R';
  if (g === 0) return 'N';
  return String(g);
}

function updateDriverAlert(drivers, selectedKey) {
  const alertEl = document.getElementById('driverAlert');
  if (!drivers || !alertEl) return;
  const targets = selectedKey === 'both' ? ['xinput', 'vjoy'] : [selectedKey];
  const missing = targets.filter(k => drivers[k] && !drivers[k].available).map(k => drivers[k].name);
  if (missing.length) {
    alertEl.textContent = 'Driver missing: ' + missing.join(' & ') + '. Install driver or switch mode.';
    alertEl.classList.add('show');
  } else {
    alertEl.textContent = '';
    alertEl.classList.remove('show');
  }
}

function applyFrameToUi(s) {
  const isLive = s.packet_hz > 0;
  slateBay.className = 'slate-bay ' + (isLive ? 'live' : (s.watchdog_tripped ? 'wd' : ''));

  const isGp = s.mode_name === 'Gamepad';
  const layoutForMode = (s.phone_layout && ((isGp && s.phone_layout.mode === 1) || (!isGp && s.phone_layout.mode === 0))) ? s.phone_layout : null;
  const sig = s.mode_name + '|' + JSON.stringify(layoutForMode);
  if (sig !== lastSig) {
    lastSig = sig;
    buildStage(isGp, layoutForMode);
  }

  const norm0 = Math.max(-1, Math.min(1, s.axis0 / 32767.0));
  const stPwr = document.getElementById('st_pwr');
  if (stPwr) stPwr.style.color = isLive ? '#22C55E' : '#E8ECF2';
  const rpSt = document.getElementById('rpStatus');
  if (rpSt) rpSt.textContent = s._demo ? (s._demoLabel || 'DEMO · 90 HZ') : (isLive ? `LINK · ${s.packet_hz} HZ` : 'IDLE');

  const steerArm = document.getElementById('steerArm');
  const degEl = document.getElementById('steerDeg');
  if (steerArm && degEl) {
    const qSteer = stageQuick.get('steerRot');
    if (qSteer && !isReducedMotion) qSteer(norm0 * 112);
    else steerArm.setAttribute('transform', `rotate(${(norm0 * 112).toFixed(1)} 83 79)`);
    updateSteerArcPath(norm0);
    degEl.textContent = Math.round(norm0 * 100) + '%';
  }
  const apexRing = document.getElementById('demoApexRing');
  if (apexRing) {
    const dash = 284 * (1 - Math.max(0, Math.min(1, s.p3 / 100)));
    const qApex = stageQuick.get('apexDash');
    if (qApex && !isReducedMotion) qApex(dash);
    else apexRing.setAttribute('stroke-dashoffset', dash.toFixed(1));
  }
  if (!isReducedMotion && stageQuick.has('stageX')) {
    if (s._demo) {
      stageQuick.get('stageX')(-norm0 * 6);
      stageQuick.get('stageY')(s.p2 * 0.035);
      stageQuick.get('stageRot')(norm0 * 0.75);
    } else {
      stageQuick.get('stageX')(0);
      stageQuick.get('stageY')(0);
      stageQuick.get('stageRot')(0);
    }
  }

  updatePedal('p0', s.p0, '#F59E0B');
  updatePedal('p1', s.p1, '#22D3EE');
  updatePedal('p2', s.p2, '#EF4444');
  updatePedal('p3', s.p3, '#10B981');

  const lx = (s.axis0 / 32767) * 26;
  const ly = -(s.axis1 / 32767) * 26;
  const rx = (s.axis2 / 32767) * 26;
  const ry = -(s.axis3 / 32767) * 26;
  if (stageQuick.has('lsX') && !isReducedMotion) {
    stageQuick.get('lsX')(lx); stageQuick.get('lsY')(ly);
  } else {
    const ls = document.getElementById('lsKnob');
    if (ls) ls.style.transform = `translate(${lx.toFixed(1)}px, ${ly.toFixed(1)}px)`;
  }
  if (stageQuick.has('rsX') && !isReducedMotion) {
    stageQuick.get('rsX')(rx); stageQuick.get('rsY')(ry);
  } else {
    const rs = document.getElementById('rsKnob');
    if (rs) rs.style.transform = `translate(${rx.toFixed(1)}px, ${ry.toFixed(1)}px)`;
  }

  const glt = document.getElementById('gp_lt');
  const grt = document.getElementById('gp_rt');
  if (glt) glt.textContent = `LT: ${s.p0}%`;
  if (grt) grt.textContent = `RT: ${s.p2}%`;

  const m = s.buttons >>> 0;
  setOn('b_gd', (m>>0)&1); setOn('b_gu', (m>>1)&1);
  setOn('b_du', (m>>2)&1); setOn('b_dd', (m>>3)&1); setOn('b_dl', (m>>4)&1); setOn('b_dr', (m>>5)&1);
  setOn('b_a', (m>>6)&1); setOn('b_b', (m>>7)&1); setOn('b_x', (m>>8)&1); setOn('b_y', (m>>9)&1);
  setOn('b_lights', (m>>10)&1); setOn('b_horn', (m>>11)&1); setOn('b_cam', (m>>12)&1);
  setOn('b_lb', (m>>13)&1); setOn('b_rb', (m>>14)&1); setOn('b_start', (m>>15)&1); setOn('b_back', (m>>16)&1);

  if (layoutForMode && Array.isArray(layoutForMode.custom)) {
    const axisVals = [s.p0, s.p1, s.p2, s.p3, Math.round(Math.abs(s.axis0)/327.67), Math.round(Math.abs(s.axis1)/327.67), Math.round(Math.abs(s.axis2)/327.67), Math.round(Math.abs(s.axis3)/327.67)];
    for (const c of layoutForMode.custom) {
      if (c.kind === 'slider') {
        updatePedal(c.id, axisVals[c.target] || 0, argbToHex(c.color || 0xFFEA580C));
      } else if (c.kind === 'shortcut') {
        const word = c.target < 32 ? s.shortcuts_low : s.shortcuts_high;
        setOn('cbtn_' + c.id, (word >>> (c.target % 32)) & 1);
      } else {
        setOn('cbtn_' + c.id, (m >>> c.target) & 1);
      }
    }
  }

  const gearEdge = ((m & 1) && !(prevGearBtnMask & 1)) || ((m & 2) && !(prevGearBtnMask & 2));
  prevGearBtnMask = m;
  if (gearEdge && gsap && !isReducedMotion) {
    const gearCaps = document.getElementById('gearCaps');
    if (gearCaps) {
      gsap.fromTo(gearCaps, { scale: 0.94 }, { scale: 1, duration: 0.18, ease: 'back.out(1.7)', clearProps: 'transform', overwrite: 'auto' });
    }
  }
}

async function poll() {
  try {
    const r = await fetch('/api/state');
    const s = await r.json();
    if (!initDone) {
      initDone = true;
      s.ips.forEach(ip => {
        const o = document.createElement('option');
        o.value = ip; o.textContent = ip;
        ipSel.appendChild(o);
      });
      if (s.ips.length) loadQr(s.ips[0]);
      document.getElementById('driverList').innerHTML = Object.entries(s.drivers).map(([k, d]) =>
        `<div class="drv-row"><span>${d.name}</span><span class="drv-state ${d.available ? 'ok' : 'bad'}">${d.available ? (k === 'vjoy' ? d.button_count + ' BTN' : 'READY') : 'MISSING'}</span></div>`
      ).join('');
      updateDriverAlert(s.drivers, s.selected_backend);
    }
    if (Date.now() - lastPushTs > 600) {
      const bRadio = document.querySelector(`input[name="backend"][value="${s.selected_backend}"]`);
      if (bRadio && !bRadio.checked) bRadio.checked = true;
      const pRadio = document.querySelector(`input[name="preset"][value="${s.config.xinput_preset}"]`);
      if (pRadio && !pRadio.checked) pRadio.checked = true;
      updateDriverAlert(s.drivers, s.selected_backend);
    }

    lastStateFrame = s;
    if (!demoMode) applyFrameToUi(s);
  } catch (_) {}
  setTimeout(poll, 45);
}
poll();
</script>
</body>
</html>
"""


class RacepadWebServer:
    """Lightweight localhost HTTP UI exposing QR pairing, config, and live layout telemetry."""

    def __init__(
        self,
        server: RacepadServer,
        backends: dict[str, ControllerBackend],
        web_port: int = 8765,
    ) -> None:
        self.racepad_server = server
        self.backends = backends
        self.web_port = web_port
        self._ips = get_local_ipv4_addresses()
        self._httpd: ThreadingHTTPServer | None = None
        self._thread: threading.Thread | None = None

    def start(self) -> int:
        """Start the HTTP server in a daemon thread and return bound port."""
        parent = self

        class Handler(BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
                return

            def _send_json(self, payload: dict[str, Any], code: int = HTTPStatus.OK) -> None:
                body = json.dumps(payload).encode("utf-8")
                self.send_response(code)
                self.send_header("Content-Type", "application/json")
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def do_OPTIONS(self) -> None:  # noqa: N802
                self.send_response(HTTPStatus.NO_CONTENT)
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
                self.send_header("Access-Control-Allow-Headers", "Content-Type")
                self.end_headers()

            def do_GET(self) -> None:  # noqa: N802
                parsed = urlparse(self.path)
                if parsed.path == "/":
                    body = _HTML_PAGE.encode("utf-8")
                    self.send_response(HTTPStatus.OK)
                    self.send_header("Content-Type", "text/html; charset=utf-8")
                    self.send_header("Cache-Control", "no-store")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                    return

                if parsed.path.startswith("/fonts/"):
                    font_name = parsed.path[len("/fonts/") :]
                    if font_name in _ALLOWED_FONTS:
                        font_path = _FONT_DIR / font_name
                        if font_path.is_file():
                            data = font_path.read_bytes()
                            self.send_response(HTTPStatus.OK)
                            self.send_header("Content-Type", "font/woff2")
                            self.send_header("Cache-Control", "public, max-age=31536000")
                            self.send_header("Content-Length", str(len(data)))
                            self.end_headers()
                            self.wfile.write(data)
                            return
                    self.send_error(HTTPStatus.NOT_FOUND)
                    return

                if parsed.path == "/api/qr":
                    qs = parse_qs(parsed.query)
                    ip = qs.get("ip", [parent._ips[0]])[0]
                    uri = f"racepad://{ip}:{parent.racepad_server.port}"
                    self._send_json({"uri": uri, "data_uri": _make_qr_data_uri(uri)})
                    return

                if parsed.path == "/api/acc-shortcuts":
                    if not self._local_shortcut_request():
                        self.send_error(HTTPStatus.FORBIDDEN)
                        return
                    self._send_json(parent.racepad_server.shortcut_settings())
                    return

                if parsed.path == "/api/state":
                    snap = parent.racepad_server.get_snapshot()
                    cfg = parent.racepad_server.get_config()
                    self._send_json({
                        "pc_name": socket.gethostname(),
                        "udp_port": parent.racepad_server.port,
                        "ips": parent._ips,
                        "selected_backend": parent.racepad_server.selected_backend_key,
                        "active_backend": snap.active_backend,
                        "client_addr": snap.client_addr,
                        "watchdog_tripped": snap.watchdog_tripped,
                        "packet_hz": snap.packet_hz,
                        "mode_name": "Gamepad" if snap.mode == MODE_GAMEPAD else "Racepad",
                        "axis0": snap.axis0,
                        "axis1": snap.axis1,
                        "axis2": snap.axis2,
                        "axis3": snap.axis3,
                        "p0": snap.p0,
                        "p1": snap.p1,
                        "p2": snap.p2,
                        "p3": snap.p3,
                        "buttons": snap.buttons,
                        "shortcuts_low": snap.shortcuts & 0xFFFFFFFF,
                        "shortcuts_high": snap.shortcuts >> 32,
                        "phone_layout": snap.phone_layout,
                        "sim": parent.racepad_server.get_sim_telemetry(),
                        "config": {
                            "xinput_preset": cfg.xinput_preset,
                            "gamma": cfg.gamma,
                            "deadzone_pct": cfg.deadzone_pct,
                            "smoothing_pct": cfg.smoothing_pct,
                        },
                        "drivers": {
                            k: {
                                "name": b.name, "available": b.available, "detail": b.status_detail,
                                "button_count": getattr(b, "button_count", None),
                            }
                            for k, b in parent.backends.items()
                        },
                    })
                    return

                self.send_error(HTTPStatus.NOT_FOUND)

            def do_POST(self) -> None:  # noqa: N802
                path = urlparse(self.path).path
                if path == "/api/acc-shortcuts":
                    self._post_acc_shortcuts()
                    return
                if path != "/api/config":
                    self.send_error(HTTPStatus.NOT_FOUND)
                    return
                length = int(self.headers.get("Content-Length", "0"))
                raw = self.rfile.read(length) if length > 0 else b"{}"
                try:
                    data = json.loads(raw.decode("utf-8"))
                except Exception:
                    self._send_json({"error": "invalid json"}, HTTPStatus.BAD_REQUEST)
                    return

                if "backend" in data:
                    parent.racepad_server.set_backend(str(data["backend"]))
                cfg = parent.racepad_server.get_config()
                parent.racepad_server.update_config(
                    ProcessingConfig(
                        xinput_preset=str(data.get("xinput_preset", cfg.xinput_preset)),
                        gamma=float(data.get("gamma", cfg.gamma)),
                        deadzone_pct=float(data.get("deadzone_pct", cfg.deadzone_pct)),
                        smoothing_pct=float(data.get("smoothing_pct", cfg.smoothing_pct)),
                    )
                )
                self._send_json({"ok": True})

            def _local_shortcut_request(self) -> bool:
                host = self.headers.get("Host")
                origin = self.headers.get("Origin")
                port = self.server.server_address[1]
                return host in {f"localhost:{port}", f"127.0.0.1:{port}"} and (
                    origin is None or origin == f"http://{host}"
                )

            def _post_acc_shortcuts(self) -> None:
                if not self._local_shortcut_request():
                    self.send_error(HTTPStatus.FORBIDDEN)
                    return
                if self.headers.get_content_type() != "application/json":
                    self._send_json({"error": "Expected JSON."}, HTTPStatus.BAD_REQUEST)
                    return
                try:
                    length = int(self.headers.get("Content-Length", "0"))
                    if not 0 < length <= 1024:
                        raise ValueError("Invalid shortcut settings.")
                    data = json.loads(self.rfile.read(length))
                    if not isinstance(data, dict):
                        raise ValueError("Invalid shortcut settings.")
                    if type(data.get("enabled")) is bool:
                        parent.racepad_server.set_shortcuts_enabled(data["enabled"])
                        status = parent.racepad_server.shortcut_settings()
                        self._send_json({"enabled": status["enabled"], "phone": status["phone"]})
                    elif type(data.get("slot")) is int and isinstance(data.get("key"), str):
                        key = parent.racepad_server.set_shortcut_chord(data["slot"], data["key"])
                        self._send_json({"key": key})
                    else:
                        raise ValueError("Invalid shortcut settings.")
                except (ValueError, UnicodeError) as exc:
                    self._send_json({"error": str(exc)}, HTTPStatus.BAD_REQUEST)
                except OSError:
                    self._send_json(
                        {"error": "Could not save the shortcut settings."},
                        HTTPStatus.INTERNAL_SERVER_ERROR,
                    )

        self._httpd = ThreadingHTTPServer(("127.0.0.1", self.web_port), Handler)
        self._httpd.daemon_threads = True
        actual_port = self._httpd.server_address[1]
        self.web_port = actual_port
        self._thread = threading.Thread(
            target=self._httpd.serve_forever, name="RacepadWebUI", daemon=True
        )
        self._thread.start()
        return actual_port

    def stop(self) -> None:
        if self._httpd is not None:
            self._httpd.shutdown()
            self._httpd.server_close()
            self._httpd = None
