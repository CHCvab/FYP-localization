import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:attendance_flutter/models/session.dart';
import 'package:attendance_flutter/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Student verification page: captures GPS, Wi-Fi BSSID, BLE iBeacon RSSI,
/// and a photo, then POSTs to verify_physical.php.
/// Wi-Fi and BLE scanning are Android-only; iOS falls back to manual entry.
class VerifyPage extends StatefulWidget {
  final String subjectId;
  const VerifyPage({super.key, required this.subjectId});

  @override
  State<VerifyPage> createState() => _VerifyPageState();
}

class _VerifyPageState extends State<VerifyPage> {
  final _api = ApiService();
  final _studentCtrl = TextEditingController();
  final _rssiSamplesCtrl = TextEditingController();
  final _wifiBssidCtrl = TextEditingController();
  final _bleUuidCtrl = TextEditingController();
  final _bleMajorCtrl = TextEditingController();
  final _bleMinorCtrl = TextEditingController();

  bool _loading = false;
  String _msg = '';
  Session? _session;
  Position? _position;
  List<int> _rssiSamples = [];
  String? _imageBase64;

  @override
  void initState() {
    super.initState();
    _loadRole();
    _checkSession();
  }

  Future<void> _loadRole() async {
    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString('user_role') ?? 'student';
    _studentCtrl.text = prefs.getString('student_id') ?? '';
  }

  Future<void> _checkSession() async {
    try {
      final session = await _api.getActiveSession(widget.subjectId);
      setState(() {
        _session = session;
        if (session == null || session.sessionStatus != 'OPEN') {
          _msg = 'No active session for this subject. Ask your lecturer to open one.';
        }
      });
    } catch (e) {
      setState(() => _msg = 'Session check failed: $e');
    }
  }

  Future<void> _captureGps() async {
    final status = await Permission.location.request();
    if (!status.isGranted) {
      setState(() => _msg = 'Location permission denied.');
      return;
    }
    try {
      final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      setState(() {
        _position = pos;
        _msg = 'GPS: ${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';
      });
    } catch (e) {
      setState(() => _msg = 'GPS failed: $e');
    }
  }

  Future<void> _scanWifi() async {
    setState(() => _msg = 'Wi-Fi BSSID scanning is not available in this build. Enter the BSSID manually.');
  }

  Future<void> _scanBleRssi() async {
    _rssiSamples = [];
    if (!Platform.isAndroid) {
      setState(() => _msg = 'BLE scanning is Android-only in this build.');
      return;
    }
    try {
      FlutterBluePlus.startScan(timeout: const Duration(seconds: 5));
      final sub = FlutterBluePlus.scanResults.listen((results) {
        for (final r in results) {
          _rssiSamples.add(r.rssi);
        }
      });
      await Future.delayed(const Duration(seconds: 5));
      await sub.cancel();
      setState(() {
        _rssiSamplesCtrl.text = _rssiSamples.join(',');
        _msg = 'BLE RSSI samples: ${_rssiSamples.length}';
      });
    } catch (e) {
      setState(() => _msg = 'BLE scan failed: $e');
    } finally {
      await FlutterBluePlus.stopScan();
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.camera, imageQuality: 70);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _imageBase64 = base64Encode(bytes);
      _msg = 'Image captured.';
    });
  }

  Future<void> _verify() async {
    if (_studentCtrl.text.trim().isEmpty) {
      setState(() => _msg = 'Enter your Student ID.');
      return;
    }
    if (_position == null) {
      setState(() => _msg = 'Capture GPS first.');
      return;
    }
    if (_session == null || _session!.sessionStatus != 'OPEN') {
      setState(() => _msg = 'Session is not open.');
      return;
    }
    if (_imageBase64 == null) {
      setState(() => _msg = 'Capture an image first.');
      return;
    }

    setState(() {
      _loading = true;
      _msg = 'Verifying...';
    });

    try {
      final res = await _api.verifyAttendance(
        studentId: _studentCtrl.text.trim(),
        subjectId: widget.subjectId,
        lat: _position!.latitude,
        lng: _position!.longitude,
        wifiBssid: _wifiBssidCtrl.text.trim().isEmpty ? null : _wifiBssidCtrl.text.trim(),
        bleUuid: _bleUuidCtrl.text.trim().isEmpty ? null : _bleUuidCtrl.text.trim(),
        bleMajor: _bleMajorCtrl.text.trim().isEmpty ? null : _bleMajorCtrl.text.trim(),
        bleMinor: _bleMinorCtrl.text.trim().isEmpty ? null : _bleMinorCtrl.text.trim(),
        rssiSamples: _rssiSamples.isNotEmpty ? _rssiSamples : null,
        imageBase64: _imageBase64!,
      );

      setState(() {
        _loading = false;
        final isSuccess = res['body'].startsWith('Attendance Success');
        _msg = isSuccess ? '✅ ${res['body']}' : '❌ ${res['body']}';
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _msg = 'Error: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify Attendance')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            Text('Subject: ${widget.subjectId}', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextFormField(
              controller: _studentCtrl,
              decoration: const InputDecoration(labelText: 'Student ID', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _captureGps,
                    icon: const Icon(Icons.my_location),
                    label: const Text('GPS'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _scanWifi,
                    icon: const Icon(Icons.wifi),
                    label: const Text('Wi-Fi'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _scanBleRssi,
                    icon: const Icon(Icons.bluetooth),
                    label: const Text('BLE'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _rssiSamplesCtrl,
              decoration: const InputDecoration(
                labelText: 'RSSI samples (comma-separated)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Text('Wi-Fi BSSID (manual entry)', style: TextStyle(fontSize: 12, color: Colors.grey)),
            Row(
              children: [
                Expanded(child: _textField(_wifiBssidCtrl, 'Wi-Fi BSSID')),
              ],
            ),
            const SizedBox(height: 8),
            Text('BLE hardware (manual entry — scanned values, not expected)', style: TextStyle(fontSize: 12, color: Colors.grey)),
            Row(
              children: [
                Expanded(child: _textField(_bleUuidCtrl, 'BLE UUID')),
                const SizedBox(width: 8),
                Expanded(child: _textField(_bleMajorCtrl, 'BLE Major')),
                const SizedBox(width: 8),
                Expanded(child: _textField(_bleMinorCtrl, 'BLE Minor')),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Photo'),
                  ),
                ),
                const SizedBox(width: 8),
                if (_imageBase64 != null)
                  const Text('✓', style: TextStyle(color: Colors.green)),
              ],
            ),
            const SizedBox(height: 20),
            if (_msg.isNotEmpty)
              Text(_msg, style: TextStyle(color: _msg.startsWith('✅') ? Colors.green : Colors.red)),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _loading ? null : _verify,
              child: _loading
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Submit Attendance'),
            ),
            const SizedBox(height: 20),
            const Text(
              'Wi-Fi BSSID and BLE scanning work on Android. On iOS, only GPS + BLE foreground are available.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _textField(TextEditingController c, String label) {
    return Expanded(
      child: TextFormField(
        controller: c,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ),
    );
  }

  @override
  void dispose() {
    _studentCtrl.dispose();
    _rssiSamplesCtrl.dispose();
    _wifiBssidCtrl.dispose();
    _bleUuidCtrl.dispose();
    _bleMajorCtrl.dispose();
    _bleMinorCtrl.dispose();
    super.dispose();
  }
}
