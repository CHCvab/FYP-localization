<?php
/* CRUD API for lecturer classroom hardware signatures (GPS + Wi-Fi BSSID + BLE iBeacon). */
require_once "connection.php";
require_once "includes/rf_helpers.php";

header("Content-Type: application/json");

$method = $_SERVER['REQUEST_METHOD'];
$action = $_GET['action'] ?? '';

function jsonResp($data, $code = 200) {
    http_response_code($code);
    echo json_encode($data);
    exit;
}

/* ---- list / read one ---- */
if ($method === 'GET' && in_array($action, ['list', ''], true)) {
    if (session_status() === PHP_SESSION_NONE) {
        session_start();
    }
    if (!isset($_SESSION['role']) || !in_array($_SESSION['role'], ['lecturer', 'admin'], true)) {
        jsonResp(['error' => 'Unauthorized: lecturer or admin only.'], 403);
    }
    $classroom_id = $_GET['classroom_id'] ?? null;
    if ($classroom_id !== null) {
        $res = db_select("SELECT * FROM classroom_hardware_signatures WHERE id = ?", [(int)$classroom_id], "i");
        jsonResp($res ? ($res->fetch_assoc() ?: null) : null);
    }
    $offset = (int)($_GET['offset'] ?? 0);
    $limit  = (int)($_GET['limit'] ?? 100);
    if ($limit < 1)  $limit = 1;
    if ($limit > 500) $limit = 500;
    // Lecturers can only see their own classrooms; admins see all
    if ($_SESSION['role'] === 'lecturer') {
        $lecturerName = $_SESSION['name'] ?? '';
        $res = db_select(
            "SELECT c.* FROM classroom_hardware_signatures c
             JOIN subjects s ON c.classroom_code = s.subject_id
             WHERE s.lecturer = ?
             ORDER BY c.created_at DESC LIMIT ? OFFSET ?",
            [$lecturerName, $limit, $offset], "sii"
        );
    } else {
        $res = db_select("SELECT * FROM classroom_hardware_signatures ORDER BY created_at DESC LIMIT ? OFFSET ?", [$limit, $offset], "ii");
    }
    jsonResp($res ? $res->fetch_all(MYSQLI_ASSOC) : []);
}

/* ---- create ---- */
if ($method === 'POST' && $action === 'create') {
    $p = json_decode(file_get_contents('php://input'), true) ?: $_POST;
    csrf_check($p['csrf_token'] ?? $_POST['csrf_token'] ?? '') or jsonResp(['error' => 'Invalid CSRF token'], 403);
    foreach (['classroom_code', 'classroom_name'] as $f) {
        if (empty($p[$f] ?? '')) {
            jsonResp(['error' => "$f required"], 400);
        }
    }
    $vals = [
        $p['classroom_code'], $p['classroom_name'],
        (float)($p['latitude'] ?? 0), (float)($p['longitude'] ?? 0),
        (int)($p['geofence_radius'] ?? 100),
        normalizeBssid($p['wifi_bssid'] ?? null),
        normalizeUuid($p['ble_uuid'] ?? null),
        $p['ble_major'] ?? null, $p['ble_minor'] ?? null,
        $p['tx_power'] ?? null, (int)($p['rssi_threshold'] ?? -70),
    ];
    $res = db_exec(
        "INSERT INTO classroom_hardware_signatures
         (classroom_code,classroom_name,latitude,longitude,geofence_radius,wifi_bssid,ble_uuid,ble_major,ble_minor,tx_power,rssi_threshold)
         VALUES (?,?,?,?,?,?,?,?,?,?,?)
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
        $vals, "ssddissssii"
    );
    if (!$res['ok']) {
        jsonResp(['error' => 'insert failed'], 500);
    }
    $classroomId = $res['insert_id'];

    /* Store multiple RSSI points recorded during registration to map coverage. */
    $rssiPoints = json_decode($p['rssi_points'] ?? '[]', true);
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

    jsonResp(['ok' => true, 'id' => $classroomId]);
}

/* ---- update ---- */
if ($method === 'PUT' && $action === 'update') {
    $p = json_decode(file_get_contents('php://input'), true) ?: $_POST;
    csrf_check($p['csrf_token'] ?? $_POST['csrf_token'] ?? '') or jsonResp(['error' => 'Invalid CSRF token'], 403);
    $id = (int)($p['id'] ?? 0);
    $allowed = ['classroom_name','latitude','longitude','geofence_radius','wifi_bssid','ble_uuid','ble_major','ble_minor','tx_power','rssi_threshold'];
    $typeMap = [
        'classroom_name' => 's',
        'latitude' => 'd',
        'longitude' => 'd',
        'geofence_radius' => 'i',
        'wifi_bssid' => 's',
        'ble_uuid' => 's',
        'ble_major' => 's',
        'ble_minor' => 's',
        'tx_power' => 'i',
        'rssi_threshold' => 'i',
    ];
    $sets = []; $vals = []; $types = '';
    foreach ($allowed as $f) {
        if (array_key_exists($f, $p)) {
            $sets[] = "$f = ?";
            $vals[] = $f === 'wifi_bssid' ? normalizeBssid($p[$f]) : ($f === 'ble_uuid' ? normalizeUuid($p[$f]) : $p[$f]);
            $types .= $typeMap[$f];
        }
    }
    if (!$id || empty($sets)) {
        jsonResp(['error' => 'id and at least one field required'], 400);
    }
    // Lecturers can only update classrooms they own (via subject lecturer).
    if ($_SESSION['role'] === 'lecturer') {
        $lecturerName = $_SESSION['name'] ?? '';
        $own = db_select(
            "SELECT 1 FROM classroom_hardware_signatures c
             JOIN subjects s ON c.classroom_code = s.subject_id
             WHERE c.id = ? AND s.lecturer = ? LIMIT 1",
            [$id, $lecturerName], "is"
        );
        if (!$own || $own->num_rows === 0) {
            jsonResp(['error' => 'Unauthorized: you do not own this classroom.'], 403);
        }
    }
    $vals[] = $id;
    $types .= 'i';
    $res = db_exec("UPDATE classroom_hardware_signatures SET " . implode(',', $sets) . " WHERE id = ?", $vals, $types);
    jsonResp(['ok' => $res['ok']]);
}

/* ---- delete ---- */
if ($method === 'DELETE' && $action === 'delete') {
    $p = json_decode(file_get_contents('php://input'), true) ?: $_POST;
    csrf_check($p['csrf_token'] ?? $_POST['csrf_token'] ?? '') or jsonResp(['error' => 'Invalid CSRF token'], 403);
    $id = (int)($p['id'] ?? 0);
    // Lecturers can only delete classrooms they own (via subject lecturer).
    if ($_SESSION['role'] === 'lecturer') {
        $lecturerName = $_SESSION['name'] ?? '';
        $own = db_select(
            "SELECT 1 FROM classroom_hardware_signatures c
             JOIN subjects s ON c.classroom_code = s.subject_id
             WHERE c.id = ? AND s.lecturer = ? LIMIT 1",
            [$id, $lecturerName], "is"
        );
        if (!$own || $own->num_rows === 0) {
            jsonResp(['error' => 'Unauthorized: you do not own this classroom.'], 403);
        }
    }
    $res = db_exec("DELETE FROM classroom_hardware_signatures WHERE id = ?", [$id], "i");
    jsonResp(['ok' => $res['ok']]);
}

jsonResp(['error' => 'Not found'], 404);
?>
