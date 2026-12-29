import 'dart:io';
import 'dart:math';

import 'package:attendance_flutter/models/session.dart';
import 'package:attendance_flutter/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:wifi_scan/wifi_scan.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Student verification page: captures GPS, then Wi-Fi BSSID and BLE iBeacon RSSI
/// only if inside the geofence, then submits to verify_physical.php.
/// Wi-Fi and BLE scanning are Android-only; iOS falls back to manual entry.
class VerifyPage extends StatefulWidget {
  final String subjectId;
  const VerifyPage({super.key, required this.subjectId});

  @override
  State<VerifyPage> createState() => _VerifyPageState();
}

/// Haversine distance in meters between two lat/lng points.
double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  const earth = 6371000.0;
  final dLat = _deg2rad(lat2 - lat1);
  final dLon = _deg2rad(lon2 - lon1);
  final a = sin(dLat / 2) * sin(dLat / 2)
      + cos(_deg2rad(lat1)) * cos(_deg2rad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
  return earth * 2 * atan2(sqrt(a), sqrt(1 - a));
}

double _deg2rad(double deg) => deg * pi / 180;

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
  bool _isSuccess = false;
  Session? _session;
  Position? _position;
  double? _distanceMeters; // distance from classroom center, in meters
  List<int> _rssiSamples = []; // BLE RSSI samples
  String? _wifiBssid; // scanned Wi-Fi BSSID

  /// True if current GPS is inside the classroom geofence.
  bool get _isInsideGeofence {
    if (_position == null || _session == null) return false;
    final radius = _session!.classroom.geofenceRadius.toDouble();
    return _distanceMeters != null && _distanceMeters! <= radius;
  }

  /// True if BLE RSSI samples have been captured.
  bool get _hasBleSamples => _rssiSamples.isNotEmpty;

  /// True if Wi-Fi BSSID has been captured.
  bool get _hasWifiBssid => _wifiBssid != null && _wifiBssid!.isNotEmpty;

  /// True if student is ready to submit (inside geofence + at least one of BLE/Wi-Fi scanned).
  bool get _canSubmit => _isInsideGeofence && (_hasBleSamples || _hasWifiBssid);

  @override
  void initState() {
    super.initState();
    _loadRole();
    _checkSession();
  }

  Future<void> _loadRole() async {
    final prefs = await SharedPreferences.getInstance();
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

  /// Step 1: Capture GPS and check if inside geofence.
  Future<void> _captureGps() async {
    final status = await Permission.location.request();
    if (!status.isGranted) {
      setState(() => _msg = 'Location permission denied.');
      return;
    }
    try {
      final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      double? distance;
      if (_session != null && _session!.classroom.latitude != 0.0) {
        distance = haversineMeters(
          pos.latitude, pos.longitude,
          _session!.classroom.latitude, _session!.classroom.longitude,
        );
      }
      setState(() {
        _position = pos;
        _distanceMeters = distance;
        if (_session != null && _session!.classroom.latitude != 0.0) {
          final inside = _isInsideGeofence;
          final d = distance ?? 0.0;
          _msg = inside
              ? '✅ GPS captured — ${d.toStringAsFixed(1)} m from classroom (inside geofence)'
              : '❌ GPS captured — ${d.toStringAsFixed(1)} m from classroom (outside geofence)';
        } else {
          _msg = 'GPS captured: ${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';
        }
      });
    } catch (e) {
      setState(() => _msg = 'GPS failed: $e');
    }
  }

  /// Step 2: Scan BLE RSSI (only enabled if inside geofence).
  Future<void> _scanBleRssi() async {
    if (!_isInsideGeofence) {
      setState(() => _msg = 'You must be inside the geofence before scanning BLE.');
      return;
    }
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
        _msg = '✅ BLE RSSI captured: ${_rssiSamples.length} sample(s)';
      });
    } catch (e) {
      setState(() => _msg = 'BLE scan failed: $e');
    } finally {
      await FlutterBluePlus.stopScan();
    }
  }

  /// Step 3: Scan Wi-Fi BSSID (only enabled if inside geofence).
  Future<void> _scanWifi() async {
    if (!_isInsideGeofence) {
      setState(() => _msg = 'You must be inside the geofence before scanning Wi-Fi.');
      return;
    }
    if (!Platform.isAndroid) {
      setState(() => _msg = 'Wi-Fi scanning is Android-only in this build.');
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
      _wifiBssid = bssid;
      _wifiBssidCtrl.text = bssid;
      setState(() => _msg = '✅ Wi-Fi BSSID captured: $bssid');
    } catch (e) {
      setState(() => _msg = 'Wi-Fi scan failed: $e');
    }
  }

  /// Step 4: Submit attendance (only if inside geofence + at least one of BLE/Wi-Fi scanned).
  Future<void> _verify() async {
    if (_studentCtrl.text.trim().isEmpty) {
      setState(() => _msg = 'Enter your Student ID.');
      return;
    }
    if (_position == null) {
      setState(() => _msg = 'Capture GPS first.');
      return;
    }
    if (!_isInsideGeofence) {
      setState(() => _msg = 'You are outside the geofence. Move closer to the classroom.');
      return;
    }
    if (_session == null || _session!.sessionStatus != 'OPEN') {
      setState(() => _msg = 'Session is not open.');
      return;
    }
    if (!_hasBleSamples && !_hasWifiBssid) {
      setState(() => _msg = 'Scan BLE RSSI or Wi-Fi BSSID first.');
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
      );

      setState(() {
        _loading = false;
        _isSuccess = res['body'].startsWith('Attendance Success');
        _msg = _isSuccess ? '✅ ${res['body']}' : '❌ ${res['body']}';
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _msg = 'Error: $e';
      });
    }
  }

  /// Visual: circle = geofence boundary, dot = your estimated position.
  Widget _locationVisual() {
    final classroom = _session?.classroom;
    if (classroom == null || classroom.latitude == 0.0) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('No classroom location registered yet.'),
        ),
      );
    }

    final radius = classroom.geofenceRadius.toDouble();
    final inside = _isInsideGeofence;
    final dist = _distanceMeters ?? 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Location vs Classroom',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              '${classroom.classroomName} — ${dist.toStringAsFixed(1)} m away',
              style: TextStyle(fontSize: 13, color: Colors.grey[700]),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.maxWidth.clamp(120.0, 260.0);
                final center = size / 2;
                final distVal = _distanceMeters ?? 0.0;
                final maxVisual = radius * 2;
                final fraction = (distVal / maxVisual).clamp(0.0, 1.0);
                final offset = fraction * 90.0;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: inside ? Colors.green : Colors.red,
                          width: 3,
                        ),
                      ),
                      child: const Center(child: Icon(Icons.location_on, size: 24, color: Colors.grey)),
                    ),
                    Positioned(
                      left: center - offset / 2,
                      top: center - offset / 2,
                      child: Container(
                        width: offset > 0 ? 14 : 10,
                        height: offset > 0 ? 14 : 10,
                        decoration: BoxDecoration(
                          color: inside ? Colors.green : Colors.red,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 4),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              inside ? '✅ Inside geofence' : '❌ Outside geofence',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: inside ? Colors.green : Colors.red,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Drag not needed — dot shows your distance from classroom center.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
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
                    label: const Text('Capture GPS'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_position != null)
              Text(
                'GPS: ${_position!.latitude.toStringAsFixed(6)}, ${_position!.longitude.toStringAsFixed(6)}',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            const SizedBox(height: 8),
            _locationVisual(),
            const SizedBox(height: 16),
            const Text('Wi-Fi BSSID (scan when inside geofence)', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: (!_isInsideGeofence || _loading) ? null : _scanWifi,
                    icon: const Icon(Icons.wifi),
                    label: Text(_isInsideGeofence ? 'Scan Wi-Fi BSSID' : 'Inside geofence first'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_wifiBssid != null && _wifiBssid!.isNotEmpty)
              Text(
                'Wi-Fi BSSID: $_wifiBssid',
                style: TextStyle(fontSize: 12, color: Colors.grey[700]),
              ),
            const SizedBox(height: 16),
            const Text('BLE iBeacon RSSI (scan when inside geofence)', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: (!_isInsideGeofence || _loading) ? null : _scanBleRssi,
                    icon: const Icon(Icons.bluetooth),
                    label: Text(_isInsideGeofence ? 'Scan BLE RSSI' : 'Inside geofence first'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_rssiSamples.isNotEmpty)
              Text(
                'BLE RSSI samples: ${_rssiSamples.length}',
                style: TextStyle(fontSize: 12, color: Colors.grey[700]),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: (!_canSubmit || _loading) ? null : _verify,
                    icon: const Icon(Icons.check_circle),
                    label: const Text('Submit Attendance'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_msg.isNotEmpty)
              Text(_msg, style: TextStyle(color: _isSuccess ? Colors.green : Colors.red)),
            const SizedBox(height: 20),
            const Text(
              'Steps: 1) Capture GPS → 2) Scan Wi-Fi BSSID (optional) → 3) Scan BLE RSSI (optional) → 4) Submit',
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