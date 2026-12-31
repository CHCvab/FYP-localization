import 'dart:io';

import 'package:attendance_flutter/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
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

  // Multiple RSSI points recorded during registration to map coverage range.
  final List<Map<String, dynamic>> _rssiPoints = [];

  String _rssiSourceType = 'ble';
  final _rssiSourceCtrl = TextEditingController();
  final _rssiValueCtrl = TextEditingController(text: '-70');

  int? _registeredId; // set when classroom save succeeds

  bool _loading = false;
  String _msg = '';
  Position? _position;

  // System check results: null = not run, true = pass, false = fail.
  final Map<String, bool?> _checks = {
    'Server': null,
    'Database': null,
    'Wi-Fi scan': null,
    'BLE scan': null,
    'GPS / Location': null,
  };
  bool _checksRunning = false;

  /// Run all system checks and update [_checks].
  Future<void> _runChecks() async {
    setState(() {
      _checksRunning = true;
      _msg = 'Running system checks...';
      _checks.updateAll((_, __) => null);
    });

    // 1. Server + database (via health endpoint).
    try {
      final health = await _api.getHealth();
      setState(() {
        _checks['Server'] = health['server'] ?? false;
        _checks['Database'] = health['database'] ?? false;
      });
    } catch (e) {
      setState(() {
        _checks['Server'] = false;
        _checks['Database'] = false;
        _msg = 'Health check failed: $e';
      });
    }

    // 2. Wi-Fi scan capability (Android only).
    if (!Platform.isAndroid) {
      setState(() => _checks['Wi-Fi scan'] = false);
    } else {
      try {
        final cap = await WiFiScan.instance.hasCapability();
        setState(() => _checks['Wi-Fi scan'] = cap);
      } catch (e) {
        setState(() => _checks['Wi-Fi scan'] = false);
      }
    }

    // 3. BLE scan (Android only).
    if (!Platform.isAndroid) {
      setState(() => _checks['BLE scan'] = false);
    } else {
      try {
        final btStatus = await Permission.bluetoothScan.status;
        if (!btStatus.isGranted) {
          setState(() => _checks['BLE scan'] = false);
        } else {
          final results = <ScanResult>[];
          final sub = FlutterBluePlus.scanResults.listen((r) {
            results.addAll(List<ScanResult>.from(r));
          });
          await FlutterBluePlus.startScan(timeout: const Duration(seconds: 2));
          await Future.delayed(const Duration(seconds: 2));
          await sub.cancel();
          await FlutterBluePlus.stopScan();
          setState(() => _checks['BLE scan'] = results.isNotEmpty);
        }
      } catch (e) {
        setState(() => _checks['BLE scan'] = false);
      }
    }

    // 4. GPS / location permission.
    try {
      final status = await Permission.location.status;
      setState(() => _checks['GPS / Location'] = status.isGranted);
    } catch (e) {
      setState(() => _checks['GPS / Location'] = false);
    }

    setState(() {
      _checksRunning = false;
      final allPass = _checks.values.every((v) => v == true);
      _msg = allPass ? '✓ All system checks passed.' : '⚠ Some checks failed.';
    });
  }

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
    _rssiSourceCtrl.dispose();
    _rssiValueCtrl.dispose();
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
    if (_position == null) {
      setState(() => _msg = 'Capture GPS first.');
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
      final accessPoints = result.value?.toList();
      if (accessPoints == null || accessPoints.isEmpty) {
        setState(() => _msg = 'No Wi-Fi networks found.');
        return;
      }
      accessPoints.sort((a, b) => b.level.compareTo(a.level));
      final bssid = accessPoints.first.bssid;
      final rssi = accessPoints.first.level;
      _wifiCtrl.text = bssid;
      // Add to RSSI points coverage map
      _rssiPoints.add({
        'source_type': 'wifi',
        'source_id': bssid,
        'rssi': rssi,
        'latitude': _position!.latitude,
        'longitude': _position!.longitude,
      });
      setState(() => _msg = 'Wi-Fi BSSID captured: $bssid (${rssi} dBm)');
    } catch (e) {
      setState(() => _msg = 'Wi-Fi scan failed: $e');
    }
  }

  void _addRssiPoint() {
    final rssi = int.tryParse(_rssiValueCtrl.text) ?? 0;
    final sourceId = _rssiSourceCtrl.text.trim();
    if (sourceId.isEmpty) {
      setState(() => _msg = 'Enter a source ID (BSSID or UUID) for the RSSI point.');
      return;
    }
    setState(() {
      _rssiPoints.add({
        'source_type': _rssiSourceType,
        'source_id': sourceId,
        'rssi': rssi,
        'latitude': _position?.latitude ?? 0,
        'longitude': _position?.longitude ?? 0,
      });
      _rssiSourceCtrl.clear();
      _rssiValueCtrl.text = '-70';
      _msg = 'RSSI point added (${_rssiPoints.length} total).';
    });
  }

  void _removeRssiPoint(int index) {
    setState(() {
      _rssiPoints.removeAt(index);
      _msg = 'RSSI point removed (${_rssiPoints.length} total).';
    });
  }

  /// Visual coverage zone: plots all recorded RSSI points on a canvas,
  /// draws a bounding box around them (the effective zone), and color-codes
  /// each point by signal strength (green = strong, red = weak).
  Widget _zoneVisual() {
    if (_registeredId == null || _rssiPoints.isEmpty) {
      return const SizedBox.shrink();
    }

    final points = _rssiPoints
        .where((p) => (p['latitude'] as num) != 0 || (p['longitude'] as num) != 0)
        .toList();
    if (points.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('No geo-tagged RSSI points to map.'),
        ),
      );
    }

    final lats = points.map((p) => p['latitude'] as double).toList();
    final lngs = points.map((p) => p['longitude'] as double).toList();
    final minLat = lats.reduce((a, b) => a < b ? a : b);
    final maxLat = lats.reduce((a, b) => a > b ? a : b);
    final minLng = lngs.reduce((a, b) => a < b ? a : b);
    final maxLng = lngs.reduce((a, b) => a > b ? a : b);
    final centerLat = (minLat + maxLat) / 2;
    final centerLng = (minLng + maxLng) / 2;

    final rssis = points.map((p) => p['rssi'] as int).toList();
    final minRssi = rssis.reduce((a, b) => a < b ? a : b);
    final maxRssi = rssis.reduce((a, b) => a > b ? a : b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Coverage Zone — Classroom $_registeredId',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: 220,
              height: 220,
              child: CustomPaint(
                painter: _ZonePainter(
                  points: points,
                  minLat: minLat,
                  maxLat: maxLat,
                  minLng: minLng,
                  maxLng: maxLng,
                  centerLat: centerLat,
                  centerLng: centerLng,
                  minRssi: minRssi,
                  maxRssi: maxRssi,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${points.length} point(s) • RSSI $minRssi to $maxRssi dBm '
              '• Center: ${centerLat.toStringAsFixed(4)}, ${centerLng.toStringAsFixed(4)}',
              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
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
        rssiPoints: _rssiPoints,
      );

      setState(() {
        _loading = false;
        if (res['ok'] == true) {
          _registeredId = res['id'] as int?;
          _msg = 'Classroom registered (id: ${_registeredId}). Coverage zone below.';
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
              const SizedBox(height: 16),
              const Text('RSSI coverage points (map effective range)', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      value: _rssiSourceType,
                      items: const [
                        DropdownMenuItem(value: 'ble', child: Text('BLE')),
                        DropdownMenuItem(value: 'wifi', child: Text('Wi-Fi')),
                      ],
                      onChanged: (v) => setState(() => _rssiSourceType = v ?? 'ble'),
                      decoration: const InputDecoration(
                        labelText: 'Source type',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _rssiSourceCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Source ID (UUID / BSSID)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _rssiValueCtrl,
                      decoration: const InputDecoration(
                        labelText: 'RSSI',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _addRssiPoint,
                    icon: const Icon(Icons.add),
                    label: const Text('Add'),
                  ),
                ],
              ),
              if (_rssiPoints.isNotEmpty) ...[
                const SizedBox(height: 8),
                ..._rssiPoints.asMap().entries.map((entry) {
                  final i = entry.key;
                  final p = entry.value;
                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      title: Text('${p['source_type'].toString().toUpperCase()}: ${p['source_id']}'),
                      subtitle: Text('RSSI ${p['rssi']} dBm @ ${p['latitude'].toStringAsFixed(4)}, ${p['longitude'].toStringAsFixed(4)}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () => _removeRssiPoint(i),
                      ),
                    ),
                  );
                }).toList(),
              ],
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
              _zoneVisual(),
              const SizedBox(height: 12),
              const Text('System checks', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              ..._checks.entries.map((e) => _checkItem(e.key, e.value)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _checksRunning ? null : _runChecks,
                      icon: _checksRunning
                          ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.check),
                      label: Text(_checksRunning ? 'Checking...' : 'Run system checks'),
                    ),
                  ),
                ],
              ),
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

  /// One row of the system-check checklist.
  Widget _checkItem(String label, bool? ok) {
    final passed = ok == true;
    final failed = ok == false;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            passed ? Icons.check_circle : (failed ? Icons.cancel : Icons.help_outline),
            color: passed ? Colors.green : (failed ? Colors.red : Colors.grey),
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: passed ? Colors.green : (failed ? Colors.red : Colors.grey),
              fontWeight: passed ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

/// Paint the coverage zone: bounding box + color-coded RSSI points.
class _ZonePainter extends CustomPainter {
  final List<Map<String, dynamic>> points;
  final double minLat, maxLat, minLng, maxLng;
  final double centerLat, centerLng;
  final int minRssi, maxRssi;

  _ZonePainter({
    required this.points,
    required this.minLat,
    required this.maxLat,
    required this.minLng,
    required this.maxLng,
    required this.centerLat,
    required this.centerLng,
    required this.minRssi,
    required this.maxRssi,
  });

  // Map a latitude to canvas Y (0 = top).
  double mapY(double lat, double size) {
    final span = maxLat - minLat;
    final f = span == 0 ? 0.5 : (maxLat - lat) / span;
    return f * size;
  }

  // Map a longitude to canvas X.
  double mapX(double lng, double size) {
    final span = maxLng - minLng;
    final f = span == 0 ? 0.5 : (lng - minLng) / span;
    return f * size;
  }

  // RSSI color: strong (closer to 0 / less negative) = green, weak = red.
  Color rssiColor(int rssi) {
    final span = maxRssi - minRssi;
    final f = span == 0 ? 0.5 : (rssi - minRssi) / span;
    return Color.lerp(Colors.red, Colors.green, f.clamp(0.0, 1.0))!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final margin = 24.0;
    final inner = size.width - margin * 2;

    // Draw bounding box = the coverage zone.
    paint
      ..color = Colors.blue.withValues(alpha: 0.15)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(margin, margin, inner, inner),
      paint,
    );
    paint
      ..color = Colors.blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRect(
      Rect.fromLTWH(margin, margin, inner, inner),
      paint,
    );

    // Draw polygon boundary connecting RSSI points in order,
    // closing the loop from the last point back to the first.
    if (points.length >= 2) {
      final path = Path();
      final first = points.first;
      final fx = margin + mapX(first['longitude'] as double, inner);
      final fy = margin + mapY(first['latitude'] as double, inner);
      path.moveTo(fx, fy);
      for (final p in points.skip(1)) {
        final x = margin + mapX(p['longitude'] as double, inner);
        final y = margin + mapY(p['latitude'] as double, inner);
        path.lineTo(x, y);
      }
      path.close(); // last point → first point

      paint
        ..color = Colors.blue.withValues(alpha: 0.08)
        ..style = PaintingStyle.fill;
      canvas.drawPath(path, paint);
      paint
        ..color = Colors.blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawPath(path, paint);
    }

    // Draw each RSSI point.
    for (final p in points) {
      final lat = p['latitude'] as double;
      final lng = p['longitude'] as double;
      final rssi = p['rssi'] as int;
      final x = margin + mapX(lng, inner);
      final y = margin + mapY(lat, inner);
      paint
        ..color = rssiColor(rssi)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(x, y), 6, paint);
      paint
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      canvas.drawCircle(Offset(x, y), 6, paint);
    }

    // Draw center point as a crosshair.
    final cx = margin + mapX(centerLng, inner);
    final cy = margin + mapY(centerLat, inner);
    paint
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawLine(Offset(cx - 8, cy), Offset(cx + 8, cy), paint);
    canvas.drawLine(Offset(cx, cy - 8), Offset(cx, cy + 8), paint);

    // Zone label inside the box.
    final textPainter = TextPainter(
      text: const TextSpan(
        text: 'Coverage Zone',
        style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 14),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(canvas, Offset(margin + 4, margin + 4));
  }

  @override
  bool shouldRepaint(covariant _ZonePainter old) =>
      old.points != points ||
      old.minLat != minLat ||
      old.maxLat != maxLat ||
      old.minLng != minLng ||
      old.maxLng != maxLng;
}
