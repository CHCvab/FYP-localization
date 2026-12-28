<?php
/* Shared session open/close logic.
   Extracted to avoid duplication between api_sessions.php
   and physical_attendance.php (near-copies that must change together). */

function open_session($conn, $classroom_id, $subject_id, $lecturer_id) {
    $conn->begin_transaction();
    try {
        /* Only the lecturer who teaches the subject can open a session */
        $own = $conn->prepare("SELECT 1 FROM subjects WHERE subject_id = ? AND lecturer = ? LIMIT 1");
        if ($own === false) {
            throw new Exception("prepare failed: " . $conn->error);
        }
        $own->bind_param("ss", $subject_id, $lecturer_id);
        $own->execute();
        $ownRes = $own->get_result();
        if (!$ownRes || $ownRes->num_rows === 0) {
            $own->close();
            throw new Exception("You are not the lecturer for this subject.");
        }
        $own->close();

        // Lock existing open rows for this subject to prevent concurrent opens.
        // Use raw prepare+execute (not db_select) so the lock persists until commit.
        $lockStmt = $conn->prepare("SELECT id FROM attendance_sessions WHERE subject_id = ? AND session_status = 'OPEN' FOR UPDATE");
        if ($lockStmt === false) {
            throw new Exception("prepare failed: " . $conn->error);
        }
        $lockStmt->bind_param("s", $subject_id);
        $lockStmt->execute();
        $lockStmt->fetch();

        // Close any existing open session for this subject.
        $res = db_exec("UPDATE attendance_sessions SET session_status='CLOSED' WHERE subject_id = ? AND session_status='OPEN'", [$subject_id], "s");
        if (!$res['ok']) {
            throw new Exception("update failed: " . $conn->error);
        }

        // Insert the new open session.
        $res = db_exec(
            "INSERT INTO attendance_sessions
             (classroom_id, subject_id, session_status, started_at, lecturer_id)
             VALUES (?, ?, 'OPEN', NOW(), ?)",
            [$classroom_id, $subject_id, $lecturer_id], "iss"
        );
        if (!$res['ok']) {
            throw new Exception("insert failed: " . $conn->error);
        }

        $conn->commit();
        $lockStmt->close();
        return ['ok' => true, 'id' => $res['insert_id']];
    } catch (Throwable $e) {
        if ($lockStmt) {
            $lockStmt->close();
        }
        $conn->rollback();
        return ['ok' => false, 'error' => $e->getMessage()];
    }
}

function close_session($conn, $subject_id) {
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
        return ['ok' => $res['ok']];
    } catch (Throwable $e) {
        if ($lockStmt) {
            $lockStmt->close();
        }
        $conn->rollback();
        return ['ok' => false, 'error' => $e->getMessage()];
    }
}
