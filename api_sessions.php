<?php
/* API to open / close attendance sessions tied to a subject + classroom. */
require_once "connection.php";
require_once "includes/session_helpers.php";

if (session_status() === PHP_SESSION_NONE) {
    session_start();
}

header("Content-Type: application/json");

$method = $_SERVER['REQUEST_METHOD'];
$action = $_GET['action'] ?? '';

function jsonResp($data, $code = 200) {
    http_response_code($code);
    echo json_encode($data);
    exit;
}

if ($method === 'POST' && in_array($action, ['open', 'close'], true)) {
    $p = json_decode(file_get_contents('php://input'), true) ?: $_POST;
    csrf_check($p['csrf_token'] ?? $_POST['csrf_token'] ?? '') or jsonResp(['error' => 'Invalid CSRF token'], 403);
    $classroom_id = (int)($p['classroom_id'] ?? 0);
    $subject_id   = $p['subject_id'] ?? '';
    $lecturer_id  = $_SESSION['id'] ?? null; // Lecturer ID from authenticated session, not request body
    if (!$classroom_id || $subject_id === '' || $lecturer_id === null) {
        jsonResp(['error' => 'classroom_id and subject_id required'], 400);
    }

    if ($action === 'open') {
        $result = open_session($conn, $classroom_id, $subject_id, $lecturer_id);
        if ($result['ok']) {
            jsonResp(['ok' => true, 'id' => $result['id'], 'status' => 'OPEN']);
        } else {
            jsonResp(['error' => 'Failed to open session: ' . $result['error']], 500);
        }
    } else {
        $result = close_session($conn, $subject_id);
        if ($result['ok']) {
            jsonResp(['ok' => true, 'status' => 'CLOSED']);
        } else {
            jsonResp(['error' => 'Failed to close session: ' . $result['error']], 500);
        }
    }
}

if ($method === 'GET' && $action === 'active') {
    if (session_status() === PHP_SESSION_NONE) {
        session_start();
    }
    if (!isset($_SESSION['role']) || !in_array($_SESSION['role'], ['lecturer', 'admin', 'student'], true)) {
        jsonResp(['error' => 'Unauthorized.'], 403);
    }
    $subject_id = $_GET['subject_id'] ?? '';
    $res = db_select(
        "SELECT s.id AS session_id, s.classroom_id, s.subject_id, s.session_status, s.started_at, s.lecturer_id,
                c.classroom_code, c.classroom_name, c.latitude, c.longitude, c.geofence_radius,
                c.wifi_bssid, c.ble_uuid, c.ble_major, c.ble_minor, c.tx_power, c.rssi_threshold
         FROM attendance_sessions s
         JOIN classroom_hardware_signatures c ON s.classroom_id = c.id
         WHERE s.subject_id = ? AND s.session_status = 'OPEN'
         ORDER BY s.started_at DESC LIMIT 1",
        [$subject_id], "s"
    );
    jsonResp($res ? ($res->fetch_assoc() ?: null) : null);
}

jsonResp(['error' => 'Not found'], 404);
?>
