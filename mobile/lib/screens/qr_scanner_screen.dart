import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Scans a `racepad://<ip>:<port>` QR code displayed by the PC Companion app.
class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  bool _handled = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw == null || raw.isEmpty) continue;
      final cleaned = raw.replaceFirst('racepad://', '');
      final parts = cleaned.split(':');
      if (parts.isNotEmpty) {
        final ip = parts[0].trim();
        final port = parts.length > 1 ? int.tryParse(parts[1]) : null;
        if (ip.isNotEmpty) {
          _handled = true;
          Navigator.of(context).pop((ip: ip, port: port ?? 5555));
          return;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0A0E),
        foregroundColor: Colors.white,
        title: const Text('Scan PC Companion QR'),
      ),
      body: Stack(
        alignment: Alignment.center,
        children: [
          MobileScanner(onDetect: _onDetect),
          Container(
            width: 220,
            height: 220,
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFA78BFA), width: 2),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ],
      ),
    );
  }
}
