"""Racepad PC Companion Desktop App (Tkinter + QR Pairing + Live Telemetry)."""

import argparse
import time
import tkinter as tk
from tkinter import ttk
from typing import Any

from PIL import ImageTk
import qrcode

from drivers import ProcessingConfig, VJoyBackend, ViGEmXInputBackend
from protocol import MODE_GAMEPAD
from server import RacepadServer, get_local_ipv4_addresses
from web_ui import RacepadWebServer


class RacepadCompanionApp:
    """OLED-dark Windows GUI for pairing, driver selection, tuning, and telemetry."""

    BG = "#090A0E"
    CARD = "#12141B"
    BORDER = "#262A36"
    FG = "#F3F4F6"
    MUTED = "#9CA3AF"
    ACCENT = "#A78BFA"
    GREEN = "#10B981"
    RED = "#EF4444"

    def __init__(self, port: int = 5555) -> None:
        self.root = tk.Tk()
        self.root.title("Racepad PC Companion")
        self.root.geometry("820x560")
        self.root.configure(bg=self.BG)
        self.root.resizable(False, False)

        self.backends = {
            "vjoy": VJoyBackend(device_id=1),
            "xinput": ViGEmXInputBackend(),
        }
        self.server = RacepadServer(self.backends, port=port)
        self.web_ui = RacepadWebServer(self.server, self.backends, web_port=8765)
        self.ips = get_local_ipv4_addresses()
        self.selected_ip = tk.StringVar(value=self.ips[0])
        self.backend_var = tk.StringVar(value=self._default_backend_key())
        self.preset_var = tk.StringVar(value="arcade")
        self.gamma_var = tk.DoubleVar(value=1.0)
        self.deadzone_var = tk.DoubleVar(value=0.0)
        self.smoothing_var = tk.DoubleVar(value=0.0)

        self._qr_photo: Any = None
        self._build_ui()
        self._refresh_qr()
        self.server.start()
        self.web_ui.start()
        self.root.protocol("WM_DELETE_WINDOW", self._on_close)
        self.root.after(33, self._tick_telemetry)

    def _default_backend_key(self) -> str:
        if self.backends["xinput"].available:
            return "xinput"
        return "vjoy"

    def _build_ui(self) -> None:
        style = ttk.Style()
        style.theme_use("clam")
        style.configure("TCombobox", fieldbackground=self.CARD, background=self.CARD, foreground=self.FG)

        header = tk.Frame(self.root, bg=self.BG)
        header.pack(fill="x", padx=18, pady=(14, 8))
        tk.Label(header, text="RACEPAD PC COMPANION", fg=self.FG, bg=self.BG, font=("Segoe UI", 14, "bold")).pack(side="left")
        self.status_lbl = tk.Label(header, text="LISTENING :5555", fg=self.GREEN, bg=self.BG, font=("Consolas", 10, "bold"))
        self.status_lbl.pack(side="right")

        body = tk.Frame(self.root, bg=self.BG)
        body.pack(fill="both", expand=True, padx=18, pady=6)

        # Left column: QR Pairing + Driver Status
        left = tk.Frame(body, bg=self.CARD, highlightbackground=self.BORDER, highlightthickness=1, width=290)
        left.pack(side="left", fill="y", padx=(0, 12))
        left.pack_propagate(False)

        tk.Label(left, text="PAIRING (WI-FI / USB TETHER)", fg=self.MUTED, bg=self.CARD, font=("Segoe UI", 9, "bold")).pack(pady=(12, 6))
        ip_combo = ttk.Combobox(left, textvariable=self.selected_ip, values=self.ips, state="readonly", width=22)
        ip_combo.pack(pady=4)
        ip_combo.bind("<<ComboboxSelected>>", lambda _e: self._refresh_qr())

        self.qr_label = tk.Label(left, bg="#FFFFFF")
        self.qr_label.pack(pady=10)
        self.uri_label = tk.Label(left, text="", fg=self.ACCENT, bg=self.CARD, font=("Consolas", 9))
        self.uri_label.pack(pady=(0, 10))

        tk.Label(left, text="VIRTUAL DRIVERS", fg=self.MUTED, bg=self.CARD, font=("Segoe UI", 9, "bold")).pack(pady=(6, 4))
        for key, label in (("vjoy", "vJoy Wheel"), ("xinput", "ViGEmBus Xbox 360")):
            b = self.backends[key]
            color = self.GREEN if b.available else self.RED
            state_txt = "READY" if b.available else "MISSING"
            row = tk.Frame(left, bg=self.CARD)
            row.pack(fill="x", padx=14, pady=2)
            tk.Label(row, text=f"● {label}", fg=color, bg=self.CARD, font=("Segoe UI", 9, "bold")).pack(side="left")
            tk.Label(row, text=state_txt, fg=color, bg=self.CARD, font=("Consolas", 9)).pack(side="right")

        # Right column: Driver Controls + Live Telemetry
        right = tk.Frame(body, bg=self.BG)
        right.pack(side="right", fill="both", expand=True)

        cfg_card = tk.Frame(right, bg=self.CARD, highlightbackground=self.BORDER, highlightthickness=1)
        cfg_card.pack(fill="x", pady=(0, 12))

        tk.Label(cfg_card, text="OUTPUT DRIVER & TUNING", fg=self.MUTED, bg=self.CARD, font=("Segoe UI", 9, "bold")).grid(row=0, column=0, columnspan=4, sticky="w", padx=14, pady=(10, 6))

        tk.Label(cfg_card, text="Controller:", fg=self.FG, bg=self.CARD).grid(row=1, column=0, sticky="w", padx=14, pady=4)
        tk.Radiobutton(cfg_card, text="Xbox 360 (XInput)", variable=self.backend_var, value="xinput", command=self._on_backend_change, bg=self.CARD, fg=self.FG, selectcolor=self.BG, activebackground=self.CARD).grid(row=1, column=1, sticky="w")
        tk.Radiobutton(cfg_card, text="vJoy (4-Axis Wheel)", variable=self.backend_var, value="vjoy", command=self._on_backend_change, bg=self.CARD, fg=self.FG, selectcolor=self.BG, activebackground=self.CARD).grid(row=1, column=2, sticky="w")
        tk.Radiobutton(cfg_card, text="Both", variable=self.backend_var, value="both", command=self._on_backend_change, bg=self.CARD, fg=self.FG, selectcolor=self.BG, activebackground=self.CARD).grid(row=1, column=3, sticky="w")

        tk.Label(cfg_card, text="XInput Pedals:", fg=self.FG, bg=self.CARD).grid(row=2, column=0, sticky="w", padx=14, pady=4)
        tk.Radiobutton(cfg_card, text="Arcade (LB/RB)", variable=self.preset_var, value="arcade", command=self._push_config, bg=self.CARD, fg=self.FG, selectcolor=self.BG, activebackground=self.CARD).grid(row=2, column=1, sticky="w")
        tk.Radiobutton(cfg_card, text="Analog R-Stick Y", variable=self.preset_var, value="analog_stick", command=self._push_config, bg=self.CARD, fg=self.FG, selectcolor=self.BG, activebackground=self.CARD).grid(row=2, column=2, sticky="w")

        self._add_slider(cfg_card, "PC Gamma:", self.gamma_var, 0.5, 2.5, 0.05, 3)
        self._add_slider(cfg_card, "PC Deadzone %:", self.deadzone_var, 0.0, 20.0, 0.5, 4)
        self._add_slider(cfg_card, "PC Smoothing %:", self.smoothing_var, 0.0, 80.0, 1.0, 5)

        tele_card = tk.Frame(right, bg=self.CARD, highlightbackground=self.BORDER, highlightthickness=1)
        tele_card.pack(fill="both", expand=True)

        top_t = tk.Frame(tele_card, bg=self.CARD)
        top_t.pack(fill="x", padx=14, pady=(10, 6))
        tk.Label(top_t, text="LIVE TELEMETRY", fg=self.MUTED, bg=self.CARD, font=("Segoe UI", 9, "bold")).pack(side="left")
        self.meta_lbl = tk.Label(top_t, text="0 Hz | Idle", fg=self.ACCENT, bg=self.CARD, font=("Consolas", 9))
        self.meta_lbl.pack(side="right")

        self.steer_canvas = tk.Canvas(tele_card, height=28, bg=self.BG, highlightthickness=0)
        self.steer_canvas.pack(fill="x", padx=14, pady=(4, 8))
        self.steer_lbl = tk.Label(tele_card, text="Steering / LX: 0", fg=self.FG, bg=self.CARD, font=("Consolas", 9))
        self.steer_lbl.pack(anchor="w", padx=14)

        self.pedal_bars: list[tuple[tk.Canvas, tk.Label, str]] = []
        for title, color in (("H-Brake / LT", "#F59E0B"), ("Clutch", "#22D3EE"), ("Brake / RT", "#EF4444"), ("Speed", "#10B981")):
            row = tk.Frame(tele_card, bg=self.CARD)
            row.pack(fill="x", padx=14, pady=4)
            lbl = tk.Label(row, text=f"{title:12s}   0%", fg=self.FG, bg=self.CARD, font=("Consolas", 9), width=18, anchor="w")
            lbl.pack(side="left")
            cv = tk.Canvas(row, height=16, bg=self.BG, highlightthickness=0)
            cv.pack(side="left", fill="x", expand=True)
            self.pedal_bars.append((cv, lbl, color))

        self.btn_lbl = tk.Label(tele_card, text="Buttons: 0x00000000", fg=self.MUTED, bg=self.CARD, font=("Consolas", 9))
        self.btn_lbl.pack(anchor="w", padx=14, pady=(8, 10))

    def _add_slider(self, parent: tk.Frame, label: str, var: tk.DoubleVar, lo: float, hi: float, res: float, row: int) -> None:
        tk.Label(parent, text=label, fg=self.FG, bg=self.CARD).grid(row=row, column=0, sticky="w", padx=14, pady=2)
        scale = tk.Scale(
            parent,
            variable=var,
            from_=lo,
            to=hi,
            resolution=res,
            orient="horizontal",
            length=260,
            bg=self.CARD,
            fg=self.FG,
            troughcolor=self.BG,
            highlightthickness=0,
            command=lambda _v: self._push_config(),
        )
        scale.grid(row=row, column=1, columnspan=2, sticky="w", pady=2)

    def _refresh_qr(self) -> None:
        uri = f"racepad://{self.selected_ip.get()}:{self.server.port}"
        self.uri_label.config(text=uri)
        qr_img = qrcode.make(uri).resize((168, 168))
        self._qr_photo = ImageTk.PhotoImage(qr_img)
        self.qr_label.config(image=self._qr_photo)

    def _on_backend_change(self) -> None:
        self.server.set_backend(self.backend_var.get())

    def _push_config(self) -> None:
        self.server.update_config(
            ProcessingConfig(
                xinput_preset=self.preset_var.get(),
                gamma=float(self.gamma_var.get()),
                deadzone_pct=float(self.deadzone_var.get()),
                smoothing_pct=float(self.smoothing_var.get()),
            )
        )

    def _tick_telemetry(self) -> None:
        snap = self.server.get_snapshot()
        mode_name = "Gamepad" if snap.mode == MODE_GAMEPAD else "Racepad"
        wd_txt = "WATCHDOG ZEROED" if snap.watchdog_tripped else "ACTIVE"
        self.meta_lbl.config(text=f"{mode_name} | {snap.packet_hz} Hz | {snap.client_addr} | {wd_txt}")
        self.status_lbl.config(
            text=f"{snap.active_backend} • :{self.server.port}",
            fg=self.RED if snap.watchdog_tripped else self.GREEN,
        )

        # Draw centered steering bar
        w = max(1, self.steer_canvas.winfo_width())
        self.steer_canvas.delete("all")
        mid = w / 2.0
        norm = snap.axis0 / 32767.0
        x_end = mid + norm * (mid - 4)
        self.steer_canvas.create_line(mid, 0, mid, 28, fill=self.BORDER, width=2)
        self.steer_canvas.create_rectangle(min(mid, x_end), 4, max(mid, x_end), 24, fill=self.ACCENT, width=0)
        self.steer_lbl.config(text=f"Steering / LX: {norm:+.2f} ({snap.axis0})")

        vals = (snap.p0, snap.p1, snap.p2, snap.p3)
        titles = ("H-Brake / LT", "Clutch", "Brake / RT", "Speed")
        for (cv, lbl, color), val, title in zip(self.pedal_bars, vals, titles):
            lbl.config(text=f"{title:12s} {val:3d}%")
            cw = max(1, cv.winfo_width())
            cv.delete("all")
            cv.create_rectangle(0, 2, int(cw * (val / 100.0)), 14, fill=color, width=0)

        self.btn_lbl.config(text=f"Buttons Bitmask: 0x{snap.buttons:08X}")
        self.root.after(33, self._tick_telemetry)

    def _on_close(self) -> None:
        self.web_ui.stop()
        self.server.stop()
        self.root.destroy()

    def run(self) -> None:
        self.root.mainloop()


def run_web_only(port: int = 5555, web_port: int = 8765) -> None:
    """Run PC Companion UDP server and localhost Web UI without Tkinter window."""
    backends = {
        "vjoy": VJoyBackend(device_id=1),
        "xinput": ViGEmXInputBackend(),
    }
    server = RacepadServer(backends, port=port)
    web = RacepadWebServer(server, backends, web_port=web_port)
    server.start()
    bound_web = web.start()
    print(f"Racepad PC Web UI: http://localhost:{bound_web} (UDP :{port})", flush=True)
    try:
        while True:
            time.sleep(1.0)
    except KeyboardInterrupt:
        pass
    finally:
        web.stop()
        server.stop()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Racepad PC Companion")
    parser.add_argument("--web", action="store_true", help="Run localhost Web UI without Tkinter window")
    parser.add_argument("--port", type=int, default=5555, help="UDP port (default 5555)")
    parser.add_argument("--web-port", type=int, default=8765, help="Localhost HTTP UI port (default 8765)")
    args = parser.parse_args()
    if args.web:
        run_web_only(port=args.port, web_port=args.web_port)
    else:
        RacepadCompanionApp(port=args.port).run()
