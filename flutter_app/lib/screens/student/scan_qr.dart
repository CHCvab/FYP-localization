import 'dart:async';
import 'dart:convert';

import 'package:attendance_flutter/screens/admin/register_classroom.dart';
import 'package:attendance_flutter/screens/student/verify_page.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:flutter/material.dart';

/// Scan screen: reads QR codes posted in rooms (room_code=...) or by the
/// lecturer (subject_id=...). Room codes navigate to classroom registration;
/// subject IDs navigate to student verification.
class ScanQrScreen extends StatefulWidget {
  const ScanQrScreen({super.key});

  @override
  State<ScanQrScreen> createState() => _ScanQrScreenState();
}

class _ScanQrScreenState extends State<ScanQrScreen> {
  late MobileScannerController _controller;
  StreamSubscription<BarcodeCapture>? _barcodeSubscription;
  bool _scanning = true;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController();
    _barcodeSubscription = _controller.barcodes.listen(_onDetect);
  }

  @override
  void dispose() {
    _barcodeSubscription?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (!_scanning) return;
    final barcode = capture.barcodes.first;
    final code = barcode.rawValue;
    if (code == null || code.isEmpty) return;

    setState(() => _scanning = false);

    // Room code QR (posted in a room): register the classroom.
    final roomCode = _extractRoomCode(code);
    if (roomCode.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RegisterClassroomScreen(initialCode: roomCode),
        ),
      );
      return;
    }

    // Subject ID QR (lecturer's): go to student verification.
    final subjectId = _extractSubjectId(code);
    if (subjectId.isEmpty) {
      setState(() => _scanning = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('QR does not contain a valid subject ID or room code')),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => VerifyPage(subjectId: subjectId)),
    );
  }

  String _extractRoomCode(String raw) {
    if (raw.contains('room_code=')) {
      final parts = raw.split('room_code=');
      return parts.last.split(RegExp(r'[&"\s]')).first;
    }
    if (raw.contains('classroom_code=')) {
      final parts = raw.split('classroom_code=');
      return parts.last.split(RegExp(r'[&"\s]')).first;
    }
    return '';
  }

  String _extractSubjectId(String raw) {
    // Support plain "TIA6213" or "subject_id=TIA6213" or JSON {"subject_id":"TIA6213"}
    if (raw.contains('subject_id=')) {
      final parts = raw.split('subject_id=');
      return parts.last.split(RegExp(r'[&"\s]')).first;
    }
    try {
      final json = raw.trim();
      if (json.startsWith('{')) {
        final map = jsonDecode(json) as Map<String, dynamic>;
        return map['subject_id']?.toString() ?? '';
      }
    } catch (_) {}
    return raw.trim();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan QR Code')),
      body: MobileScanner(
        controller: _controller,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => setState(() => _scanning = true),
        child: const Icon(Icons.flash_on),
      ),
    );
  }
}
