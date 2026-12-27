<?php
/* API to open / close attendance sessions tied to a subject + classroom. */
require_once "connection.php";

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
    if (!isset($_SESSION['role']) || !in_array($_SESSION['role'], ['lecturer', 'admin'], true)) {
        jsonResp(['error' => 'Unauthorized: lecturer or admin only'], 403);
    }
    $classroom_id = (int)($p['classroom_id'] ?? 0);
    $subject_id   = $p['subject_id'] ?? '';
    $lecturer_id  = $p['lecturer_id'] ?? ($_SESSION['name'] ?? null);
    if (!$classroom_id || $subject_id === '') {
        jsonResp(['error' => 'classroom_id and subject_id required'], 400);
    }

    if ($action === 'open') {
        $conn->begin_transaction();
        try {
            // Lock existing open rows for this subject to prevent concurrent opens.
            // Use raw prepare+execute (not db_select) so the lock persists until commit.
            $lockStmt = $conn->prepare("SELECT id FROM attendance_sessions WHERE subject_id = ? AND session_status = 'OPEN' FOR UPDATE");
            if ($lockStmt === false) {
                throw new Exception("prepare failed: " . $conn->error);
            }
            $lockStmt->bind_param("s", $subject_id);
            $lockStmt->execute();
            $lockStmt->fetch();
            // only one open session per subject at a time
            $res = db_exec("UPDATE attendance_sessions SET session_status='CLOSED' WHERE subject_id = ? AND session_status='OPEN'", [$subject_id], "s");
            if (!$res['ok']) {
                throw new Exception("update failed: " . $conn->error);
            }
            $res = db_exec(
                "INSERT INTO attendance_sessions (classroom_id, subject_id, session_status, started_at, lecturer_id)
                 VALUES (?, ?, 'OPEN', NOW(), ?)",
                [$classroom_id, $subject_id, $lecturer_id], "sss"
            );
            if (!$res['ok']) {
                throw new Exception("insert failed: " . $conn->error);
            }
            $conn->commit();
            $lockStmt->close();
            jsonResp(['ok' => true, 'id' => $res['insert_id'], 'status' => 'OPEN']);
        } catch (Throwable $e) {
            if ($lockStmt) {
                $lockStmt->close();
            }
            $conn->rollback();
            jsonResp(['error' => 'Failed to open session: ' . $e->getMessage()], 500);
        }
    } else {
        $conn->begin_transaction();
        try {
            $lockStmt = $conn->prepare("SELECT id FROM attendance_sessions WHERE subject_id = ? AND session_status = 'OPEN' FOR UPDATE");
            if ($lockStmt === false) {
                throw new Exception("prepare failed: " . $conn->error);
            }
            $lockStmt->bind_param("s", $subject_id);
            $lockStmt->execute();
            $lockStmt->fetch();
            $res = db_exec("UPDATE attendance_sessions SET session_status='CLOSED' WHERE subject_id = ? AND session_status='OPEN'", [$subject_id], "s");
            if (!$res['ok']) {
                throw new Exception("update failed: " . $conn->error);
            }
            $conn->commit();
            $lockStmt->close();
            jsonResp(['ok' => $res['ok'], 'status' => 'CLOSED']);
        } catch (Throwable $e) {
            if ($lockStmt) {
                $lockStmt->close();
            }
            $conn->rollback();
            jsonResp(['error' => 'Failed to close session: ' . $e->getMessage()], 500);
        }
    }
}

if ($method === 'GET' && $action === 'active') {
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
