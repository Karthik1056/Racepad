import 'package:flutter/material.dart';

import '../models/controller_settings.dart';
import '../models/input_state.dart';
import '../models/layout_config.dart';
import '../services/udp_service.dart';
import '../utils/racepad_motion.dart';
import '../utils/tuning_math.dart';
import '../widgets/spring_pedal.dart';
import 'qr_scanner_screen.dart';

enum _SettingsSection { connection, layout, steering, pedals }

/// Landscape-first OLED Settings sheet with category rail and instant section switching.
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
  static const _bg = Color(0xFF050508);
  static const _barBg = Color(0xFF090A10);
  static const _cardBg = Color(0xFF0D0E15);
  static const _wellBg = Color(0xFF07080C);
  static const _border = Color(0xFF222533);
  static const _accent = Color(0xFFA78BFA);
  static const _accentSoft = Color(0xFF1A162D);
  static const _fg = Color(0xFFF3F4F6);
  static const _muted = Color(0xFF94A3B8);

  late ControllerSettings _draft;
  late final TextEditingController _ipCtrl;
  late final TextEditingController _portCtrl;
  _SettingsSection _section = _SettingsSection.connection;
  bool _discovering = false;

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
      _showToast('Found PC Companion at $foundIp');
    } else {
      _showToast('No PC found via broadcast. Check Wi-Fi or scan QR.');
    }
  }

  void _showToast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF141622),
          content: Text(message, style: const TextStyle(color: _fg)),
        ),
      );
  }

  Future<void> _promptSavePreset() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _SavePresetDialog(
        decoration: _inputDecoration(
          label: 'Preset name',
          hint: 'e.g. ACC Ferrari 296 GT3',
        ),
      ),
    );
    if (name != null && mounted) {
      widget.onSaveLayoutPreset(name, _draft, false);
      setState(() {});
      _showToast('Saved layout "${name.isEmpty ? 'Custom' : name}"');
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

  InputDecoration _inputDecoration({required String label, String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF64748B)),
      labelStyle: const TextStyle(color: _muted, fontSize: 13),
      floatingLabelStyle: const TextStyle(color: _accent),
      filled: true,
      fillColor: _wellBg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _accent, width: 1.5),
      ),
    );
  }

  Widget _groupCard({
    required String title,
    String? subtitle,
    required List<Widget> children,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: _fg,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.1,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(subtitle, style: const TextStyle(color: _muted, fontSize: 12)),
          ],
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _pillChoice({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
    Color selectedColor = _accent,
  }) {
    final duration = RacepadMotion.pickDuration(
      context,
      const Duration(milliseconds: 160),
      const Duration(milliseconds: 80),
    );
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: AnimatedContainer(
        duration: duration,
        curve: RacepadMotion.easeOut,
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? _accentSoft : _wellBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? selectedColor : _border,
            width: selected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: selected ? selectedColor : _muted),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? _fg : const Color(0xFFCBD5E1),
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _switchRow({
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    IconData? icon,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => onChanged(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 19, color: value ? _accent : _muted),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _fg,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(color: _muted, fontSize: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Switch(
                value: value,
                activeThumbColor: const Color(0xFF0E091A),
                activeTrackColor: _accent,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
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
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: _fg,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _wellBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _border),
                ),
                child: Text(
                  valueText,
                  style: const TextStyle(
                    color: _fg,
                    fontSize: 12,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint, style: const TextStyle(color: _muted, fontSize: 11.5)),
          ],
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: _accent,
              inactiveTrackColor: const Color(0xFF232636),
              thumbColor: const Color(0xFFC4B5FD),
              overlayColor: const Color(0x24A78BFA),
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
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Text(label, style: const TextStyle(color: _muted, fontSize: 11.5)),
      const SizedBox(height: 4),
      Text(
        value,
        style: const TextStyle(
          color: _fg,
          fontWeight: FontWeight.w700,
          fontSize: 24,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );

  Widget _buildConnectionPane() {
    return ListView(
      key: const ValueKey(_SettingsSection.connection),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        _groupCard(
          title: 'PC Companion link',
          subtitle:
              'Pair over the same Wi-Fi network or Android USB tethering.',
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _ipCtrl,
                    style: const TextStyle(
                      color: _fg,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                    decoration: _inputDecoration(
                      label: 'PC IP address',
                      hint: '192.168.1.100',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _portCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      color: _fg,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                    decoration: _inputDecoration(label: 'UDP port'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF10B981),
                    side: const BorderSide(color: Color(0xFF10B981)),
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: _discovering ? null : _autoFindPc,
                  icon: _discovering
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF10B981),
                          ),
                        )
                      : const Icon(Icons.wifi_find, size: 18),
                  label: Text(_discovering ? 'Finding PC...' : 'Auto-Find PC'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _accent,
                    side: const BorderSide(color: _accent),
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: _scanQr,
                  icon: const Icon(Icons.qr_code_scanner, size: 18),
                  label: const Text('Scan QR'),
                ),
              ],
            ),
          ],
        ),
        _groupCard(
          title: 'Controller mode & stream rate',
          children: [
            const Text(
              'Controller layout',
              style: TextStyle(
                color: _muted,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final mode in ControllerMode.values)
                  _pillChoice(
                    label: mode == ControllerMode.racepad
                        ? 'Racepad · Wheel + pedals'
                        : 'Gamepad · Dual sticks',
                    icon: mode == ControllerMode.racepad
                        ? Icons.sports_motorsports_outlined
                        : Icons.sports_esports_outlined,
                    selected: _draft.activeLayout == mode,
                    onTap: () => setState(() => _draft.activeLayout = mode),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'UDP polling rate',
              style: TextStyle(
                color: _muted,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final hz in [60, 90, 120])
                  _pillChoice(
                    label: '$hz Hz',
                    selected: _draft.pollingRateHz == hz,
                    onTap: () => setState(() => _draft.pollingRateHz = hz),
                  ),
              ],
            ),
            const Divider(color: _border, height: 24),
            _switchRow(
              icon: Icons.palette_outlined,
              title: 'Purple accent lighting',
              subtitle:
                  'Adds cockpit trim lighting outside the flat OLED layout.',
              value: _draft.v2Appearance,
              onChanged: (value) => setState(() => _draft.v2Appearance = value),
            ),
            _switchRow(
              icon: Icons.my_location_outlined,
              title: 'Auto-recenter on connect',
              subtitle:
                  'Zeroes steering angle automatically when streaming starts.',
              value: _draft.autoRecenterOnConnect,
              onChanged: (v) =>
                  setState(() => _draft.autoRecenterOnConnect = v),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLayoutPane() {
    final activePreset = widget.layout.activePreset(_draft.activeLayout);
    final modePresets = widget.layout.savedPresets
        .where((p) => p.mode == _draft.activeLayout)
        .toList();

    return ListView(
      key: const ValueKey(_SettingsSection.layout),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        _groupCard(
          title: 'On-screen controls',
          subtitle: 'Drag controls anywhere, resize 0.6x–1.6x, rename buttons, or add custom inputs.',
          children: [
            if (_draft.activeLayout == ControllerMode.racepad &&
                widget.layout.racepad['gear_shifters']?.visible != false) ...[
              _switchRow(
                icon: Icons.compare_arrows_outlined,
                title: 'Combine gear shifters',
                subtitle: 'Move upshift and downshift together as one capsule.',
                value: widget.layout.shiftersJoined,
                onChanged: (joined) {
                  widget.onSetShiftersJoined(joined);
                  setState(() {});
                },
              ),
              const Divider(color: _border, height: 20),
            ],
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: const Color(0xFF0E091A),
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: () {
                    _commitAndClose();
                    widget.onEnterEditLayout();
                  },
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Open Layout Editor'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF10B981),
                    side: const BorderSide(color: Color(0xFF10B981)),
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: _promptSavePreset,
                  icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                  label: const Text('Save as New'),
                ),
                if (activePreset != null)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _fg,
                      side: const BorderSide(color: _border),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () {
                      widget.onSaveLayoutPreset(
                        activePreset.name,
                        _draft,
                        true,
                      );
                      _showToast('Updated "${activePreset.name}"');
                    },
                    child: Text('Update ${activePreset.name}'),
                  ),
                if (_draft.activeLayout == ControllerMode.racepad &&
                    !modePresets.any((p) => p.id == LayoutConfig.accPresetId))
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFC4B5FD),
                      side: const BorderSide(color: Color(0xFF4C3F72)),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () {
                      widget.onInstallAccPreset();
                      _commitAndClose();
                    },
                    icon: const Icon(
                      Icons.sports_motorsports_outlined,
                      size: 17,
                    ),
                    label: const Text('Use Assetto Corsa Competizione layout'),
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEF4444),
                    side: const BorderSide(color: Color(0x88EF4444)),
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: () {
                    widget.onResetLayout(_draft.activeLayout);
                    setState(() {});
                    _showToast('Layout reset to default');
                  },
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: const Text('Reset to Default'),
                ),
              ],
            ),
            AnimatedSize(
              duration: RacepadMotion.pickDuration(
                context,
                RacepadMotion.stateDuration,
              ),
              curve: RacepadMotion.easeOut,
              child: activePreset?.id == LayoutConfig.accPresetId
                  ? Container(
                      margin: const EdgeInsets.only(top: 14),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _wellBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF342C54)),
                      ),
                      child: const Text(
                        'For ACC, select the vJoy backend with 32 buttons. Bind steering to X, throttle to Y, brake to Z, clutch to Rx, and each wheel button to its action.',
                        style: TextStyle(
                          color: Color(0xFFC4B5FD),
                          fontSize: 12,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
        _groupCard(
          title: 'Saved layouts',
          subtitle: modePresets.isEmpty
              ? 'Save your custom positions and tuning to switch between sims in one tap.'
              : 'Tap a preset to load its layout and steering/pedal tuning.',
          children: [
            if (modePresets.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _wellBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: const Text(
                  'No saved presets for this mode yet.',
                  style: TextStyle(color: _muted, fontSize: 12.5),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in modePresets)
                    InputChip(
                      label: Text(p.name),
                      selected: p.id == activePreset?.id,
                      selectedColor: _accentSoft,
                      side: BorderSide(
                        color: p.id == activePreset?.id ? _accent : _border,
                      ),
                      avatar: const Icon(
                        Icons.dashboard_customize,
                        size: 16,
                        color: _accent,
                      ),
                      onSelected: (_) {
                        _draft = _draft.withTuning(p.tuning);
                        widget.onLoadLayoutPreset(p.id);
                        setState(() {});
                        _showToast('Loaded layout "${p.name}"');
                      },
                      onDeleted: () {
                        widget.onDeleteLayoutPreset(p.id);
                        setState(() {});
                      },
                    ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildSteeringPane() {
    final steeringPreview = TuningMath.processSteering(
      rawDeg: widget.rawDeg,
      prevNorm: 0,
      settings: _draft,
      smooth: false,
    );

    return ListView(
      key: const ValueKey(_SettingsSection.steering),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        _groupCard(
          title: 'Live steering calibration',
          subtitle: 'Hold phone straight and tap Set center, then tilt to your preferred lock limit.',
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: _wellBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _steeringReading(
                      'Phone angle',
                      '${widget.rawDeg.round()}°',
                    ),
                  ),
                  Container(width: 1, height: 38, color: _border),
                  Expanded(
                    child: _steeringReading(
                      'Steering output',
                      '${(steeringPreview.norm * 100).round()}%',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _accent,
                    side: const BorderSide(color: _accent),
                    minimumSize: const Size(0, 42),
                  ),
                  onPressed: widget.onRecenter,
                  icon: const Icon(Icons.my_location, size: 17),
                  label: const Text('Set center'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _fg,
                    side: const BorderSide(color: _border),
                    minimumSize: const Size(0, 42),
                  ),
                  onPressed: widget.rawDeg.abs() < 30
                      ? null
                      : () => setState(
                          () => _draft.physicalMaxTiltDeg = widget.rawDeg
                              .abs()
                              .clamp(30, 360)
                              .toDouble(),
                        ),
                  icon: const Icon(Icons.screen_rotation_alt, size: 17),
                  label: const Text('Use current tilt for full lock'),
                ),
              ],
            ),
          ],
        ),
        _groupCard(
          title: 'Quick driving presets & wheel lock',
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
                    backgroundColor: _wellBg,
                    side: const BorderSide(color: _border),
                    label: Text(
                      entry.value,
                      style: const TextStyle(color: _fg, fontSize: 12),
                    ),
                    onPressed: () =>
                        setState(() => _draft.applyPreset(entry.key)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Displayed steering lock angle',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final deg in [180, 270, 360, 540, 900, 1080])
                  _pillChoice(
                    label: '$deg°',
                    selected: _draft.steeringLockDeg == deg,
                    onTap: () => setState(() => _draft.steeringLockDeg = deg),
                  ),
              ],
            ),
          ],
        ),
        _groupCard(
          title: 'Curve, deadzone & damping',
          children: [
            _sliderRow(
              label: 'Sensitivity (Physical Tilt for Full Lock)',
              hint: 'Lower degrees = sharper steering with smaller wrist turns',
              valueText: '${_draft.physicalMaxTiltDeg.round()}°',
              value: _draft.physicalMaxTiltDeg,
              min: 30,
              max: 360,
              divisions: 33,
              onChanged: (v) => setState(() => _draft.physicalMaxTiltDeg = v),
            ),
            _sliderRow(
              label: 'Center Deadzone',
              hint: 'Ignores small hand wobbles near 0° straight',
              valueText: '${_draft.steeringDeadzonePct.toStringAsFixed(1)}%',
              value: _draft.steeringDeadzonePct,
              min: 0,
              max: 20,
              divisions: 40,
              onChanged: (v) => setState(() => _draft.steeringDeadzonePct = v),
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
              onChanged: (v) => setState(() => _draft.steeringGamma = v),
            ),
            _sliderRow(
              label: 'Smoothing / Damping',
              hint: 'Filters micro-jitter; 0% gives lowest latency',
              valueText: '${_draft.steeringSmoothingPct.round()}%',
              value: _draft.steeringSmoothingPct,
              min: 0,
              max: 80,
              divisions: 80,
              onChanged: (v) => setState(() => _draft.steeringSmoothingPct = v),
            ),
            const Divider(color: _border, height: 18),
            _switchRow(
              icon: Icons.swap_horiz,
              title: 'Invert steering axis',
              value: _draft.invertSteering,
              onChanged: (v) => setState(() => _draft.invertSteering = v),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPedalsPane() {
    return ListView(
      key: const ValueKey(_SettingsSection.pedals),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        _groupCard(
          title: 'Live pedal test deck',
          subtitle:
              'Drag each pedal below to verify curve, deadzone, and travel.',
          children: [
            Row(
              children: [
                Expanded(child: _PedalPreview(settings: _draft, brake: true)),
                const SizedBox(width: 12),
                Expanded(child: _PedalPreview(settings: _draft, brake: false)),
              ],
            ),
          ],
        ),
        _groupCard(
          title: 'Brake pedal response',
          children: [
            _switchRow(
              icon: Icons.touch_app_outlined,
              title: 'Relative brake',
              subtitle:
                  'Start at zero on touch, then drag to add brake pressure.',
              value: _draft.relativeBrake,
              onChanged: (value) =>
                  setState(() => _draft.relativeBrake = value),
            ),
            const SizedBox(height: 8),
            const Text(
              'Brake curve',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final curve in PedalCurveType.values)
                  _pillChoice(
                    label: curve == PedalCurveType.linear
                        ? 'Linear'
                        : 'Progressive',
                    selected: (_draft.brakeCurve ?? _draft.pedalCurve) == curve,
                    onTap: () => setState(() => _draft.brakeCurve = curve),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _sliderRow(
              label: 'Maximum brake output',
              valueText: '${_draft.maxBrakePct}%',
              value: _draft.maxBrakePct.toDouble(),
              min: 1,
              max: 100,
              divisions: 99,
              onChanged: (value) =>
                  setState(() => _draft.maxBrakePct = value.round()),
            ),
            _sliderRow(
              label: 'Brake start deadzone',
              valueText:
                  '${(_draft.brakeDeadzonePct ?? _draft.pedalDeadzonePct).toStringAsFixed(1)}%',
              value: (_draft.brakeDeadzonePct ?? _draft.pedalDeadzonePct)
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
              value: (_draft.brakeSaturationPct ?? _draft.pedalSaturationPct)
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
              onChanged: (v) => setState(() => _draft.brakeTravelPct = v),
            ),
          ],
        ),
        _groupCard(
          title: 'Throttle, clutch & thumbsticks',
          children: [
            _switchRow(
              icon: Icons.speed,
              title: 'Relative throttle',
              subtitle: 'Start at zero on touch, then drag to add throttle.',
              value: _draft.relativeThrottle,
              onChanged: (value) =>
                  setState(() => _draft.relativeThrottle = value),
            ),
            _switchRow(
              icon: Icons.swap_vert,
              title: 'Reverse pedal slide',
              subtitle:
                  'Pull down (top → bottom) for 0 → 100% across all pedals.',
              value: _draft.reversePedals,
              onChanged: (v) => setState(() => _draft.reversePedals = v),
            ),
            const SizedBox(height: 8),
            const Text(
              'Shared pedal response curve',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _pillChoice(
                  label: 'Linear',
                  selected: _draft.pedalCurve == PedalCurveType.linear,
                  onTap: () =>
                      setState(() => _draft.pedalCurve = PedalCurveType.linear),
                ),
                _pillChoice(
                  label: 'Progressive',
                  selected: _draft.pedalCurve == PedalCurveType.progressive,
                  onTap: () => setState(
                    () => _draft.pedalCurve = PedalCurveType.progressive,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _sliderRow(
              label: 'Pedal start deadzone',
              valueText: '${_draft.pedalDeadzonePct.toStringAsFixed(1)}%',
              value: _draft.pedalDeadzonePct,
              min: 0,
              max: 15,
              divisions: 30,
              onChanged: (v) => setState(() => _draft.pedalDeadzonePct = v),
            ),
            _sliderRow(
              label: 'Pedal end saturation',
              valueText: '${_draft.pedalSaturationPct.round()}%',
              value: _draft.pedalSaturationPct,
              min: 70,
              max: 100,
              divisions: 30,
              onChanged: (v) => setState(() => _draft.pedalSaturationPct = v),
            ),
            _sliderRow(
              label: 'Thumbstick deadzone (Gamepad)',
              valueText: '${_draft.stickDeadzonePct.round()}%',
              value: _draft.stickDeadzonePct,
              min: 0,
              max: 25,
              divisions: 25,
              onChanged: (v) => setState(() => _draft.stickDeadzonePct = v),
            ),
          ],
        ),
        _groupCard(
          title: 'Haptics & screen',
          children: [
            _switchRow(
              icon: Icons.vibration,
              title: 'Haptic feedback',
              subtitle:
                  'Tactile vibrations for shifts, steering center, and limits.',
              value: _draft.hapticsEnabled,
              onChanged: (v) => setState(() => _draft.hapticsEnabled = v),
            ),
            AnimatedSize(
              duration: RacepadMotion.pickDuration(
                context,
                RacepadMotion.stateDuration,
              ),
              curve: RacepadMotion.easeOut,
              alignment: Alignment.topLeft,
              child: _draft.hapticsEnabled
                  ? Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilterChip(
                            label: const Text('0° Center Tick'),
                            selected: _draft.hapticCenterTick,
                            selectedColor: _accentSoft,
                            onSelected: (v) =>
                                setState(() => _draft.hapticCenterTick = v),
                          ),
                          FilterChip(
                            label: const Text('Gear Shift'),
                            selected: _draft.hapticGear,
                            selectedColor: _accentSoft,
                            onSelected: (v) =>
                                setState(() => _draft.hapticGear = v),
                          ),
                          FilterChip(
                            label: const Text('100% Pedal Limit'),
                            selected: _draft.hapticPedalMax,
                            selectedColor: _accentSoft,
                            onSelected: (v) =>
                                setState(() => _draft.hapticPedalMax = v),
                          ),
                          FilterChip(
                            label: const Text('Button Tap'),
                            selected: _draft.hapticButton,
                            selectedColor: _accentSoft,
                            onSelected: (v) =>
                                setState(() => _draft.hapticButton = v),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            const Divider(color: _border, height: 14),
            _switchRow(
              icon: Icons.brightness_high_outlined,
              title: 'Keep screen on',
              subtitle: 'Prevents display sleep while driving.',
              value: _draft.keepScreenOn,
              onChanged: (v) => setState(() => _draft.keepScreenOn = v),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActivePane() {
    final reduce = RacepadMotion.reduceMotion(context);
    final child = switch (_section) {
      _SettingsSection.connection => _buildConnectionPane(),
      _SettingsSection.layout => _buildLayoutPane(),
      _SettingsSection.steering => _buildSteeringPane(),
      _SettingsSection.pedals => _buildPedalsPane(),
    };

    return AnimatedSwitcher(
      duration: RacepadMotion.pickDuration(
        context,
        const Duration(milliseconds: 165),
        const Duration(milliseconds: 80),
      ),
      switchInCurve: RacepadMotion.easeOut,
      switchOutCurve: RacepadMotion.easeOut,
      transitionBuilder: (pane, anim) {
        if (reduce) return FadeTransition(opacity: anim, child: pane);
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.0, 0.02),
              end: Offset.zero,
            ).animate(anim),
            child: pane,
          ),
        );
      },
      child: Align(
        key: ValueKey(_section),
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: child,
        ),
      ),
    );
  }

  static const _navItems = <(_SettingsSection, String, IconData)>[
    (_SettingsSection.connection, 'Connection', Icons.wifi_tethering),
    (_SettingsSection.layout, 'Layout', Icons.dashboard_customize_outlined),
    (_SettingsSection.steering, 'Steering', Icons.explore_outlined),
    (_SettingsSection.pedals, 'Pedals & Feel', Icons.tune),
  ];

  Widget _buildRail() {
    final duration = RacepadMotion.pickDuration(
      context,
      const Duration(milliseconds: 160),
      const Duration(milliseconds: 80),
    );
    final ip = _ipCtrl.text.trim();
    final port = _portCtrl.text.trim();
    return Container(
      width: 190,
      decoration: const BoxDecoration(
        color: _barBg,
        border: Border(right: BorderSide(color: _border)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              children: [
                for (final (section, label, icon) in _navItems)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => _section = section),
                      child: AnimatedContainer(
                        duration: duration,
                        curve: RacepadMotion.easeOut,
                        constraints: const BoxConstraints(minHeight: 46),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _section == section
                              ? _accentSoft
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _section == section
                                ? const Color(0xFF4C3F72)
                                : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              icon,
                              size: 18,
                              color: _section == section ? _accent : _muted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: _section == section
                                      ? _fg
                                      : const Color(0xFFCBD5E1),
                                  fontSize: 13,
                                  fontWeight: _section == section
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _wellBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ip.isEmpty ? 'No PC IP' : '$ip:$port',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _fg,
                    fontSize: 11,
                    fontFamily: 'monospace',
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_draft.pollingRateHz} Hz · ${_draft.steeringLockDeg}° lock',
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 10.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopTabs() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: _barBg,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (section, label, icon) in _navItems)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _pillChoice(
                  label: label,
                  icon: icon,
                  selected: _section == section,
                  onTap: () => setState(() => _section = section),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modeLabel = _draft.activeLayout == ControllerMode.racepad
        ? 'RACEPAD'
        : 'GAMEPAD';

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              decoration: const BoxDecoration(
                color: _barBg,
                border: Border(bottom: BorderSide(color: _border)),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close settings',
                    icon: const Icon(Icons.arrow_back, color: _fg),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Row(
                      children: [
                        const Flexible(
                          child: Text(
                            'Settings',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _fg,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _accentSoft,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0xFF4C3F72)),
                          ),
                          child: Text(
                            modeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFC4B5FD),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _commitAndClose,
                    style: FilledButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: const Color(0xFF0E091A),
                      minimumSize: const Size(0, 42),
                    ),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Save'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 560;
                  if (wide) {
                    return Row(
                      children: [
                        _buildRail(),
                        Expanded(child: _buildActivePane()),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      _buildTopTabs(),
                      Expanded(child: _buildActivePane()),
                    ],
                  );
                },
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
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF07080C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF222533)),
      ),
      child: Column(
        children: [
          SpringPedal(
            width: 84,
            height: 148,
            label: label.toUpperCase(),
            accentColor: color,
            settings: settings,
            brake: brake,
            relative: brake
                ? settings.relativeBrake
                : settings.relativeThrottle,
            travelPct: brake ? settings.brakeTravelPct : 100,
            onChanged: (output) => setState(() => _value = output),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 5,
              value: _value / 100,
              backgroundColor: const Color(0xFF181B26),
              color: color,
              semanticsLabel: label,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$label $_value%',
            style: const TextStyle(
              color: Color(0xFFD1D5DB),
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _SavePresetDialog extends StatefulWidget {
  final InputDecoration decoration;

  const _SavePresetDialog({required this.decoration});

  @override
  State<_SavePresetDialog> createState() => _SavePresetDialogState();
}

class _SavePresetDialogState extends State<_SavePresetDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0D0E15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF222533)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Save layout preset',
                style: TextStyle(
                  color: Color(0xFFF3F4F6),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _ctrl,
                autofocus: true,
                style: const TextStyle(color: Color(0xFFF3F4F6)),
                decoration: widget.decoration,
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFA78BFA),
                      foregroundColor: const Color(0xFF0E091A),
                    ),
                    onPressed: () =>
                        Navigator.of(context).pop(_ctrl.text.trim()),
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
