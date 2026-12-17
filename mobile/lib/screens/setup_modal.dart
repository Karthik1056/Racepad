import 'package:flutter/material.dart';

import '../models/controller_settings.dart';
import '../models/input_state.dart';
import '../models/layout_config.dart';
import '../services/udp_service.dart';
import '../utils/tuning_math.dart';
import '../widgets/spring_pedal.dart';
import 'qr_scanner_screen.dart';

/// Full-screen single-scroll OLED settings page (no tabs).
class SetupModal extends StatefulWidget {
  final ControllerSettings settings;
  final LayoutConfig layout;
  final double rawDeg;
  final VoidCallback onRecenter;
  final VoidCallback onEnterEditLayout;
  final ValueChanged<ControllerMode> onResetLayout;
  final ValueChanged<bool> onSetShiftersJoined;
  final void Function(String, ControllerSettings, bool) onSaveLayoutPreset;
  final VoidCallback onInstallAccPreset;
  final ValueChanged<String> onLoadLayoutPreset;
  final ValueChanged<String> onDeleteLayoutPreset;
  final ValueChanged<ControllerSettings> onApply;

  const SetupModal({
    super.key,
    required this.settings,
    required this.layout,
    required this.rawDeg,
    required this.onRecenter,
    required this.onEnterEditLayout,
    required this.onResetLayout,
    required this.onSetShiftersJoined,
    required this.onSaveLayoutPreset,
    required this.onInstallAccPreset,
    required this.onLoadLayoutPreset,
    required this.onDeleteLayoutPreset,
    required this.onApply,
  });

  @override
  State<SetupModal> createState() => _SetupModalState();
}

class _SetupModalState extends State<SetupModal> {
  late ControllerSettings _draft;
  late final TextEditingController _ipCtrl;
  late final TextEditingController _portCtrl;

  @override
  void initState() {
    super.initState();
    _draft = ControllerSettings.fromJson(widget.settings.toJson());
    _ipCtrl = TextEditingController(text: _draft.pcIp);
    _portCtrl = TextEditingController(text: '${_draft.port}');
  }

  @override
  void dispose() {
    _ipCtrl.dispose();
    _portCtrl.dispose();
    super.dispose();
  }

  void _commitAndClose() {
    _draft.pcIp = _ipCtrl.text.trim();
    _draft.port = int.tryParse(_portCtrl.text.trim()) ?? 5555;
    widget.onApply(_draft);
    Navigator.of(context).pop();
  }

  bool _discovering = false;

  Future<void> _autoFindPc() async {
    setState(() => _discovering = true);
    final port = int.tryParse(_portCtrl.text.trim()) ?? 5555;
    final foundIp = await UdpService.discoverPc(port: port);
    if (!mounted) return;
    setState(() => _discovering = false);
    if (foundIp != null) {
      setState(() {
        _ipCtrl.text = foundIp;
        _draft.pcIp = foundIp;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Found PC Companion at $foundIp')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No PC found via broadcast. Check Wi-Fi & Firewall, or Scan QR.',
          ),
        ),
      );
    }
  }

  Future<void> _promptSavePreset() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF0E0E14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Save Layout Preset',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Preset Name',
                    hintText: 'e.g. ACC Ferrari 296 GT3',
                    hintStyle: TextStyle(color: Color(0xFF6B7280)),
                    labelStyle: TextStyle(color: Color(0xFFA78BFA)),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFF2A2A34)),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFA78BFA),
                        foregroundColor: Colors.black,
                      ),
                      onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (name != null && mounted) {
      widget.onSaveLayoutPreset(name, _draft, false);
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved layout "${name.isEmpty ? 'Custom' : name}"'),
        ),
      );
    }
  }

  Future<void> _scanQr() async {
    final res = await Navigator.of(context).push<({String ip, int port})>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (res != null && mounted) {
      setState(() {
        _ipCtrl.text = res.ip;
        _portCtrl.text = '${res.port}';
        _draft.pcIp = res.ip;
        _draft.port = res.port;
      });
    }
  }

  Widget _sectionCard({required String title, required List<Widget> children}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0D0E14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF242632)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: Color(0xFFA78BFA),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    String? hint,
    required String valueText,
    required double value,
    required double min,
    required double max,
    int? divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFFE5E7EB),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF171822),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF2B2D3A)),
                ),
                child: Text(
                  valueText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                hint,
                style: const TextStyle(color: Color(0xFF8E929E), fontSize: 11),
              ),
            ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: const Color(0xFFA78BFA),
              inactiveTrackColor: const Color(0xFF252734),
              thumbColor: const Color(0xFFC4B5FD),
              overlayColor: const Color(0x22A78BFA),
              trackHeight: 4,
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _steeringReading(String label, String value) => Column(
    children: [
      Text(label, style: const TextStyle(color: Color(0xFFADB0C0))),
      Text(
        value,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 26),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final steeringPreview = TuningMath.processSteering(
      rawDeg: widget.rawDeg,
      prevNorm: 0,
      settings: _draft,
      smooth: false,
    );
    final activePreset = widget.layout.activePreset(_draft.activeLayout);
    final modePresets = widget.layout.savedPresets
        .where((p) => p.mode == _draft.activeLayout)
        .toList();
    return Scaffold(
      backgroundColor: const Color(0xFF050508),
      body: SafeArea(
        child: Column(
          children: [
            // Full-width header
            Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              decoration: const BoxDecoration(
                color: Color(0xFF0A0B10),
                border: Border(bottom: BorderSide(color: Color(0xFF222430))),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Text(
                    'Settings',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _commitAndClose,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFA78BFA),
                      foregroundColor: const Color(0xFF100B1A),
                    ),
                    icon: const Icon(Icons.check),
                    label: const Text('Save'),
                  ),
                ],
              ),
            ),
            // Full-screen continuous vertical scroll
            Expanded(
              child: Scrollbar(
                thumbVisibility: true,
                child: ListView(
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 92),
                  children: [
                    _sectionCard(
                      title: '1. PC Connection & Controller Mode',
                      children: [
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: _ipCtrl,
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(
                                  labelText:
                                      'PC IP Address (Wi-Fi or USB Tether)',
                                  labelStyle: TextStyle(
                                    color: Color(0xFF9CA3AF),
                                  ),
                                  filled: true,
                                  fillColor: Color(0xFF07080C),
                                  enabledBorder: OutlineInputBorder(
                                    borderSide: BorderSide(
                                      color: Color(0xFF282A34),
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderSide: BorderSide(
                                      color: Color(0xFFA78BFA),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _portCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(color: Colors.white),
                                decoration: const InputDecoration(
                                  labelText: 'UDP Port',
                                  labelStyle: TextStyle(
                                    color: Color(0xFF9CA3AF),
                                  ),
                                  filled: true,
                                  fillColor: Color(0xFF07080C),
                                  enabledBorder: OutlineInputBorder(
                                    borderSide: BorderSide(
                                      color: Color(0xFF282A34),
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderSide: BorderSide(
                                      color: Color(0xFFA78BFA),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF10B981),
                                side: const BorderSide(
                                  color: Color(0xFF10B981),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 18,
                                ),
                              ),
                              onPressed: _discovering ? null : _autoFindPc,
                              icon: Icon(
                                _discovering ? Icons.sync : Icons.wifi_find,
                                size: 18,
                              ),
                              label: Text(
                                _discovering ? 'Finding...' : 'Auto-Find',
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFA78BFA),
                                side: const BorderSide(
                                  color: Color(0xFFA78BFA),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 18,
                                ),
                              ),
                              onPressed: _scanQr,
                              icon: const Icon(Icons.qr_code_scanner, size: 18),
                              label: const Text('QR'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Controller Layout',
                          style: TextStyle(
                            color: Color(0xFFD1D5DB),
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            for (final mode in ControllerMode.values)
                              ChoiceChip(
                                avatar: Icon(
                                  mode == ControllerMode.racepad
                                      ? Icons.sports_motorsports
                                      : Icons.sports_esports,
                                ),
                                label: Text(
                                  mode == ControllerMode.racepad
                                      ? 'Racepad ? Wheel + pedals'
                                      : 'Gamepad ? Dual sticks',
                                ),
                                padding: const EdgeInsets.all(12),
                                selectedColor: const Color(0xFF382B55),
                                selected: _draft.activeLayout == mode,
                                onSelected: (_) =>
                                    setState(() => _draft.activeLayout = mode),
                              ),
                          ],
                        ),
                        SwitchListTile(
                          secondary: const Icon(
                            Icons.palette_outlined,
                            color: Color(0xFF9D75E3),
                          ),
                          title: const Text('Purple accent lighting'),
                          value: _draft.v2Appearance,
                          onChanged: (value) =>
                              setState(() => _draft.v2Appearance = value),
                        ),
                        const Text(
                          'UDP Polling Rate',
                          style: TextStyle(
                            color: Color(0xFFD1D5DB),
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final hz in [60, 90, 120])
                              ChoiceChip(
                                label: Text('$hz Hz'),
                                selected: _draft.pollingRateHz == hz,
                                onSelected: (_) =>
                                    setState(() => _draft.pollingRateHz = hz),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Auto-Recenter on Connect',
                            style: TextStyle(color: Colors.white, fontSize: 13),
                          ),
                          value: _draft.autoRecenterOnConnect,
                          onChanged: (v) =>
                              setState(() => _draft.autoRecenterOnConnect = v),
                        ),
                      ],
                    ),
                    _sectionCard(
                      title: '2. Layout Editor & Saved Presets',
                      children: [
                        if (_draft.activeLayout == ControllerMode.racepad &&
                            widget.layout.racepad['gear_shifters']?.visible !=
                                false)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Combine gear shifters'),
                            subtitle: const Text(
                              'Move upshift and downshift as one control.',
                            ),
                            value: widget.layout.shiftersJoined,
                            onChanged: (joined) {
                              widget.onSetShiftersJoined(joined);
                              setState(() {});
                            },
                          ),
                        const Text(
                          'Drag controls anywhere, resize 0.6x–1.6x, hide unwanted buttons, or add new mapped buttons and analog sliders.',
                          style: TextStyle(
                            color: Color(0xFF9CA3AF),
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFA78BFA),
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () {
                                _commitAndClose();
                                widget.onEnterEditLayout();
                              },
                              icon: const Icon(Icons.tune),
                              label: const Text('Open Layout Editor'),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF10B981),
                                side: const BorderSide(
                                  color: Color(0xFF10B981),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: _promptSavePreset,
                              icon: const Icon(Icons.bookmark_add_outlined),
                              label: const Text('Save as New'),
                            ),
                            if (activePreset != null)
                              OutlinedButton(
                                onPressed: () {
                                  widget.onSaveLayoutPreset(
                                    activePreset.name,
                                    _draft,
                                    true,
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Updated "${activePreset.name}"',
                                      ),
                                    ),
                                  );
                                },
                                child: Text('Update ${activePreset.name}'),
                              ),
                            if (_draft.activeLayout == ControllerMode.racepad &&
                                !modePresets.any(
                                  (p) => p.id == LayoutConfig.accPresetId,
                                ))
                              OutlinedButton(
                                onPressed: () {
                                  widget.onInstallAccPreset();
                                  _commitAndClose();
                                },
                                child: const Text(
                                  'Use Assetto Corsa Competizione layout',
                                ),
                              ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFEF4444),
                                side: const BorderSide(
                                  color: Color(0xFFEF4444),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () {
                                widget.onResetLayout(_draft.activeLayout);
                                setState(() {});
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Layout reset to default mockup',
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.restart_alt),
                              label: const Text('Reset to Default'),
                            ),
                          ],
                        ),
                        if (activePreset?.id == LayoutConfig.accPresetId)
                          const Text(
                            'For ACC, use the vJoy backend with at least 19 buttons. In ACC Controls bind steering to X, throttle to Y, brake to Z, clutch to Rx, and each labeled button to its action.',
                          ),
                        if (modePresets.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          const Text(
                            'Saved Layouts (Tap to Load)',
                            style: TextStyle(
                              color: Color(0xFFD1D5DB),
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final p in modePresets)
                                InputChip(
                                  label: Text(p.name),
                                  selected: p.id == activePreset?.id,
                                  avatar: const Icon(
                                    Icons.dashboard_customize,
                                    size: 16,
                                    color: Color(0xFFA78BFA),
                                  ),
                                  onSelected: (_) {
                                    _draft = _draft.withTuning(p.tuning);
                                    widget.onLoadLayoutPreset(p.id);
                                    setState(() {});
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Loaded layout "${p.name}"',
                                        ),
                                      ),
                                    );
                                  },
                                  onDeleted: () {
                                    widget.onDeleteLayoutPreset(p.id);
                                    setState(() {});
                                  },
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                    _sectionCard(
                      title: '3. Steering Presets & Calibration',
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final entry in {
                              TuningPreset.simRacing: 'Sim Racing (900°)',
                              TuningPreset.f1Gt3: 'F1 / GT3 (360°)',
                              TuningPreset.arcade: 'Arcade / Forza (270°)',
                              TuningPreset.truckSim: 'Truck Sim (900°)',
                            }.entries)
                              ActionChip(
                                label: Text(
                                  entry.value,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onPressed: () => setState(
                                  () => _draft.applyPreset(entry.key),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF07080C),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF232532)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _steeringReading(
                                  'Phone angle',
                                  '${widget.rawDeg.round()}°',
                                ),
                              ),
                              Expanded(
                                child: _steeringReading(
                                  'Steering target',
                                  '${(steeringPreview.norm * 100).round()}%',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TextButton(
                              onPressed: widget.onRecenter,
                              child: const Text('Set center'),
                            ),
                            TextButton(
                              onPressed: widget.rawDeg.abs() < 30
                                  ? null
                                  : () => setState(
                                      () => _draft.physicalMaxTiltDeg = widget
                                          .rawDeg
                                          .abs()
                                          .clamp(30, 360)
                                          .toDouble(),
                                    ),
                              child: const Text(
                                'Use current tilt for full lock',
                              ),
                            ),
                          ],
                        ),
                        const Text(
                          'Hold the phone straight and set center. Tilt to a comfortable limit and set full lock. In the sim, check both steering directions and bind brake and throttle as separate axes.',
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Displayed Steering Lock Angle',
                          style: TextStyle(
                            color: Color(0xFFD1D5DB),
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final deg in [180, 270, 360, 540, 900, 1080])
                              ChoiceChip(
                                label: Text('$deg°'),
                                selected: _draft.steeringLockDeg == deg,
                                onSelected: (_) => setState(
                                  () => _draft.steeringLockDeg = deg,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _sliderRow(
                          label: 'Sensitivity (Physical Tilt for Full Lock)',
                          hint: 'Lower degrees = sharper steering with smaller wrist turns',
                          valueText: '${_draft.physicalMaxTiltDeg.round()}°',
                          value: _draft.physicalMaxTiltDeg,
                          min: 30,
                          max: 360,
                          divisions: 33,
                          onChanged: (v) =>
                              setState(() => _draft.physicalMaxTiltDeg = v),
                        ),
                        _sliderRow(
                          label: 'Center Deadzone',
                          hint: 'Ignores small hand wobbles near 0° straight',
                          valueText:
                              '${_draft.steeringDeadzonePct.toStringAsFixed(1)}%',
                          value: _draft.steeringDeadzonePct,
                          min: 0,
                          max: 20,
                          divisions: 40,
                          onChanged: (v) =>
                              setState(() => _draft.steeringDeadzonePct = v),
                        ),
                        _sliderRow(
                          label: 'Outer Saturation',
                          hint: 'Reaches 100% lock earlier before max physical tilt',
                          valueText: '${_draft.steeringSaturationPct.round()}%',
                          value: _draft.steeringSaturationPct,
                          min: 50,
                          max: 100,
                          divisions: 50,
                          onChanged: (v) =>
                              setState(() => _draft.steeringSaturationPct = v),
                        ),
                        _sliderRow(
                          label: 'Linearity / Gamma Curve',
                          hint: '1.00 = linear; >1.00 gives finer precision on straights',
                          valueText: _draft.steeringGamma.toStringAsFixed(2),
                          value: _draft.steeringGamma,
                          min: 0.5,
                          max: 2.5,
                          divisions: 40,
                          onChanged: (v) =>
                              setState(() => _draft.steeringGamma = v),
                        ),
                        _sliderRow(
                          label: 'Smoothing / Damping',
                          hint: 'Filters micro-jitter; 0% gives lowest latency',
                          valueText: '${_draft.steeringSmoothingPct.round()}%',
                          value: _draft.steeringSmoothingPct,
                          min: 0,
                          max: 80,
                          divisions: 80,
                          onChanged: (v) =>
                              setState(() => _draft.steeringSmoothingPct = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Invert Steering Axis',
                            style: TextStyle(color: Colors.white, fontSize: 13),
                          ),
                          value: _draft.invertSteering,
                          onChanged: (v) =>
                              setState(() => _draft.invertSteering = v),
                        ),
                      ],
                    ),
                    _sectionCard(
                      title: '4. Pedals, Thumbsticks & Haptics',
                      children: [
                        const Text(
                          'Pedal test ? drag each pedal and watch its output',
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _PedalPreview(
                                settings: _draft,
                                brake: true,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _PedalPreview(
                                settings: _draft,
                                brake: false,
                              ),
                            ),
                          ],
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Relative throttle'),
                          subtitle: const Text(
                            'Start at zero on touch, then drag to add throttle.',
                          ),
                          value: _draft.relativeThrottle,
                          onChanged: (value) =>
                              setState(() => _draft.relativeThrottle = value),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Relative brake'),
                          subtitle: const Text(
                            'Start at zero on touch, then drag to add brake.',
                          ),
                          value: _draft.relativeBrake,
                          onChanged: (value) =>
                              setState(() => _draft.relativeBrake = value),
                        ),
                        _sliderRow(
                          label: 'Maximum brake output',
                          valueText: '${_draft.maxBrakePct}%',
                          value: _draft.maxBrakePct.toDouble(),
                          min: 1,
                          max: 100,
                          divisions: 99,
                          onChanged: (value) => setState(
                            () => _draft.maxBrakePct = value.round(),
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final curve in PedalCurveType.values)
                              ChoiceChip(
                                label: Text('Brake: ${curve.name}'),
                                selected:
                                    (_draft.brakeCurve ?? _draft.pedalCurve) ==
                                    curve,
                                onSelected: (_) =>
                                    setState(() => _draft.brakeCurve = curve),
                              ),
                          ],
                        ),
                        _sliderRow(
                          label: 'Brake start deadzone',
                          valueText:
                              '${(_draft.brakeDeadzonePct ?? _draft.pedalDeadzonePct).toStringAsFixed(1)}%',
                          value:
                              (_draft.brakeDeadzonePct ??
                                      _draft.pedalDeadzonePct)
                                  .clamp(0, 15)
                                  .toDouble(),
                          min: 0,
                          max: 15,
                          divisions: 30,
                          onChanged: (value) =>
                              setState(() => _draft.brakeDeadzonePct = value),
                        ),
                        _sliderRow(
                          label: 'Brake end saturation',
                          valueText:
                              '${(_draft.brakeSaturationPct ?? _draft.pedalSaturationPct).round()}%',
                          value:
                              (_draft.brakeSaturationPct ??
                                      _draft.pedalSaturationPct)
                                  .clamp(70, 100)
                                  .toDouble(),
                          min: 70,
                          max: 100,
                          divisions: 30,
                          onChanged: (value) =>
                              setState(() => _draft.brakeSaturationPct = value),
                        ),
                        _sliderRow(
                          label: 'Analog brake travel',
                          valueText: '${_draft.brakeTravelPct.round()}%',
                          value: _draft.brakeTravelPct,
                          min: 30,
                          max: 100,
                          divisions: 70,
                          onChanged: (v) =>
                              setState(() => _draft.brakeTravelPct = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Reverse Pedal Slide (Pull Down = 0→100%)',
                            style: TextStyle(color: Colors.white, fontSize: 13),
                          ),
                          subtitle: const Text(
                            'Applies to H-BRAKE, CLUTCH, BRAKE, and SPEED sliders',
                            style: TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: 11,
                            ),
                          ),
                          value: _draft.reversePedals,
                          onChanged: (v) =>
                              setState(() => _draft.reversePedals = v),
                        ),
                        _sliderRow(
                          label: 'Pedal Start Deadzone',
                          valueText:
                              '${_draft.pedalDeadzonePct.toStringAsFixed(1)}%',
                          value: _draft.pedalDeadzonePct,
                          min: 0,
                          max: 15,
                          divisions: 30,
                          onChanged: (v) =>
                              setState(() => _draft.pedalDeadzonePct = v),
                        ),
                        _sliderRow(
                          label: 'Pedal End Saturation',
                          valueText: '${_draft.pedalSaturationPct.round()}%',
                          value: _draft.pedalSaturationPct,
                          min: 70,
                          max: 100,
                          divisions: 30,
                          onChanged: (v) =>
                              setState(() => _draft.pedalSaturationPct = v),
                        ),
                        _sliderRow(
                          label: 'Thumbstick Deadzone (Gamepad Mode)',
                          valueText: '${_draft.stickDeadzonePct.round()}%',
                          value: _draft.stickDeadzonePct,
                          min: 0,
                          max: 25,
                          divisions: 25,
                          onChanged: (v) =>
                              setState(() => _draft.stickDeadzonePct = v),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Shared pedal response curve',
                          style: TextStyle(
                            color: Color(0xFFD1D5DB),
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('Linear'),
                              selected:
                                  _draft.pedalCurve == PedalCurveType.linear,
                              onSelected: (_) => setState(
                                () => _draft.pedalCurve = PedalCurveType.linear,
                              ),
                            ),
                            ChoiceChip(
                              label: const Text('Progressive'),
                              selected:
                                  _draft.pedalCurve ==
                                  PedalCurveType.progressive,
                              onSelected: (_) => setState(
                                () => _draft.pedalCurve =
                                    PedalCurveType.progressive,
                              ),
                            ),
                          ],
                        ),
                        const Divider(color: Color(0xFF232532), height: 24),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Haptic Feedback (Master)',
                            style: TextStyle(color: Colors.white, fontSize: 13),
                          ),
                          value: _draft.hapticsEnabled,
                          onChanged: (v) =>
                              setState(() => _draft.hapticsEnabled = v),
                        ),
                        if (_draft.hapticsEnabled)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilterChip(
                                label: const Text('0° Center Tick'),
                                selected: _draft.hapticCenterTick,
                                onSelected: (v) =>
                                    setState(() => _draft.hapticCenterTick = v),
                              ),
                              FilterChip(
                                label: const Text('Gear Shift'),
                                selected: _draft.hapticGear,
                                onSelected: (v) =>
                                    setState(() => _draft.hapticGear = v),
                              ),
                              FilterChip(
                                label: const Text('100% Pedal Limit'),
                                selected: _draft.hapticPedalMax,
                                onSelected: (v) =>
                                    setState(() => _draft.hapticPedalMax = v),
                              ),
                              FilterChip(
                                label: const Text('Button Tap'),
                                selected: _draft.hapticButton,
                                onSelected: (v) =>
                                    setState(() => _draft.hapticButton = v),
                              ),
                            ],
                          ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Keep Screen On (WakeLock)',
                            style: TextStyle(color: Colors.white, fontSize: 13),
                          ),
                          value: _draft.keepScreenOn,
                          onChanged: (v) =>
                              setState(() => _draft.keepScreenOn = v),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PedalPreview extends StatefulWidget {
  final ControllerSettings settings;
  final bool brake;

  const _PedalPreview({required this.settings, required this.brake});

  @override
  State<_PedalPreview> createState() => _PedalPreviewState();
}

class _PedalPreviewState extends State<_PedalPreview> {
  int _value = 0;

  @override
  Widget build(BuildContext context) {
    final brake = widget.brake;
    final settings = widget.settings;
    final label = brake ? 'Brake' : 'Throttle';
    final color = brake ? const Color(0xFFEF4444) : const Color(0xFF10B981);
    return Column(
      children: [
        SpringPedal(
          label: label.toUpperCase(),
          accentColor: color,
          settings: settings,
          brake: brake,
          relative: brake ? settings.relativeBrake : settings.relativeThrottle,
          travelPct: brake ? settings.brakeTravelPct : 100,
          onChanged: (output) => setState(() => _value = output),
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: _value / 100,
          color: color,
          semanticsLabel: label,
        ),
        Text('$label $_value%'),
      ],
    );
  }
}
