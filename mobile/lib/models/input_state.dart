import 'dart:convert';
import 'dart:typed_data';

/// Bitmask indices shared with the PC companion.
class BtnBit {
  static const int gearDown = 0;
  static const int gearUp = 1;
  static const int dpadUp = 2;
  static const int dpadDown = 3;
  static const int dpadLeft = 4;
  static const int dpadRight = 5;
  static const int a = 6;
  static const int b = 7;
  static const int x = 8;
  static const int y = 9;
  static const int lights = 10;
  static const int horn = 11;
  static const int cam = 12;
  static const int lb = 13;
  static const int rb = 14;
  static const int start = 15;
  static const int back = 16;
  static const int l3 = 17;
  static const int r3 = 18;
  static const int firstExtra = 19;
  static const int count = 32;
}

enum ControllerMode { racepad, gamepad }

/// Holds live multi-touch and sensor controller values serialized at 60-120 Hz.
class InputState {
  ControllerMode mode = ControllerMode.racepad;
  int seq = 0;

  // Signed 16-bit axes [-32767..32767]
  int axis0 = 0; // Steering in Racepad, LX in Gamepad
  int axis1 = 0; // LY in Gamepad
  int axis2 = 0; // RX in Gamepad
  int axis3 = 0; // RY in Gamepad

  // Analog pedals / triggers [0..100]
  int hBrake = 0; // p0 (or LT in Gamepad)
  int clutch = 0; // p1
  int brake = 0; // p2 (or RT in Gamepad)
  int speed = 0; // p3

  int buttonsMask = 0;
  int shortcutMaskLow = 0;
  int shortcutMaskHigh = 0;

  void setButton(int bit, bool pressed) {
    if (pressed) {
      buttonsMask |= (1 << bit);
    } else {
      buttonsMask &= ~(1 << bit);
    }
  }

  bool isPressed(int bit) => ((buttonsMask >> bit) & 1) == 1;

  void setShortcut(int slot, bool pressed) {
    if (slot < 0 || slot >= 64) return;
    final bit = 1 << (slot % 32);
    if (slot < 32) {
      shortcutMaskLow = pressed
          ? shortcutMaskLow | bit
          : shortcutMaskLow & ~bit;
    } else {
      shortcutMaskHigh = pressed
          ? shortcutMaskHigh | bit
          : shortcutMaskHigh & ~bit;
    }
  }

  void releaseButtons() {
    buttonsMask = 0;
    shortcutMaskLow = 0;
    shortcutMaskHigh = 0;
  }

  void resetInputs() {
    axis0 = 0;
    axis1 = 0;
    axis2 = 0;
    axis3 = 0;
    hBrake = 0;
    clutch = 0;
    brake = 0;
    speed = 0;
    releaseButtons();
  }
}

/// Encodes input, optional shortcut state, and connection messages.
class PacketEncoder {
  static const int packetMagic = 0x5250;
  static const int pingMagic = 0x5251;
  static const int discoverMagic = 0x5252;
  static const int layoutMagic = 0x5253;
  static const int shortcutMagic = 0x5254;
  static const int protocolVersion = 1;
  static const int packetSize = 24;

  static Uint8List encodeFrame(InputState state) {
    final data = ByteData(packetSize);
    data.setUint16(0, packetMagic, Endian.little);
    data.setUint8(2, protocolVersion);
    data.setUint8(3, state.mode == ControllerMode.gamepad ? 1 : 0);
    data.setUint32(4, state.seq & 0xFFFFFFFF, Endian.little);
    data.setInt16(8, state.axis0.clamp(-32767, 32767), Endian.little);
    data.setInt16(10, state.axis1.clamp(-32767, 32767), Endian.little);
    data.setInt16(12, state.axis2.clamp(-32767, 32767), Endian.little);
    data.setInt16(14, state.axis3.clamp(-32767, 32767), Endian.little);
    data.setUint8(16, state.hBrake.clamp(0, 100));
    data.setUint8(17, state.clutch.clamp(0, 100));
    data.setUint8(18, state.brake.clamp(0, 100));
    data.setUint8(19, state.speed.clamp(0, 100));
    data.setUint32(20, state.buttonsMask & 0xFFFFFFFF, Endian.little);
    return data.buffer.asUint8List();
  }

  /// Sent beside a normal frame so older companions still receive driving input.
  static Uint8List encodeShortcuts(InputState state, int sequence) {
    final data = ByteData(16);
    data.setUint16(0, shortcutMagic, Endian.little);
    data.setUint8(2, protocolVersion);
    data.setUint32(4, sequence & 0xFFFFFFFF, Endian.little);
    data.setUint32(8, state.shortcutMaskLow & 0xFFFFFFFF, Endian.little);
    data.setUint32(12, state.shortcutMaskHigh & 0xFFFFFFFF, Endian.little);
    return data.buffer.asUint8List();
  }

  static Uint8List encodePing(int clientMillis) {
    final data = ByteData(8);
    data.setUint16(0, pingMagic, Endian.little);
    data.setUint32(2, clientMillis & 0xFFFFFFFF, Endian.little);
    data.setUint16(6, 0, Endian.little);
    return data.buffer.asUint8List();
  }

  static ({int millis, String pcName})? decodePingReply(Uint8List bytes) {
    if (bytes.length < 8) return null;
    final data = ByteData.sublistView(bytes);
    if (data.getUint16(0, Endian.little) != pingMagic) return null;
    final ms = data.getUint32(2, Endian.little);
    final name = bytes.length > 8
        ? utf8.decode(bytes.sublist(8), allowMalformed: true).trim()
        : '';
    return (millis: ms, pcName: name);
  }

  static int? decodePingReplyMillis(Uint8List bytes) =>
      decodePingReply(bytes)?.millis;

  static Uint8List encodeDiscover() {
    final data = ByteData(4);
    data.setUint16(0, discoverMagic, Endian.little);
    data.setUint16(2, protocolVersion, Endian.little);
    return data.buffer.asUint8List();
  }

  static int? decodeDiscoverReplyPort(Uint8List bytes) {
    if (bytes.length < 6) return null;
    final data = ByteData.sublistView(bytes);
    if (data.getUint16(0, Endian.little) != discoverMagic ||
        data.getUint16(2, Endian.little) != protocolVersion) {
      return null;
    }
    return data.getUint16(4, Endian.little);
  }

  static Uint8List encodeLayout(ControllerMode mode, String jsonBody) {
    final payload = utf8.encode(jsonBody);
    final out = Uint8List(4 + payload.length);
    final bd = ByteData.sublistView(out);
    bd.setUint16(0, layoutMagic, Endian.little);
    bd.setUint8(2, protocolVersion);
    bd.setUint8(3, mode == ControllerMode.gamepad ? 1 : 0);
    out.setRange(4, out.length, payload);
    return out;
  }
}
