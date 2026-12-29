<?php
// Suppress all errors/warnings to prevent HTML output breaking JSON
error_reporting(0);
ini_set('display_errors', 0);
ob_start();

/* Return the current CSRF token for mobile / SPA clients.
   Flutter can call this once after login, then send csrf_token
   with every state-changing request to api_classrooms.php / api_sessions.php. */
include "connection.php";

header("Content-Type: application/json");

if (session_status() === PHP_SESSION_NONE) {
    session_start();
}

if (empty($_SESSION['csrf_token'])) {
    $_SESSION['csrf_token'] = bin2hex(random_bytes(32));
}

echo json_encode(["csrf_token" => $_SESSION['csrf_token']]);
exit();