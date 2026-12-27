/// Hardware profile of a registered classroom (from classroom_hardware_signatures).
class Classroom {
  final int id;
  final String classroomCode;
  final String classroomName;
  final double latitude;
  final double longitude;
  final int geofenceRadius;
  final String? wifiBssid;
  final String? bleUuid;
  final String? bleMajor;
  final String? bleMinor;
  final int? txPower;
  final int? rssiThreshold;

  Classroom({
    required this.id,
    required this.classroomCode,
    required this.classroomName,
    required this.latitude,
    required this.longitude,
    required this.geofenceRadius,
    this.wifiBssid,
    this.bleUuid,
    this.bleMajor,
    this.bleMinor,
    this.txPower,
    this.rssiThreshold,
  });

  factory Classroom.fromJson(Map<String, dynamic> json) {
    return Classroom(
      id: int.tryParse(json['id'].toString()) ?? 0,
      classroomCode: json['classroom_code'] ?? '',
      classroomName: json['classroom_name'] ?? '',
      latitude: double.tryParse(json['latitude'].toString()) ?? 0.0,
      longitude: double.tryParse(json['longitude'].toString()) ?? 0.0,
      geofenceRadius: int.tryParse(json['geofence_radius'].toString()) ?? 100,
      wifiBssid: json['wifi_bssid'],
      bleUuid: json['ble_uuid'],
      bleMajor: json['ble_major'],
      bleMinor: json['ble_minor'],
      txPower: int.tryParse(json['tx_power'].toString()),
      rssiThreshold: int.tryParse(json['rssi_threshold'].toString()),
    );
  }
}
