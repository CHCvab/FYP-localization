<?php
/* Hybrid physical verification: GPS geofence + Wi-Fi BSSID + BLE iBeacon.
   Facial recognition is intentionally NOT part of this flow (handled elsewhere). */
include "connection.php";
require_once "includes/rf_helpers.php";

date_default_timezone_set("Asia/Kuala_Lumpur");
header("Content-Type: text/plain; charset=utf-8");

$image        = $_POST['image'] ?? '';
$student_id   = $_POST['student_id'] ?? '';
$subject_id   = $_POST['subject_id'] ?? '';
$lat          = $_POST['lat'] ?? '';
$lng          = $_POST['lng'] ?? '';
$wifi_bssid   = $_POST['wifi_bssid'] ?? '';
$ble_uuid     = $_POST['ble_uuid'] ?? '';
$ble_major    = $_POST['ble_major'] ?? '';
$ble_minor    = $_POST['ble_minor'] ?? '';
$rssi_samples = $_POST['rssi_samples'] ?? ''; // JSON array of RSSI numbers

/* =========================
   VALIDATION
   ========================= */
if ($lat === '' || $lng === '') {
    exit("Location not detected.");
}
if ($image === '') {
    exit("No image.");
}
if ($student_id === '') {
    exit("Student ID required.");
}
if (!csrf_check($_POST['csrf_token'] ?? '')) {
    exit("Invalid CSRF token.");
}

$enrolled = db_select("SELECT 1 FROM student_subject WHERE student_id = ? AND subject_id = ? LIMIT 1", [$student_id, $subject_id], "ss");
if (!$enrolled || $enrolled->num_rows === 0) {
    exit("You are not enrolled in this subject.");
}

/* =========================
   TIMETABLE TIME WINDOW
   ========================= */
$res = db_select(
    "SELECT start_time, end_time FROM timetable WHERE subject_id = ? AND class_date = CURDATE() LIMIT 1",
    [$subject_id], "s"
);
if (!$res || $res->num_rows === 0) {
    exit("No timetable found for today.");
}
$time_row = $res->fetch_assoc();
$today = date("Y-m-d");
$now   = strtotime(date("Y-m-d H:i:s"));
$start = strtotime($today . " " . $time_row['start_time']);
$end   = strtotime($today . " " . $time_row['end_time']);
if ($now < $start || $now > $end) {
    exit("QR Code expired. Attendance only allowed during class time.");
}

/* =========================
   ACTIVE OPEN SESSION + CLASSROOM SIGNATURE
   ========================= */
$session = db_select(
    "SELECT s.id AS session_id, s.classroom_id, s.subject_id,
            c.classroom_code, c.classroom_name, c.latitude, c.longitude, c.geofence_radius,
            c.wifi_bssid, c.ble_uuid, c.ble_major, c.ble_minor, c.tx_power, c.rssi_threshold
     FROM attendance_sessions s
     JOIN classroom_hardware_signatures c ON s.classroom_id = c.id
     WHERE s.subject_id = ? AND s.session_status = 'OPEN'
     ORDER BY s.started_at DESC LIMIT 1",
    [$subject_id], "s"
);
if (!$session || $session->num_rows === 0) {
    exit("No active attendance session for this subject. Ask your lecturer to open a session first.");
}
$cls = $session->fetch_assoc();
$session_id = (int)$cls['session_id'];

/* =========================
   GPS GEOFENCE
   ========================= */
$classroom_lat   = (float)$cls['latitude'];
$classroom_lng   = (float)$cls['longitude'];
$geofence_radius = (int)($cls['geofence_radius'] ?? 100);
$gps_distance    = haversineDistance((float)$lat, (float)$lng, $classroom_lat, $classroom_lng);
$gps_in_radius   = $gps_distance <= $geofence_radius;

/* =========================
   WI-FI BSSID MATCH (constant-time compare)
   ========================= */
$expected_bssid = normalizeBssid($cls['wifi_bssid'] ?? null);
$client_bssid   = normalizeBssid($wifi_bssid);
$wifi_match     = 0;
$has_expected_wifi = $expected_bssid !== null;
if ($has_expected_wifi && $client_bssid !== null) {
    $wifi_match = hash_equals($expected_bssid, $client_bssid) ? 1 : 0;
}

/* =========================
   BLE iBEACON MATCH + KALMAN-RSSI vs THRESHOLD
   ========================= */
$expected_uuid   = normalizeUuid($cls['ble_uuid'] ?? null);
$expected_major  = $cls['ble_major'] ?? null;
$expected_minor  = $cls['ble_minor'] ?? null;
$rssi_threshold  = (int)($cls['rssi_threshold'] ?? -70);
$has_expected_ble = $expected_uuid !== null;

$raw_rssi     = null;
$filtered_rssi = null;
$ble_match    = 0;

$rssi_array = [];
$decoded = json_decode($rssi_samples, true);
if (is_array($decoded)) {
    $rssi_array = array_values(array_filter($decoded, fn($v) => is_numeric($v)));
}
if ($rssi_array) {
    $kf = kalmanFilter1D($rssi_array);
    $raw_rssi     = $kf['raw_rssi'];
    $filtered_rssi = $kf['filtered_rssi'];
}

if ($has_expected_ble) {
    $id_match = ($expected_uuid !== null && normalizeUuid($ble_uuid) === $expected_uuid)
             && ($expected_major === null || $expected_major === '' || (string)$expected_major === (string)$ble_major)
             && ($expected_minor === null || $expected_minor === '' || (string)$expected_minor === (string)$ble_minor);
    $rssi_ok = $filtered_rssi !== null && $filtered_rssi >= $rssi_threshold;
    $ble_match = ($id_match && $rssi_ok) ? 1 : 0;
}

/* =========================
   SPOOF DETERMINATION
   GPS is the primary geofence, BLE is fine-grained proximity.
   Wi-Fi BSSID is coarse classroom identification only — not a spoof determinant.
   ========================= */
$spoof_status = 'CLEAN';

if (!$gps_in_radius) {
    $spoof_status = 'ROOM_BOUNDARY_EXCEEDED';
} elseif ($has_expected_ble && !$ble_match) {
    $spoof_status = 'ROOM_BOUNDARY_EXCEEDED';
}
// Wi-Fi match is recorded for audit only; mismatch does not reject.

/* Reject spoofed attempts before any DB write */
if ($spoof_status !== 'CLEAN') {
    exit("Attendance rejected: possible spoofing detected ($spoof_status).");
}

/* =========================
   SAVE CAPTURED IMAGE (before DB transaction so a failed write prevents attendance)
   ========================= */
if (!is_dir("uploads_physical")) {
    mkdir("uploads_physical", 0777, true);
}
$image_b64 = $_POST['image'] ?? '';
if (strlen($image_b64) > 5 * 1024 * 1024) {
    exit("Image too large.");
}
$safe_id = preg_replace('/[^a-zA-Z0-9_-]/', '_', $student_id);
$image_b64 = str_replace("data:image/jpeg;base64,", "", $image_b64);
$image_b64 = str_replace(" ", "+", $image_b64);
$raw = base64_decode($image_b64);
if ($raw === false) {
    exit("Invalid image data.");
}
$filename = $safe_id . "_" . date("Ymd_His") . "_" . bin2hex(random_bytes(8)) . ".jpg";
$final_filename = "uploads_physical/" . $filename;
if (file_put_contents($final_filename, $raw) === false) {
    exit("Image save failed.");
}

/* =========================
   INSERT ATTENDANCE (transaction, all RF audit columns, mode='Physical')
   ========================= */
$conn->begin_transaction();
try {
    /* Prevent duplicate attendance for the same session under concurrency.
       Use raw prepare so FOR UPDATE lock persists until commit. */
    $dupLock = $conn->prepare("SELECT 1 FROM attendance WHERE student_id = ? AND subject_id = ? AND session_id = ? LIMIT 1 FOR UPDATE");
    if ($dupLock === false) {
        throw new Exception("prepare failed: " . $conn->error);
    }
    $dupLock->bind_param("ssi", $student_id, $subject_id, $session_id);
    if (!$dupLock->execute()) {
        throw new Exception("execute failed: " . $dupLock->error);
    }
    $dupRes = $dupLock->get_result();
    if ($dupRes && $dupRes->num_rows > 0) {
        $dupLock->close();
        $conn->rollback();
        if (file_exists($final_filename)) {
            unlink($final_filename);
        }
        exit("Attendance already taken for this session.");
    }
    $dupLock->close();

    $current_time = date("H:i:s");
    $stmt = $conn->prepare(
        "INSERT INTO attendance
         (student_id, subject_id, attend_date, attend_time, status, mode, session_id,
          gps_distance, wifi_match, ble_match, raw_rssi, filtered_rssi, spoof_status, face_accuracy)
         VALUES (?, ?, CURDATE(), ?, 'Present', 'Physical', ?, ?, ?, ?, ?, ?, ?, NULL)"
    );
    if ($stmt === false) {
        throw new Exception("prepare failed: " . $conn->error);
    }
    $stmt->bind_param("sssidiiids",
        $student_id, $subject_id, $current_time, $session_id,
        $gps_distance, $wifi_match, $ble_match, $raw_rssi, $filtered_rssi, $spoof_status
    );
    if (!$stmt->execute()) {
        throw new Exception("execute failed: " . $stmt->error);
    }
    $stmt->close();
    $conn->commit();
} catch (Throwable $e) {
    $conn->rollback();
    if (file_exists($final_filename)) {
        unlink($final_filename);
    }
    exit("Attendance record failed: " . $e->getMessage());
    }

/* =========================
   SUCCESS
   ========================= */
echo "Attendance Success (Physical/Hybrid)\n";
echo "Student ID: $student_id\n";
echo "Session ID: $session_id\n";
echo "Distance: " . round($gps_distance, 2) . " m / radius $geofence_radius m\n";
echo "Wi-Fi coarse ID: " . ($wifi_match ? 'match' : 'no match') . "\n";
echo "BLE match: " . ($ble_match ? 'yes' : 'no') .
     " (filtered RSSI: " . ($filtered_rssi ?? 'n/a') . ", threshold: $rssi_threshold)\n";
echo "Spoof status: $spoof_status\n";
exit();
?>
