<?php
$host = getenv('DB_HOST') ?: 'localhost';
$user = getenv('DB_USER') ?: 'root';
$pass = getenv('DB_PASS') ?: '';
$db   = getenv('DB_NAME') ?: 'attendance_fyp';
$port = getenv('DB_PORT') ?: 3306;

$conn = new mysqli($host, $user, $pass, $db, $port);

if ($conn->connect_error) {
    die("Connection Failed: " . $conn->connect_error);
}

$conn->set_charset("utf8");

/* =========================
   PREPARED-STATEMENT WRAPPERS
   Replace interpolated $conn->query calls to prevent SQL injection.
   $types: "s" string, "i" int, "d" double, "b" blob
   ========================= */
function db_select($sql, $params = [], $types = "") {
    global $conn;
    $stmt = $conn->prepare($sql);
    if ($stmt === false) {
        return false;
    }
    if ($params) {
        $stmt->bind_param($types, ...$params);
    }
    if (!$stmt->execute()) {
        $stmt->close();
        return false;
    }
    $res = $stmt->get_result();
    $stmt->close();
    return $res;
}

function db_exec($sql, $params = [], $types = "") {
    global $conn;
    $stmt = $conn->prepare($sql);
    if ($stmt === false) {
        return false;
    }
    if ($params) {
        $stmt->bind_param($types, ...$params);
    }
    $ok = $stmt->execute();
    $affected = $stmt->affected_rows;
    $insertId = $stmt->insert_id;
    $stmt->close();
    return ["ok" => (bool)$ok, "affected_rows" => $affected, "insert_id" => $insertId];
}

/* =========================
   CSRF PROTECTION
   ========================= */
function csrf_token() {
    if (session_status() === PHP_SESSION_NONE) {
        session_start();
    }
    if (empty($_SESSION['csrf_token'])) {
        $_SESSION['csrf_token'] = bin2hex(random_bytes(32));
    }
    return $_SESSION['csrf_token'];
}

function csrf_input() {
    return '<input type="hidden" name="csrf_token" value="' . htmlspecialchars(csrf_token(), ENT_QUOTES) . '">';
}

function csrf_check($token = null) {
    if (session_status() === PHP_SESSION_NONE) {
        session_start();
    }
    $token = $token ?? ($_POST['csrf_token'] ?? '');
    return isset($_SESSION['csrf_token']) && hash_equals($_SESSION['csrf_token'], $token);
}

/* =========================
   LOGIN RATE LIMITING
   5 failures per 15 min per username+IP, stored in failed_logins.json
   ========================= */
function failedLoginsPath() {
    $dir = __DIR__ . '/../data';
    if (!is_dir($dir)) {
        @mkdir($dir, 0755, true);
    }
    return $dir . '/failed_logins.json';
}

function _failedLoginsLock() {
    $lockFile = failedLoginsPath() . '.lock';
    $fp = fopen($lockFile, 'c+');
    if ($fp === false) {
        return false;
    }
    if (!flock($fp, LOCK_EX)) {
        fclose($fp);
        return false;
    }
    return $fp;
}

function _failedLoginsUnlock($fp) {
    if ($fp !== false) {
        flock($fp, LOCK_UN);
        fclose($fp);
    }
}

function record_failed_login($username, $ip) {
    $file = failedLoginsPath();
    $fp = _failedLoginsLock();
    $data = [];
    if (file_exists($file)) {
        $data = json_decode(file_get_contents($file), true) ?: [];
    }
    $key = strtolower((string)$username) . '|' . (string)$ip;
    $now = time();
    if (!isset($data[$key])) {
        $data[$key] = ['count' => 0, 'first_fail' => $now];
    }
    if ($now - (int)($data[$key]['first_fail'] ?? $now) > 900) {
        $data[$key] = ['count' => 0, 'first_fail' => $now];
    }
    $data[$key]['count'] = (int)($data[$key]['count'] ?? 0) + 1;
    $data[$key]['last_fail'] = $now;

    /* Prune entries older than 15 min to keep the file bounded */
    $cutoff = $now - 900;
    foreach ($data as $k => $v) {
        if ((int)($v['last_fail'] ?? 0) < $cutoff) {
            unset($data[$k]);
        }
    }

    file_put_contents($file, json_encode($data), LOCK_EX);
    _failedLoginsUnlock($fp);
}

function clear_failed_login($username, $ip) {
    $file = failedLoginsPath();
    if (!file_exists($file)) {
        return;
    }
    $fp = _failedLoginsLock();
    $data = json_decode(file_get_contents($file), true) ?: [];
    unset($data[strtolower((string)$username) . '|' . (string)$ip]);

    /* Prune entries older than 15 min to keep the file bounded */
    $cutoff = time() - 900;
    foreach ($data as $k => $v) {
        if ((int)($v['last_fail'] ?? 0) < $cutoff) {
            unset($data[$k]);
        }
    }

    file_put_contents($file, json_encode($data), LOCK_EX);
    _failedLoginsUnlock($fp);
}

function is_login_rate_limited($username, $ip) {
    $file = failedLoginsPath();
    $fp = _failedLoginsLock();
    if (!file_exists($file)) {
        _failedLoginsUnlock($fp);
        return false;
    }
    $data = json_decode(file_get_contents($file), true) ?: [];
    $key = strtolower((string)$username) . '|' . (string)$ip;
    if (!isset($data[$key])) {
        _failedLoginsUnlock($fp);
        return false;
    }
    $now = time();
    if ($now - (int)($data[$key]['first_fail'] ?? $now) > 900) {
        _failedLoginsUnlock($fp);
        return false;
    }
    $limited = ((int)($data[$key]['count'] ?? 0) >= 5);
    _failedLoginsUnlock($fp);
    return $limited;
}
?>
