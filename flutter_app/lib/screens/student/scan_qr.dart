import 'package:attendance_flutter/screens/student/verify_page.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:flutter/material.dart';

/// Student screen: scan the lecturer's QR code to obtain the subject_id,
/// then navigate to the verification page.
class ScanQrScreen extends StatefulWidget {
  const ScanQrScreen({super.key});

  @override
  State<ScanQrScreen> createState() => _ScanQrScreenState();
}

class _ScanQrScreenState extends State<ScanQrScreen> {
  bool _scanning = true;

  void _onDetect(BarcodeCapture capture) {
    if (!_scanning) return;
    final code = capture.barcodes.first.rawValue;
    if (code == null || code.isEmpty) return;

    setState(() => _scanning = false);

    // Expected QR payload: subject_id=TIA6213 (or JSON with subject_id)
    final subjectId = _extractSubjectId(code);
    if (subjectId.isEmpty) {
      setState(() => _scanning = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('QR does not contain a valid subject ID')),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => VerifyPage(subjectId: subjectId)),
    );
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
        final map = _parseSimpleJson(json);
        return map['subject_id'] ?? '';
      }
    } catch (_) {}
    return raw.trim();
  }

  Map<String, String> _parseSimpleJson(String json) {
    final result = <String, String>{};
    final inner = json.replaceAll(RegExp(r'[{}]'), '');
    for (final pair in inner.split(',')) {
      final kv = pair.split(':');
      if (kv.length == 2) {
        result[kv[0].trim().replaceAll('"', '')] = kv[1].trim().replaceAll('"', '');
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan QR Code')),
      body: MobileScanner(
        onDetect: _onDetect,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => setState(() => _scanning = true),
        child: const Icon(Icons.flash_on),
      ),
    );
  }
}
