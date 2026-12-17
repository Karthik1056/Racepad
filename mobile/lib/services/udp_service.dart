import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../models/input_state.dart';

/// High-frequency UDP packet streamer (60-120 Hz) with 2 Hz ping RTT tracking.
class UdpService extends ChangeNotifier {
  RawDatagramSocket? _socket;
  Timer? _txTimer;
  Timer? _pingTimer;
  Timer? _telemetryTimer;
  int? gear;
  int? rpm;
  int? shiftRpm;
  bool _extendedTelemetry = false;
  bool shiftLight = false;
  DateTime? _lastTelemetry;
  InternetAddress? _targetAddr;
  int _targetPort = 5555;

  bool _streaming = false;
  bool _connected = false;
  int _pingMs = 0;
  String _pcName = '';
  int _pingTicks = 0;
  int _shortcutSequence = 0;
  Uint8List? _shortcutPacket;
  int _shortcutRepeats = 0;
  String Function()? _layoutJsonProvider;
  ControllerMode Function()? _modeProvider;
  DateTime _lastPong = DateTime.fromMillisecondsSinceEpoch(0);

  bool get streaming => _streaming;
  bool get connected => _streaming && _connected;
  int get pingMs => _pingMs;
  String get pcName => _pcName;

  /// Broadcasts a 4-byte LAN discovery probe and returns the responding PC IP.
  static Future<String?> discoverPc({
    int port = 5555,
    Duration timeout = const Duration(milliseconds: 900),
  }) async {
    RawDatagramSocket? sock;
    try {
      sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      sock.broadcastEnabled = true;
      final completer = Completer<String?>();
      final sub = sock.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = sock?.receive();
        if (dg == null) return;
        if (PacketEncoder.decodeDiscoverReplyPort(dg.data) != null &&
            !completer.isCompleted) {
          completer.complete(dg.address.address);
        }
      });

      final probe = PacketEncoder.encodeDiscover();
      sock.send(probe, InternetAddress('255.255.255.255'), port);
      Future.delayed(const Duration(milliseconds: 220), () {
        try {
          sock?.send(probe, InternetAddress('255.255.255.255'), port);
        } catch (_) {}
      });

      final result = await completer.future.timeout(
        timeout,
        onTimeout: () => null,
      );
      await sub.cancel();
      return result;
    } catch (_) {
      return null;
    } finally {
      sock?.close();
    }
  }

  Future<void> start({
    required String ip,
    required int port,
    required int pollingRateHz,
    required InputState inputState,
    String Function()? layoutJsonProvider,
    ControllerMode Function()? modeProvider,
  }) async {
    await stop();
    final parsed = InternetAddress.tryParse(ip.trim());
    if (parsed == null) {
      throw FormatException('Invalid PC IP address: $ip');
    }

    _targetAddr = parsed;
    _targetPort = port;
    _layoutJsonProvider = layoutJsonProvider;
    _modeProvider = modeProvider;
    _pingTicks = 0;
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    _socket!.listen(_onSocketEvent);

    _streaming = true;
    _connected = false;
    _pingMs = 0;
    notifyListeners();

    final intervalUs = (1000000 / pollingRateHz.clamp(30, 120)).round();
    _txTimer = Timer.periodic(Duration(microseconds: intervalUs), (_) {
      final sock = _socket;
      final addr = _targetAddr;
      if (sock == null || addr == null) return;
      inputState.seq = (inputState.seq + 1) & 0xFFFFFFFF;
      sock.send(PacketEncoder.encodeFrame(inputState), addr, _targetPort);
      final shortcuts = _shortcutPacket;
      if (shortcuts != null && _shortcutRepeats > 0) {
        sock.send(shortcuts, addr, _targetPort);
        _shortcutRepeats--;
      }
    });

    _telemetryTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      _socket?.send(const [82, 84, 43], _targetAddr!, _targetPort);
      if (!_extendedTelemetry) {
        _socket?.send(const [82, 84, 63], _targetAddr!, _targetPort);
      }
      if (_lastTelemetry != null &&
          DateTime.now().difference(_lastTelemetry!).inMilliseconds > 600) {
        _lastTelemetry = null;
        _extendedTelemetry = false;
        final hadGear = gear != null;
        gear = null;
        rpm = null;
        shiftRpm = null;
        shiftLight = false;
        if (hadGear) notifyListeners();
      }
    });
    _sendPing();
    _sendLayoutIfAvailable();
    _pingTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _sendPing();
      _pingTicks++;
      if (_pingTicks % 4 == 0) {
        _sendLayoutIfAvailable();
      }
      final ageMs = DateTime.now().difference(_lastPong).inMilliseconds;
      final nowConnected = ageMs < 1600;
      if (nowConnected != _connected) {
        _connected = nowConnected;
        notifyListeners();
      }
    });
  }

  void sendShortcuts(InputState state) {
    final sock = _socket;
    final addr = _targetAddr;
    if (sock != null && addr != null) {
      _shortcutSequence = (_shortcutSequence + 1) & 0xFFFFFFFF;
      final packet = PacketEncoder.encodeShortcuts(state, _shortcutSequence);
      _shortcutPacket = packet;
      _shortcutRepeats = 4;
      sock.send(packet, addr, _targetPort);
    }
  }

  void sendLayoutJson(ControllerMode mode, String jsonBody) {
    final sock = _socket;
    final addr = _targetAddr;
    if (sock == null || addr == null) return;
    sock.send(PacketEncoder.encodeLayout(mode, jsonBody), addr, _targetPort);
  }

  void _sendLayoutIfAvailable() {
    final jsonFn = _layoutJsonProvider;
    final modeFn = _modeProvider;
    if (jsonFn == null || modeFn == null) return;
    sendLayoutJson(modeFn(), jsonFn());
  }

  void _sendPing() {
    final sock = _socket;
    final addr = _targetAddr;
    if (sock == null || addr == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch & 0xFFFFFFFF;
    try {
      sock.send(PacketEncoder.encodePing(nowMs), addr, _targetPort);
    } catch (_) {}
  }

  void _onSocketEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    while (true) {
      final datagram = _socket?.receive();
      if (datagram == null) break;
      final data = datagram.data;
      if (datagram.address != _targetAddr || datagram.port != _targetPort)
        continue;
      if ((data.length == 4 || data.length == 8) &&
          data[0] == 82 &&
          data[1] == 84) {
        if (data.length == 4 && _extendedTelemetry) continue;
        _extendedTelemetry = data.length == 8;
        final nextGear = data[2] <= 16 ? data[2] - 1 : null;
        final nextLight = nextGear != null && data[3] == 1;
        final nextRpm = _extendedTelemetry && nextGear != null
            ? data[4] | (data[5] << 8)
            : null;
        final nextShiftRpm = _extendedTelemetry && nextGear != null
            ? data[6] | (data[7] << 8)
            : null;
        _lastTelemetry = DateTime.now();
        if (gear != nextGear ||
            shiftLight != nextLight ||
            rpm != nextRpm ||
            shiftRpm != nextShiftRpm) {
          rpm = nextRpm;
          shiftRpm = nextShiftRpm;
          gear = nextGear;
          shiftLight = nextLight;
          notifyListeners();
        }
        continue;
      }
      final reply = PacketEncoder.decodePingReply(data);
      if (reply == null) continue;

      final nowMs = DateTime.now().millisecondsSinceEpoch & 0xFFFFFFFF;
      final rtt = (nowMs - reply.millis) & 0xFFFFFFFF;
      if (rtt < 5000) {
        _pingMs = rtt;
        if (reply.pcName.isNotEmpty) _pcName = reply.pcName;
        _lastPong = DateTime.now();
        _connected = true;
        notifyListeners();
      }
    }
  }

  Future<void> stop() async {
    _txTimer?.cancel();
    _txTimer = null;
    _shortcutPacket = null;
    _shortcutRepeats = 0;
    _telemetryTimer?.cancel();
    gear = null;
    rpm = null;
    shiftRpm = null;
    _extendedTelemetry = false;
    shiftLight = false;
    _pingTimer?.cancel();
    _pingTimer = null;
    _socket?.close();
    _socket = null;
    _streaming = false;
    _connected = false;
    _pingMs = 0;
    _pcName = '';
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
