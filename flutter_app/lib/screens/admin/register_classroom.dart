import 'dart:io';

import 'package:attendance_flutter/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wifi_scan/wifi_scan.dart';

/// Screen: register a classroom's hardware profile (GPS + Wi-Fi BSSID + BLE iBeacon).
/// Wi-Fi BSSID and BLE iBeacon values are entered manually.
/// Scanning a room QR code pre-fills the classroom code via [initialCode].
class RegisterClassroomScreen extends StatefulWidget {
  final String? initialCode;
  const RegisterClassroomScreen({super.key, this.initialCode});

  @override
  State<RegisterClassroomScreen> createState() => _RegisterClassroomScreenState();
}

class _RegisterClassroomScreenState extends State<RegisterClassroomScreen> {
  final _formKey = GlobalKey<FormState>();
  final _api = ApiService();

  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _radiusCtrl = TextEditingController(text: '100');

  // Hardware fields (manual entry)
  final _wifiCtrl = TextEditingController();
  final _bleMajorCtrl = TextEditingController();
  final _bleMinorCtrl = TextEditingController();
  final _rssiCtrl = TextEditingController(text: '-70');
  final _txCtrl = TextEditingController(text: '-59');

  bool _loading = false;
  String _msg = '';
  Position? _position;

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null && widget.initialCode!.isNotEmpty) {
      _codeCtrl.text = widget.initialCode!;
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _radiusCtrl.dispose();
    _wifiCtrl.dispose();
    _bleMajorCtrl.dispose();
    _bleMinorCtrl.dispose();
    _rssiCtrl.dispose();
    _txCtrl.dispose();
    super.dispose();
  }

  Future<void> _captureGps() async {
    final status = await Permission.location.request();
    if (!status.isGranted) {
      setState(() => _msg = 'Location permission denied.');
      return;
    }
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      setState(() {
        _position = pos;
        _msg = 'GPS captured: ${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';
      });
    } catch (e) {
      setState(() => _msg = 'GPS failed: $e');
    }
  }

  Future<void> _scanWifi() async {
    if (!Platform.isAndroid) {
      setState(() => _msg = 'Wi-Fi scanning is Android-only.');
      return;
    }
    try {
      final status = await Permission.location.request();
      if (!status.isGranted) {
        setState(() => _msg = 'Location permission required for Wi-Fi scan.');
        return;
      }
      final scanError = await WiFiScan.instance.startScan();
      if (scanError != null) {
        setState(() => _msg = 'Wi-Fi start scan failed: $scanError');
        return;
      }
      final result = await WiFiScan.instance.getScannedResults();
      if (result.hasError) {
        setState(() => _msg = 'Wi-Fi get results failed: ${result.error}');
        return;
      }
      final accessPoints = result.value;
      if (accessPoints == null || accessPoints.isEmpty) {
        setState(() => _msg = 'No Wi-Fi networks found.');
        return;
      }
      accessPoints.sort((a, b) => b.level.compareTo(a.level));
      final bssid = accessPoints.first.bssid;
      _wifiCtrl.text = bssid;
      setState(() => _msg = 'Wi-Fi BSSID captured: $bssid');
    } catch (e) {
      setState(() => _msg = 'Wi-Fi scan failed: $e');
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_position == null) {
      setState(() => _msg = 'Capture GPS first.');
      return;
    }

    setState(() {
      _loading = true;
      _msg = 'Saving classroom...';
    });

    try {
      final res = await _api.registerClassroom(
        classroomCode: _codeCtrl.text.trim(),
        classroomName: _nameCtrl.text.trim(),
        latitude: _position!.latitude,
        longitude: _position!.longitude,
        geofenceRadius: int.tryParse(_radiusCtrl.text) ?? 100,
        wifiBssid: _wifiCtrl.text.trim().isEmpty ? null : _wifiCtrl.text.trim(),
        bleMajor: _bleMajorCtrl.text.trim().isEmpty ? null : _bleMajorCtrl.text.trim(),
        bleMinor: _bleMinorCtrl.text.trim().isEmpty ? null : _bleMinorCtrl.text.trim(),
        rssiThreshold: int.tryParse(_rssiCtrl.text),
        txPower: int.tryParse(_txCtrl.text),
      );

      setState(() {
        _loading = false;
        if (res['ok'] == true) {
          _msg = 'Classroom registered (id: ${res['id']}).';
        } else {
          _msg = 'Failed: ${res['error'] ?? res.toString()}';
        }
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
      appBar: AppBar(title: const Text('Register Classroom')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              TextFormField(
                controller: _codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Classroom Code (e.g. subject ID)',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Classroom Name',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _radiusCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Geofence Radius (m)',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _captureGps,
                    icon: const Icon(Icons.my_location),
                    label: const Text('GPS'),
                  ),
                ],
              ),
              if (_position != null)
                Text('${_position!.latitude.toStringAsFixed(6)}, ${_position!.longitude.toStringAsFixed(6)}'),
              const SizedBox(height: 16),
              const Text('Hardware profile (Wi-Fi + BLE iBeacon)', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _textField(_wifiCtrl, 'Wi-Fi BSSID')),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _scanWifi,
                    icon: const Icon(Icons.wifi),
                    label: const Text('Scan'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _textField(_bleMajorCtrl, 'BLE Major')),
                  const SizedBox(width: 8),
                  Expanded(child: _textField(_bleMinorCtrl, 'BLE Minor')),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _textField(_txCtrl, 'TX Power (dBm)')),
                  const SizedBox(width: 8),
                  Expanded(child: _textField(_rssiCtrl, 'RSSI Threshold (dBm)')),
                ],
              ),
              const SizedBox(height: 20),
              if (_msg.isNotEmpty)
                Text(_msg, style: TextStyle(color: _msg.startsWith('✓') || _msg.contains('registered') ? Colors.green : Colors.red)),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loading ? null : _save,
                child: _loading ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save Classroom'),
              ),
              const SizedBox(height: 20),
              const Text('Note: On iOS, Wi-Fi BSSID scanning is blocked by Apple. Enter BSSID/UUID manually.', style: TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _textField(TextEditingController c, String label) {
    return TextFormField(
      controller: c,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
    );
  }
}
