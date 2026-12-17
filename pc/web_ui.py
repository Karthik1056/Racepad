"""Built-in localhost Web UI server for Racepad PC Companion (live mirrored phone layout)."""

import base64
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
import json
import socket
import threading
from typing import Any
from urllib.parse import parse_qs, urlparse

import qrcode

from drivers import ControllerBackend, ProcessingConfig
from protocol import MODE_GAMEPAD
from server import RacepadServer, get_local_ipv4_addresses


def _make_qr_data_uri(uri: str) -> str:
    img = qrcode.make(uri).resize((180, 180))
    buf = BytesIO()
    img.save(buf, format="PNG")
    b64 = base64.b64encode(buf.getvalue()).decode("ascii")
    return f"data:image/png;base64,{b64}"


_HTML_PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1" />
<title>Racepad PC Companion</title>
<style>
  :root {
    --bg:#050508; --card:#0c0d13; --card2:#11131b; --border:#222532;
    --fg:#f3f4f6; --muted:#8e929e; --accent:#a78bfa; --accent2:#c4b5fd;
    --green:#10b981; --red:#ef4444; --amber:#f59e0b; --cyan:#22d3ee;
  }
  * { box-sizing:border-box; font-family: Inter, system-ui, -apple-system, Segoe UI, sans-serif; }
  body {
    margin:0; background:radial-gradient(circle at 50% 0%, #141224 0%, var(--bg) 58%);
    color:var(--fg); padding:16px 20px 28px; min-height:100vh;
  }
  .wrap { max-width:1120px; margin:0 auto; display:flex; flex-direction:column; gap:14px; }
  .hdr {
    display:flex; justify-content:space-between; align-items:center; flex-wrap:wrap; gap:10px;
    background:rgba(12,13,19,0.88); border:1px solid var(--border); border-radius:16px; padding:12px 18px;
  }
  .brand { display:flex; align-items:center; gap:10px; }
  .logo-dot { width:10px; height:10px; border-radius:50%; background:var(--accent); box-shadow:0 0 12px var(--accent); }
  .title { font-size:16px; font-weight:800; letter-spacing:1.4px; }
  .host { font-size:12px; color:var(--accent2); font-weight:600; background:#19162b; padding:3px 9px; border-radius:999px; border:1px solid #352b57; }
  .hdr-right { display:flex; align-items:center; gap:10px; flex-wrap:wrap; }
  .pill {
    display:flex; align-items:center; gap:7px; font:600 12px/1 ui-monospace, monospace;
    padding:8px 12px; border-radius:999px; border:1px solid var(--border); background:var(--card2);
  }
  .dot { width:8px; height:8px; border-radius:50%; background:var(--amber); }
  .dot.live { background:var(--green); box-shadow:0 0 10px var(--green); }
  .dot.wd { background:var(--red); box-shadow:0 0 10px var(--red); }

  /* Mirrored Phone Canvas */
  .layout-card {
    background:linear-gradient(180deg, #0b0c11 0%, #07070a 100%);
    border:1px solid var(--border); border-radius:20px; padding:14px 18px 16px;
    box-shadow:0 16px 40px rgba(0,0,0,0.45);
  }
  .layout-hdr { display:flex; justify-content:space-between; align-items:center; margin-bottom:10px; }
  .sec { font-size:11px; color:var(--muted); font-weight:700; letter-spacing:1.3px; text-transform:uppercase; }
  .mode-badge {
    font:700 11px/1 ui-monospace, monospace; color:var(--accent2);
    background:#171525; border:1px solid #342c54; padding:5px 10px; border-radius:999px;
  }
  .phone-stage {
    position:relative; width:100%; max-width:860px; aspect-ratio:2.12 / 1; margin:0 auto;
    background:#040406; border:1.5px solid #262834; border-radius:26px; overflow:hidden;
  }
  .ctrl {
    position:absolute; transform-origin:center center; user-select:none;
    transition: left 80ms ease-out, top 80ms ease-out;
  }
  .cap {
    display:inline-flex; border:1px solid #282a34; border-radius:999px; overflow:hidden; background:#0a0b10; white-space:nowrap;
  }
  .cap span {
    padding:6px 12px; font-size:10.5px; font-weight:600; color:#d1d5db; letter-spacing:.7px; border-right:1px solid #282a34;
  }
  .cap span:last-child { border-right:none; }
  .cap span.on { background:rgba(167,139,250,.28); color:#fff; box-shadow:inset 0 0 12px rgba(167,139,250,.4); }

  .pedal-pill {
    width:72px; height:152px; border-radius:36px; border:1.5px solid #282a34; background:#070709;
    position:relative; overflow:hidden; display:flex; flex-direction:column; align-items:center; padding-top:12px;
  }
  .pedal-lbl { font-size:8.5px; font-weight:700; letter-spacing:.8px; color:#8e929e; z-index:2; }
  .pedal-num { font-size:17px; font-weight:700; color:#f9fafb; margin-top:4px; z-index:2; }
  .pedal-fill { position:absolute; left:0; right:0; top:0; height:0%; z-index:1; transition:height 35ms linear; }

  .steer-box { display:flex; flex-direction:column; align-items:center; }
  .steer-deg { font:700 28px/1 ui-monospace, monospace; margin-top:-36px; margin-bottom:10px; }
  .rp-badge {
    font-size:9px; font-weight:700; letter-spacing:1.8px; color:#d1d5db;
    padding:4px 14px; border-radius:999px; border:1px solid #282a34; background:#0a0b10;
  }
  .cbtn {
    width:34px; height:34px; border-radius:50%; border:1.3px solid #282a34; background:#0a0b10;
    display:flex; align-items:center; justify-content:center; font-size:11px; font-weight:700; color:#cbd5e1;
  }
  .cbtn.on { border-color:var(--accent); background:rgba(167,139,250,.3); color:#fff; box-shadow:0 0 12px rgba(167,139,250,.5); }
  .custom-btn {
    box-sizing:border-box; width:34px; height:34px; padding:3px; border-radius:50%; border:1.3px solid #282828; background:#000;
    display:flex; align-items:center; justify-content:center; text-align:center; overflow-wrap:anywhere;
    font-size:8px; font-weight:700; color:#b3b3b3;
  }
  .custom-btn.on { border-color:var(--accent); background:rgba(167,139,250,.22); }
  .shortcut-panel { margin-top:16px; font-size:13px; }
  .shortcut-panel summary { cursor:pointer; color:var(--accent2); }
  .shortcut-panel p { color:var(--muted); }
  .shortcut-fields { display:flex; gap:8px; margin-top:8px; }
  .shortcut-fields > * { min-width:0; }
  #shortcutKey { width:120px; }
  .t-grid { display:flex; flex-direction:column; align-items:center; gap:4px; }
  .t-row { display:flex; gap:4px; }
  .stick-ring {
    width:104px; height:104px; border-radius:50%; border:1.5px solid #282a34; background:#07070a;
    position:relative; display:flex; align-items:center; justify-content:center;
  }
  .stick-ring::before, .stick-ring::after { content:''; position:absolute; background:#1c1e29; }
  .stick-ring::before { width:100%; height:1px; }
  .stick-ring::after { height:100%; width:1px; }
  .stick-knob {
    width:34px; height:34px; border-radius:50%; background:#1b1d28; border:1.5px solid #484c5e;
    position:relative; z-index:2; display:flex; align-items:center; justify-content:center;
    font-size:10px; font-weight:700; color:#a78bfa; transition:transform 35ms linear;
  }

  /* Lower 2-column controls */
  .lower-grid { display:grid; grid-template-columns:320px 1fr; gap:14px; }
  .card { background:var(--card); border:1px solid var(--border); border-radius:16px; padding:16px 18px; }
  select { width:100%; background:#07070a; color:var(--fg); border:1px solid var(--border); border-radius:10px; padding:8px 10px; font-size:13px; }
  .qr-box { background:#fff; border-radius:12px; padding:10px; display:flex; justify-content:center; margin:12px 0 8px; }
  .uri { text-align:center; font:12px ui-monospace, monospace; color:var(--accent2); background:#13121e; padding:6px 8px; border-radius:8px; border:1px solid #2a2640; }
  .drv-row { display:flex; justify-content:space-between; font-size:12.5px; padding:6px 0; border-bottom:1px solid #181a24; }
  .drv-row:last-child { border-bottom:none; }
  .ok { color:var(--green); font-weight:700; } .bad { color:var(--red); font-weight:700; }

  .seg-group { display:flex; gap:8px; flex-wrap:wrap; }
  .seg { cursor:pointer; }
  .seg input { display:none; }
  .seg span {
    display:inline-block; padding:7px 12px; border-radius:10px; border:1px solid var(--border);
    background:#07070a; color:#cbd5e1; font-size:12px; font-weight:600;
  }
  .seg input:checked + span { background:var(--accent); color:#050508; border-color:var(--accent); }

  .tune-grid { display:grid; grid-template-columns:1fr 140px; gap:16px; align-items:center; margin-top:12px; }
  .sl-row { display:flex; align-items:center; gap:12px; margin:8px 0; font-size:12.5px; }
  .sl-row label { width:130px; color:var(--muted); }
  input[type=range] { flex:1; accent-color:var(--accent); }
  .curve-box { background:#07070a; border:1px solid var(--border); border-radius:12px; padding:8px; display:flex; flex-direction:column; align-items:center; }

  @media (max-width:860px) {
    .lower-grid { grid-template-columns:1fr; }
    .tune-grid { grid-template-columns:1fr; }
  }
</style>
</head>
<body>
<div class="wrap">
  <div class="hdr">
    <div class="brand">
      <div class="logo-dot"></div>
      <div class="title">RACEPAD PC COMPANION</div>
      <span id="hostBadge" class="host"></span>
    </div>
    <div class="hdr-right">
      <div class="pill"><span id="connDot" class="dot"></span><span id="connTxt">Waiting for phone...</span></div>
      <div id="drvPill" class="pill" style="color:var(--accent2)">UDP :5555</div>
    </div>
  </div>

  <div class="layout-card">
    <div class="layout-hdr">
      <span class="sec">Live Phone Layout &amp; Telemetry</span>
      <span id="modeBadge" class="mode-badge">RACEPAD • 0 Hz</span>
    </div>
    <div id="phoneStage" class="phone-stage"></div>
  </div>

  <div class="lower-grid">
    <div class="card">
      <div class="sec">Wi-Fi / USB Tether Pairing</div>
      <select id="ipSelect"></select>
      <div class="qr-box"><img id="qrImg" width="164" height="164" alt="QR" /></div>
      <div id="uriTxt" class="uri"></div>
      <div class="sec" style="margin-top:14px">Windows Virtual Drivers</div>
      <div id="driverList"></div>
    </div>

    <div class="card">
      <div class="sec">Output Controller &amp; Response Curve</div>
      <div class="sl-row">
        <label>Active Driver</label>
        <div class="seg-group">
          <label class="seg"><input type="radio" name="backend" value="xinput" /><span>Xbox 360 (XInput)</span></label>
          <label class="seg"><input type="radio" name="backend" value="vjoy" /><span>vJoy (4-Axis Wheel)</span></label>
          <label class="seg"><input type="radio" name="backend" value="both" /><span>Both</span></label>
        </div>
      </div>
      <div id="drvHint" style="font-size:11px;color:var(--muted);margin:-2px 0 8px 142px"></div>
      <div class="sl-row">
        <label>XInput Pedals</label>
        <div class="seg-group">
          <label class="seg"><input type="radio" name="preset" value="arcade" /><span>Arcade (LB / RB)</span></label>
          <label class="seg"><input type="radio" name="preset" value="analog_stick" /><span>Analog R-Stick Y</span></label>
        </div>
      </div>
      <div class="tune-grid">
        <div>
          <div class="sl-row"><label>PC Gamma: <b id="gammaVal">1.00</b></label><input id="gamma" type="range" min="0.5" max="2.5" step="0.05" value="1.0" /></div>
          <div class="sl-row"><label>PC Deadzone: <b id="dzVal">0%</b></label><input id="deadzone" type="range" min="0" max="20" step="0.5" value="0" /></div>
          <div class="sl-row"><label>PC Smoothing: <b id="smVal">0%</b></label><input id="smoothing" type="range" min="0" max="80" step="1" value="0" /></div>
          <div id="btnMask" style="font:11.5px ui-monospace, monospace;color:var(--muted);margin-top:8px">Buttons Bitmask: 0x00000000</div>
        </div>
        <div class="curve-box">
          <svg id="curveSvg" width="120" height="120" viewBox="0 0 120 120">
            <line x1="60" y1="6" x2="60" y2="114" stroke="#222532" stroke-width="1"/>
            <line x1="6" y1="60" x2="114" y2="60" stroke="#222532" stroke-width="1"/>
            <path id="curvePath" fill="none" stroke="#a78bfa" stroke-width="2.4" stroke-linecap="round"/>
          </svg>
          <span style="font-size:10px;color:var(--muted)">Response Curve</span>
        </div>
      </div>
      <details class="shortcut-panel" id="shortcutPanel">
        <summary>ACC keyboard shortcuts</summary>
        <p>Connect Racepad on this PC, then enable shortcuts for the current phone. They work while ACC is in focus.</p>
        <label><input type="checkbox" id="shortcutsEnabled" disabled> Enable ACC shortcuts</label>
        <div class="shortcut-fields">
          <select id="shortcutAction" aria-label="ACC action"></select>
          <input type="text" id="shortcutKey" aria-label="Key combination" maxlength="32" placeholder="Shift+T">
          <button type="button" id="saveShortcut">Save</button>
        </div>
        <p id="shortcutMessage" role="status"></p>
      </details>
    </div>
  </div>
</div>

<script>
const DEFAULT_RACEPAD = {
  power_recenter:{x:0.175,y:0.085,s:1,v:true}, status_pill:{x:0.50,y:0.085,s:1,v:true},
  gear_shifters:{x:0.825,y:0.085,s:1,v:true}, pedal_hbrake:{x:0.105,y:0.445,s:1,v:true},
  pedal_clutch:{x:0.245,y:0.445,s:1,v:true}, steering_arc:{x:0.50,y:0.41,s:1,v:true},
  pedal_brake:{x:0.755,y:0.445,s:1,v:true}, pedal_speed:{x:0.895,y:0.445,s:1,v:true},
  util_lights:{x:0.085,y:0.865,s:1,v:true}, util_horn:{x:0.175,y:0.865,s:1,v:true},
  dpad:{x:0.345,y:0.815,s:1,v:true}, face_buttons:{x:0.655,y:0.815,s:1,v:true},
  util_cam:{x:0.825,y:0.865,s:1,v:true}, util_setup:{x:0.915,y:0.865,s:1,v:true}
};
const DEFAULT_GAMEPAD = {
  power_recenter:{x:0.16,y:0.085,s:1,v:true}, status_pill:{x:0.50,y:0.085,s:1,v:true},
  menu_buttons:{x:0.84,y:0.085,s:1,v:true}, triggers_left:{x:0.15,y:0.25,s:1,v:true},
  triggers_right:{x:0.85,y:0.25,s:1,v:true}, left_stick:{x:0.15,y:0.57,s:1,v:true},
  dpad:{x:0.36,y:0.77,s:1,v:true}, lock_badge:{x:0.50,y:0.42,s:1,v:true},
  face_buttons:{x:0.64,y:0.77,s:1,v:true}, right_stick:{x:0.85,y:0.57,s:1,v:true},
  util_setup:{x:0.50,y:0.84,s:1,v:true}
};

const ipSel = document.getElementById('ipSelect');
const stage = document.getElementById('phoneStage');
let initDone = false;
let lastSig = '';
let lastPushTs = 0;

function updateDriverHint(backend) {
  const el = document.getElementById('drvHint');
  if (!el) return;
  if (backend === 'xinput') {
    el.textContent = 'Xbox 360: works in Slow Roads, Chrome games & Forza (vJoy stays Controller 1 in Windows if enabled in vJoyConf).';
  } else if (backend === 'vjoy') {
    el.textContent = 'vJoy: 4-axis DirectInput wheel for ACC / Assetto Corsa / iRacing (Xbox 360 pad unplugged).';
  } else {
    el.textContent = 'Both: streams Xbox 360 + vJoy simultaneously.';
  }
}

function drawCurve(gamma, dzPct) {
  const dz = Math.min(0.45, dzPct / 100.0);
  let d = '';
  for (let i = -24; i <= 24; i++) {
    const x = i / 24.0;
    const mag = Math.abs(x);
    let y = 0;
    if (mag > dz) {
      const rescaled = Math.min(1.0, (mag - dz) / (1.0 - dz));
      y = Math.sign(x) * Math.pow(rescaled, gamma);
    }
    d += (i === -24 ? 'M' : 'L') + (60 + x * 52).toFixed(1) + ' ' + (60 - y * 52).toFixed(1) + ' ';
  }
  document.getElementById('curvePath').setAttribute('d', d);
}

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
  const gamma = parseFloat(document.getElementById('gamma').value);
  const deadzone_pct = parseFloat(document.getElementById('deadzone').value);
  const smoothing_pct = parseFloat(document.getElementById('smoothing').value);
  document.getElementById('gammaVal').textContent = gamma.toFixed(2);
  document.getElementById('dzVal').textContent = deadzone_pct.toFixed(1) + '%';
  document.getElementById('smVal').textContent = smoothing_pct.toFixed(0) + '%';
  updateDriverHint(backend);
  drawCurve(gamma, deadzone_pct);
  await fetch('/api/config', {
    method: 'POST', headers: {'Content-Type':'application/json'},
    body: JSON.stringify({ backend, xinput_preset: preset, gamma, deadzone_pct, smoothing_pct })
  });
}

ipSel.addEventListener('change', () => loadQr(ipSel.value));
document.querySelectorAll('input[name="backend"], input[name="preset"], input[type="range"]')
  .forEach(el => el.addEventListener('change', pushConfig));
['gamma','deadzone','smoothing'].forEach(id => document.getElementById(id).addEventListener('input', () => {
  drawCurve(parseFloat(document.getElementById('gamma').value), parseFloat(document.getElementById('deadzone').value));
}));

const shortcutPanel = document.getElementById('shortcutPanel');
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

shortcutPanel.addEventListener('toggle', () => { if (shortcutPanel.open) loadShortcuts(); });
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
  } catch (error) {
    shortcutMessage.textContent = error.message;
  } finally {
    shortcutSave.disabled = false;
  }
});

function pedalHtml(id, label, color) {
  return `<div class="pedal-pill" id="box_${id}">
    <div class="pedal-fill" id="fill_${id}" style="background:linear-gradient(180deg, ${color}88, ${color}24);"></div>
    <span class="pedal-lbl" style="color:${color}">${label}</span>
    <span class="pedal-num" id="num_${id}">0</span>
  </div>`;
}

function dpadHtml(prefix) {
  return `<div class="t-grid">
    <div class="cbtn" id="${prefix}_du">▲</div>
    <div class="t-row"><div class="cbtn" id="${prefix}_dl">◀</div><div class="cbtn" id="${prefix}_dd">▼</div><div class="cbtn" id="${prefix}_dr">▶</div></div>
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
    <div class="cbtn" id="${prefix}_y" style="color:#fbbf24;font-size:${ly.length>2?'9px':''}">${ly}</div>
    <div class="t-row"><div class="cbtn" id="${prefix}_x" style="color:#60a5fa;font-size:${lx.length>2?'9px':''}">${lx}</div><div class="cbtn" id="${prefix}_a" style="color:#34d399;font-size:${la.length>2?'9px':''}">${la}</div><div class="cbtn" id="${prefix}_b" style="color:#f87171;font-size:${lb.length>2?'9px':''}">${lb}</div></div>
  </div>`;
}

function builtInMarkup(id, labels) {
  const L = labels || {};
  switch (id) {
    case 'power_recenter': return `<div class="cap"><span id="st_pwr">⏻</span><span>📍</span></div>`;
    case 'status_pill': return `<div class="cap"><span id="rpStatus">• IDLE</span></div>`;
    case 'gear_shifters': return `<div class="cap"><span id="b_gd">${escHtml(L.gear_down || 'GEAR v')}</span><span id="b_gu">${escHtml(L.gear_up || 'GEAR ^')}</span></div>`;
    case 'menu_buttons': return `<div class="cap"><span id="b_back">${escHtml(L.menu_back || 'BACK')}</span><span id="b_start">${escHtml(L.menu_start || 'START')}</span></div>`;
    case 'triggers_left': return `<div class="cap"><span id="gp_lt">${escHtml(L.trig_lt || 'LT')}: 0%</span><span id="b_lb">${escHtml(L.trig_lb || 'LB')}</span></div>`;
    case 'triggers_right': return `<div class="cap"><span id="b_rb">${escHtml(L.trig_rb || 'RB')}</span><span id="gp_rt">${escHtml(L.trig_rt || 'RT')}: 0%</span></div>`;
    case 'pedal_hbrake': return pedalHtml('p0', escHtml(L.pedal_hbrake || 'H-BRAKE'), '#f59e0b');
    case 'pedal_clutch': return pedalHtml('p1', escHtml(L.pedal_clutch || 'CLUTCH'), '#22d3ee');
    case 'pedal_brake': return pedalHtml('p2', escHtml(L.pedal_brake || 'BRAKE'), '#ef4444');
    case 'pedal_speed': return pedalHtml('p3', escHtml(L.pedal_speed || 'SPEED'), '#10b981');
    case 'steering_arc': return `<div class="steer-box">
      <svg width="144" height="94" viewBox="0 0 166 108">
        <path d="M 21 86 A 64 64 0 1 1 145 86" fill="none" stroke="#282a34" stroke-width="7" stroke-linecap="round"/>
        <line x1="83" y1="8" x2="83" y2="22" stroke="#6b7280" stroke-width="2"/>
        <circle id="steerDot" cx="83" cy="15" r="6" fill="#c4b5fd" />
      </svg>
      <div id="steerDeg" class="steer-deg">0%</div>
      <div class="rp-badge">• RACEPAD •</div>
    </div>`;
    case 'left_stick': return `<div class="stick-ring"><div id="lsKnob" class="stick-knob">${escHtml(L.left_stick || 'LS')}</div></div>`;
    case 'right_stick': return `<div class="stick-ring"><div id="rsKnob" class="stick-knob">${escHtml(L.right_stick || 'RS')}</div></div>`;
    case 'lock_badge': return `<div class="rp-badge">${escHtml(L.lock_badge || 'GAMEPAD')}</div>`;
    case 'util_lights': return `<div class="cbtn" id="b_lights" title="${escHtml(L.util_lights || 'Lights')}">💡</div>`;
    case 'util_horn': return `<div class="cbtn" id="b_horn" title="${escHtml(L.util_horn || 'Horn')}">🔊</div>`;
    case 'util_cam': return `<div class="cbtn" id="b_cam" title="${escHtml(L.util_cam || 'Cam')}">◎</div>`;
    case 'util_setup': return `<div class="cbtn" title="${escHtml(L.util_setup || 'Setup')}">⚙</div>`;
    case 'dpad': return dpadHtml('b');
    case 'face_buttons': return faceHtml('b', L);
    default: return '';
  }
}

function argbToHex(c) {
  return '#' + (c & 0xFFFFFF).toString(16).padStart(6, '0');
}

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
    html += `<div class="ctrl" style="left:${(p.x*100).toFixed(2)}%;top:${(p.y*100).toFixed(2)}%;transform:translate(-50%,-50%) scale(${scale});">${builtInMarkup(id, labels)}</div>`;
  }
  for (const c of customs) {
    if (c.v === false) continue;
    const col = argbToHex(c.color || 0xFFA78BFA);
    const scale = c.s || 1;
    const id = escHtml(c.id);
    const inner = c.kind === 'slider'
      ? pedalHtml(id, escHtml(c.label || 'SLIDER'), col)
      : `<div class="custom-btn" id="cbtn_${id}">${escHtml(c.label || 'BTN')}</div>`;
    html += `<div class="ctrl" style="left:${(c.x*100).toFixed(2)}%;top:${(c.y*100).toFixed(2)}%;transform:translate(-50%,-50%) scale(${scale});">${inner}</div>`;
  }
  stage.innerHTML = html;
}

function setOn(id, active) {
  const el = document.getElementById(id);
  if (el) el.classList.toggle('on', !!active);
}

function updatePedal(id, val, color) {
  const f = document.getElementById('fill_' + id);
  const n = document.getElementById('num_' + id);
  const b = document.getElementById('box_' + id);
  if (f) f.style.height = val + '%';
  if (n) n.textContent = val;
  if (b) b.style.borderColor = val > 0 ? color : '#282a34';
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
        `<div class="drv-row"><span>${d.name}</span><span class="${d.available ? 'ok' : 'bad'}">${d.available ? (k === 'vjoy' ? d.button_count + ' BUTTONS' : 'READY') : 'MISSING'}</span></div>`
      ).join('');
      drawCurve(s.config.gamma, s.config.deadzone_pct);
    }
    if (Date.now() - lastPushTs > 600) {
      const bRadio = document.querySelector(`input[name="backend"][value="${s.selected_backend}"]`);
      if (bRadio && !bRadio.checked) bRadio.checked = true;
      const pRadio = document.querySelector(`input[name="preset"][value="${s.config.xinput_preset}"]`);
      if (pRadio && !pRadio.checked) pRadio.checked = true;
      updateDriverHint(s.selected_backend);
    }

    document.getElementById('hostBadge').textContent = s.pc_name || '';
    document.getElementById('drvPill').textContent = `${s.active_backend} • UDP :${s.udp_port}`;
    const dot = document.getElementById('connDot');
    dot.className = 'dot ' + (s.packet_hz > 0 ? 'live' : (s.watchdog_tripped ? 'wd' : ''));
    document.getElementById('connTxt').textContent = s.packet_hz > 0 ? `${s.client_addr} • ${s.packet_hz} Hz` : s.client_addr;
    document.getElementById('modeBadge').textContent = `${s.mode_name.toUpperCase()} • ${s.packet_hz} Hz` + (s.phone_layout ? ' • LIVE LAYOUT' : '');

    const isGp = s.mode_name === 'Gamepad';
    const layoutForMode = (s.phone_layout && ((isGp && s.phone_layout.mode === 1) || (!isGp && s.phone_layout.mode === 0))) ? s.phone_layout : null;
    const sig = s.mode_name + '|' + JSON.stringify(layoutForMode);
    if (sig !== lastSig) {
      lastSig = sig;
      buildStage(isGp, layoutForMode);
    }

    // Update live telemetry on current layout nodes
    const norm0 = Math.max(-1, Math.min(1, s.axis0 / 32767.0));
    const stPwr = document.getElementById('st_pwr');
    if (stPwr) stPwr.style.color = s.packet_hz > 0 ? '#10b981' : '#d1d5db';
    const rpSt = document.getElementById('rpStatus');
    if (rpSt) rpSt.textContent = s.packet_hz > 0 ? `CONNECTED • ${s.packet_hz} Hz` : '• IDLE';

    const dotEl = document.getElementById('steerDot');
    const degEl = document.getElementById('steerDeg');
    if (dotEl && degEl) {
      const ang = (norm0 * 112 - 90) * Math.PI / 180.0;
      dotEl.setAttribute('cx', (83 + 64 * Math.cos(ang)).toFixed(1));
      dotEl.setAttribute('cy', (79 + 64 * Math.sin(ang)).toFixed(1));
      degEl.textContent = Math.round(norm0 * 100) + '%';
    }

    updatePedal('p0', s.p0, '#f59e0b');
    updatePedal('p1', s.p1, '#22d3ee');
    updatePedal('p2', s.p2, '#ef4444');
    updatePedal('p3', s.p3, '#10b981');

    const ls = document.getElementById('lsKnob');
    const rs = document.getElementById('rsKnob');
    if (ls) ls.style.transform = `translate(${((s.axis0/32767)*28).toFixed(1)}px, ${(-(s.axis1/32767)*28).toFixed(1)}px)`;
    if (rs) rs.style.transform = `translate(${((s.axis2/32767)*28).toFixed(1)}px, ${(-(s.axis3/32767)*28).toFixed(1)}px)`;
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
          updatePedal(c.id, axisVals[c.target] || 0, argbToHex(c.color || 0xFFA78BFA));
        } else if (c.kind === 'shortcut') {
          const word = c.target < 32 ? s.shortcuts_low : s.shortcuts_high;
          setOn('cbtn_' + c.id, (word >>> (c.target % 32)) & 1);
        } else {
          setOn('cbtn_' + c.id, (m >>> c.target) & 1);
        }
      }
    }

    document.getElementById('btnMask').textContent = 'Buttons Bitmask: 0x' + m.toString(16).padStart(8, '0').toUpperCase();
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
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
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
