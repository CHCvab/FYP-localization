<?php
include "connection.php";
require_once "includes/rf_helpers.php";

if (session_status() === PHP_SESSION_NONE) {
    session_start();
}

$subject_id     = $_POST['subject_id'] ?? '';
$lat            = $_POST['lat'] ?? '';
$lng            = $_POST['lng'] ?? '';
$radius         = intval($_POST['radius'] ?? 100);
$wifi_bssid     = normalizeBssid($_POST['wifi_bssid'] ?? null);
$ble_uuid       = normalizeUuid($_POST['ble_uuid'] ?? null);
$ble_major      = $_POST['ble_major'] ?? null;
$ble_minor      = $_POST['ble_minor'] ?? null;
$tx_power       = $_POST['tx_power'] ?? null;
$rssi_threshold = intval($_POST['rssi_threshold'] ?? -70);

if ($radius < 20)  $radius = 20;
if ($radius > 500) $radius = 500;

if ($subject_id === '' || $lat === '' || $lng === '') {
    echo "Missing data.";
    exit();
}
if (!csrf_check($_POST['csrf_token'] ?? '')) {
    echo "Invalid CSRF token.";
    exit();
}
if (!isset($_SESSION['role']) || !in_array($_SESSION['role'], ['lecturer', 'admin'], true)) {
    echo "Unauthorized: lecturer or admin only.";
    exit();
}

$conn->begin_transaction();
try {
    /* hardware signature profile (classroom_code = subject_id) */
    $res = db_exec(
        "INSERT INTO classroom_hardware_signatures
         (classroom_code, classroom_name, latitude, longitude, geofence_radius, wifi_bssid, ble_uuid, ble_major, ble_minor, tx_power, rssi_threshold)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON DUPLICATE KEY UPDATE
         classroom_name = VALUES(classroom_name),
         latitude = VALUES(latitude),
         longitude = VALUES(longitude),
         geofence_radius = VALUES(geofence_radius),
         wifi_bssid = VALUES(wifi_bssid),
         ble_uuid = VALUES(ble_uuid),
         ble_major = VALUES(ble_major),
         ble_minor = VALUES(ble_minor),
         tx_power = VALUES(tx_power),
         rssi_threshold = VALUES(rssi_threshold)",
        [$subject_id, $subject_id, (float)$lat, (float)$lng, $radius, $wifi_bssid, $ble_uuid, $ble_major, $ble_minor, $tx_power, $rssi_threshold],
        "ssddissssii"
    );
    if (!$res['ok']) {
        throw new Exception("insert failed: " . $conn->error);
    }
    $classroomId = $res['insert_id'];

    /* Store multiple RSSI points recorded during registration to map coverage. */
    $rssiPoints = json_decode($_POST['rssi_points'] ?? '[]', true);
    if (is_array($rssiPoints)) {
        foreach ($rssiPoints as $point) {
            db_exec(
                "INSERT INTO classroom_rssi_points
                 (classroom_id, rssi, source_type, source_id, latitude, longitude)
                 VALUES (?, ?, ?, ?, ?, ?)",
                [
                    $classroomId,
                    (int)($point['rssi'] ?? 0),
                    $point['source_type'] ?? 'ble',
                    $point['source_id'] ?? null,
                    (float)($point['latitude'] ?? 0),
                    (float)($point['longitude'] ?? 0),
                ],
                "isisdd"
            );
        }
    }

    $conn->commit();
} catch (Throwable $e) {
    $conn->rollback();
    echo "Save failed: " . $e->getMessage();
    exit();
}

echo "Location saved (radius: {$radius}m).";
?>
