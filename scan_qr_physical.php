<?php
if (session_status() === PHP_SESSION_NONE) {
    session_start();
}
include "connection.php";
date_default_timezone_set("Asia/Kuala_Lumpur");

$subject_id = $_GET['subject_id'] ?? '';
$date       = $_GET['date'] ?? '';
$time       = $_GET['time'] ?? '';
$token      = $_GET['token'] ?? '';

if($subject_id == ''){
    die("
    <h2 style='text-align:center;margin-top:50px'>
    Invalid QR Code</h2>");
}

/* =========================
   TOKEN CHECK (QR expiry)
========================= */
$current_slot = floor(time()/10);
$qr_salt = getenv('QR_TOKEN_SALT') ?: 'attendance_fyp_qr_salt';
$v1 = hash_hmac('sha256', (string)$current_slot, $qr_salt);
$v2 = hash_hmac('sha256', (string)($current_slot-1), $qr_salt);
$v3 = hash_hmac('sha256', (string)($current_slot+1), $qr_salt);

if($token !== $v1 && $token !== $v2 && $token !== $v3){
    die("
    <h2 style='text-align:center;margin-top:50px'>
    QR Expired. Scan Again.</h2>");
}

/* =========================
   CLASS CHECK (FIXED)
   USE TODAY DATE (IMPORTANT)
========================= */
$res = db_select("
SELECT start_time,end_time
FROM timetable
WHERE subject_id=?
AND class_date = CURDATE()
LIMIT 1
", [$subject_id], "s");

if($date != '' && $date != date("Y-m-d")){
    die("
    <h2 style='text-align:center;margin-top:50px'>
    This QR code is not for today.
    </h2>
    ");
}

$row = $res->fetch_assoc();

/* =========================
   TIME CHECK (FULL DATETIME)
========================= */
$current_datetime = date("Y-m-d H:i:s");

$today = date("Y-m-d");

$start_datetime = $today . " " . $row['start_time'];
$end_datetime   = $today . " " . $row['end_time'];

$now   = strtotime($current_datetime);
$start = strtotime($start_datetime);
$end   = strtotime($end_datetime);

/* DEBUG (optional remove later) */
// echo "NOW: $current_datetime <br> START: $start_datetime <br> END: $end_datetime"; exit();

if($now < $start || $now > $end){
    echo "<h2 style='text-align:center;margin-top:50px'>
    Attendance only during class time<br>
    Allowed: {$row['start_time']} - {$row['end_time']}
    </h2>";
    exit();
}

/* =========================
   MOBILE DEVICE CHECK
========================= */

$user_agent = $_SERVER['HTTP_USER_AGENT'];

$is_mobile =
preg_match(
    '/Android|iPhone|iPad|iPod|Opera Mini|IEMobile|Mobile/i',
    $user_agent
);

if(!$is_mobile){

    echo "
    <div style='
        font-family:Arial;
        text-align:center;
        margin-top:80px;
    '>

    <h2>Please scan QR using mobile phone</h2>

    <p>
    Camera attendance is only allowed on mobile device.
    </p>

    </div>
    ";

    exit();

}


/* =========================
   GO CAMERA PAGE
   Set a short-lived session gate so mobile_physical.php
   can confirm this visit came from a real QR scan,
   not a bookmarked/forwarded URL.
========================= */
$_SESSION['qr_gate_physical_' . $subject_id] = time();

header("Location: mobile_physical.php?subject_id=$subject_id&date=$today&time=$time");
exit();
?>