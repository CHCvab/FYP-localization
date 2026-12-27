<?php
include "connection.php";
date_default_timezone_set("Asia/Kuala_Lumpur");

$image      = $_POST['image']      ?? '';
$student_id = $_POST['student_id'] ?? '';
$subject_id = $_POST['subject_id'] ?? '';
$date       = $_POST['date']       ?? '';
$time       = $_POST['time']       ?? '';

if ($image == '') {
    exit("No image.");
}
if ($student_id == '') {
    exit("Student ID required.");
}
if (!csrf_check($_POST['csrf_token'] ?? '')) {
    exit("Invalid CSRF token.");
}

/* =========================
   ENROLLMENT CHECK
========================= */
$enrolled = db_select("SELECT 1 FROM student_subject WHERE student_id = ? AND subject_id = ? LIMIT 1", [$student_id, $subject_id], "ss");
if (!$enrolled || $enrolled->num_rows === 0) {
    exit("You are not enrolled in this subject.");
}

/* =========================
   TIME VALIDATION CHECK
   (prepared statement, no SQL injection)
========================= */
$res = db_select(
    "SELECT start_time, end_time FROM timetable WHERE subject_id = ? AND class_date = CURDATE() LIMIT 1",
    [$subject_id], "s"
);
if (!$res || $res->num_rows === 0) {
    exit("No timetable found for today.");
}
$row   = $res->fetch_assoc();
$today = date("Y-m-d");
$now   = strtotime(date("Y-m-d H:i:s"));
$start = strtotime($today . " " . $row['start_time']);
$end   = strtotime($today . " " . $row['end_time']);
if ($now < $start || $now > $end) {
    exit("QR Code expired. Attendance only allowed during class time.");
}

/* =========================
   DUPLICATE CHECK (per day, face-recognition path uses date not session)
========================= */
$dup = db_select("SELECT 1 FROM attendance WHERE student_id = ? AND subject_id = ? AND attend_date = CURDATE() LIMIT 1", [$student_id, $subject_id], "ss");
if ($dup && $dup->num_rows > 0) {
    exit("Attendance already taken for today.");
}

/* =========================
   CALL FLASK FACE API
   POST image + student_id + subject_id + date
   Returns JSON: { status, message, student_id, score }
   PHP inserts the attendance record; the API only does face matching.
========================= */
$api_url = getenv('FACE_API_URL') ?: 'http://127.0.0.1:5001/verify';

$ch = curl_init($api_url);
curl_setopt($ch, CURLOPT_POST,           true);
curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
curl_setopt($ch, CURLOPT_TIMEOUT,        30);
curl_setopt($ch, CURLOPT_POSTFIELDS, [
    "image"      => $image,
    "student_id" => $student_id,
    "subject_id" => $subject_id,
    "date"       => $date,
]);

$response = curl_exec($ch);
$curl_err  = curl_error($ch);
curl_close($ch);

if ($curl_err || !$response) {
    exit("Face API unavailable. Please try again.");
}

$data   = json_decode($response, true);
$status = strtoupper($data['status'] ?? '');
$face_accuracy = $data['score'] ?? 0;
$face_accuracy = round($face_accuracy * 100, 2);

/* =========================
   HANDLE API RESULT
========================= */

switch ($status) {

    case 'UNKNOWN':
        exit("Face not recognized.");

    case 'NOT_LIVE':
        exit("Liveness check failed.");

    case 'ALREADY':
        exit("Attendance already taken.");

    case 'NOT_ENROLLED':
        exit("
        <div style='color:red;font-weight:bold'>
        You are not enrolled in this subject.
        </div>
        ");

    case 'ERROR':
        exit($data['message'] ?? "An error occurred. Please try again.");

    case 'SUCCESS':
        /* PHP inserts the attendance record (single writer, consistent with verify_physical.php) */
        $conn->begin_transaction();
        try {
            $current_time = date("H:i:s");
            $stmt = $conn->prepare(
                "INSERT INTO attendance
                 (student_id, subject_id, attend_date, attend_time, status, mode, session_id,
                  gps_distance, wifi_match, ble_match, raw_rssi, filtered_rssi, spoof_status, face_accuracy)
                 VALUES (?, ?, CURDATE(), ?, 'Present', 'Face', NULL, NULL, NULL, NULL, NULL, NULL, 'CLEAN', ?)"
            );
            if ($stmt === false) {
                throw new Exception("prepare failed: " . $conn->error);
            }
            $stmt->bind_param("ssids", $student_id, $subject_id, $current_time, $face_accuracy);
            if (!$stmt->execute()) {
                throw new Exception("execute failed: " . $stmt->error);
            }
            $stmt->close();
            $conn->commit();
        } catch (Throwable $e) {
            $conn->rollback();
            exit("Attendance record failed: " . $e->getMessage());
        }
        echo "Attendance Success: " .
        htmlspecialchars($student_id).
        "<br>Face Accuracy: " . $face_accuracy . "%";
        exit();

    default:
        exit("Unexpected response. Please try again.");
}
?>
