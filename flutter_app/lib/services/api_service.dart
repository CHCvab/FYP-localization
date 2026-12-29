import 'dart:convert';

import 'package:attendance_flutter/models/classroom.dart';
import 'package:attendance_flutter/models/session.dart';
import 'package:http/http.dart' as http;

/// Base URL of the PHP backend.
/// Change this to your LAN IP or public host when testing on a real device.
/// Android emulator: http://10.0.2.2/attendance_fyp/
class ApiService {
  final http.Client client;
  String? _sessionCookie;

  /// Base URL of the PHP backend.
  /// Change this to your LAN IP or public host when testing on a real device.
  /// Android emulator: http://10.0.2.2/attendance_fyp/
  final String baseUrl;

  /// CSRF token obtained from the PHP session (e.g. after logging in via web view).
  /// The PHP APIs (api_classrooms.php, api_sessions.php) require a valid csrf_token.
  String csrfToken = '';

  ApiService({http.Client? client, String baseUrl = 'http://192.168.0.216/attendance_fyp'})
      : client = client ?? http.Client(),
        baseUrl = baseUrl;

  /// Fetch a fresh CSRF token from the PHP backend and keep the PHPSESSID cookie
  /// so subsequent requests resume the same server session.
  Future<void> ensureCsrfToken() async {
    final res = await client.get(Uri.parse('$baseUrl/api_csrf.php'));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      csrfToken = data['csrf_token'] as String? ?? '';
      _sessionCookie = _extractSessionCookie(res);
    }
  }

  Map<String, String> _headers() {
    final headers = <String, String>{};
    if (_sessionCookie != null) {
      headers['Cookie'] = _sessionCookie!;
    }
    return headers;
  }

  /// Extract PHPSESSID from all Set-Cookie headers.
  static String? _extractSessionCookie(http.Response res) {
    final cookies = res.headers['set-cookie'];
    if (cookies == null) return null;
    final match = RegExp(r'PHPSESSID=[^;]+').firstMatch(cookies);
    if (match != null) return match.group(0)!;
    return null;
  }

  /// POST form-encoded data to a PHP endpoint.
  /// Copies `fields` before adding csrf_token so the caller's map is not mutated.
  Future<http.Response> postForm(String path, Map<String, String> fields) async {
    final allFields = Map<String, String>.from(fields)..['csrf_token'] = csrfToken;
    final allHeaders = {..._headers(), 'Content-Type': 'application/x-www-form-urlencoded'};
    return client.post(
      Uri.parse('$baseUrl$path'),
      headers: allHeaders,
      body: allFields,
    );
  }

  /// GET a JSON endpoint.
  Future<http.Response> getJson(String path) async {
    return client.get(Uri.parse('$baseUrl$path'), headers: _headers());
  }

  /// Register a classroom hardware signature (admin only).
  Future<Map<String, dynamic>> registerClassroom({
    required String classroomCode,
    required String classroomName,
    required double latitude,
    required double longitude,
    required int geofenceRadius,
    String? wifiBssid,
    String? bleMajor,
    String? bleMinor,
    int? txPower,
    int? rssiThreshold,
    List<Map<String, dynamic>>? rssiPoints,
  }) async {
    await ensureCsrfToken();
    final res = await postForm('/api_classrooms.php?action=create', {
      'classroom_code': classroomCode,
      'classroom_name': classroomName,
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'geofence_radius': geofenceRadius.toString(),
      if (wifiBssid != null) 'wifi_bssid': wifiBssid,
      if (bleMajor != null) 'ble_major': bleMajor,
      if (bleMinor != null) 'ble_minor': bleMinor,
      if (txPower != null) 'tx_power': txPower.toString(),
      if (rssiThreshold != null) 'rssi_threshold': rssiThreshold.toString(),
      if (rssiPoints != null) 'rssi_points': jsonEncode(rssiPoints),
    });
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// List all registered classrooms.
  Future<List<Classroom>> getClassrooms() async {
    final res = await getJson('/api_classrooms.php?action=list');
    final data = jsonDecode(res.body) as List<dynamic>;
    return data.map((e) => Classroom.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Server health: {server: bool, database: bool}.
  Future<Map<String, bool>> getHealth() async {
    final res = await getJson('/api_health.php');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return {
      'server': data['server'] == true,
      'database': data['database'] == true,
    };
  }

  /// Log in via the server. Returns {success, role, user_id, name, error}.
  /// The server sets the PHPSESSID cookie which is reused for later requests.
  Future<Map<String, dynamic>> login({
    required String id,
    required String password,
  }) async {
    await ensureCsrfToken();
    final res = await postForm('/login.php?api=1', {
      'id': id,
      'password': password,
      'login': '1',
    });
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    data['statusCode'] = res.statusCode;
    return data;
  }

  /// Get the active OPEN session for a subject (returns classroom signature too).
  Future<Session?> getActiveSession(String subjectId) async {
    final res =
        await getJson('/api_sessions.php?action=active&subject_id=$subjectId');
    final data = jsonDecode(res.body);
    if (data == null) return null;
    return Session.fromJson(data as Map<String, dynamic>);
  }

  /// Submit student verification (GPS + Wi-Fi + BLE).
  Future<Map<String, dynamic>> verifyAttendance({
    required String studentId,
    required String subjectId,
    required double lat,
    required double lng,
    String? wifiBssid,
    String? bleUuid,
    String? bleMajor,
    String? bleMinor,
    List<int>? rssiSamples,
  }) async {
    await ensureCsrfToken();
    final res = await postForm('/verify_physical.php', {
      'student_id': studentId,
      'subject_id': subjectId,
      'lat': lat.toString(),
      'lng': lng.toString(),
      if (wifiBssid != null) 'wifi_bssid': wifiBssid,
      if (bleUuid != null) 'ble_uuid': bleUuid,
      if (bleMajor != null) 'ble_major': bleMajor,
      if (bleMinor != null) 'ble_minor': bleMinor,
      if (rssiSamples != null)
        'rssi_samples': jsonEncode(rssiSamples),
    });
    return {
      'statusCode': res.statusCode,
      'body': res.body,
    };
  }
}
