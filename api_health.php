<?php
/* Health check endpoint for the Flutter admin app.
   Reports server and database status as JSON. Requires authentication. */
include "connection.php";

if (session_status() === PHP_SESSION_NONE) {
    session_start();
}
if (!isset($_SESSION['role']) || !in_array($_SESSION['role'], ['lecturer', 'admin', 'student'], true)) {
    header("Content-Type: application/json");
    http_response_code(403);
    echo json_encode(["error" => "Unauthorized."]);
    exit();
}

header("Content-Type: application/json");

$report = ["server" => true, "database" => false];

/* Database: run a trivial query to confirm the connection is alive. */
$res = db_select("SELECT 1 AS ok");
if ($res !== false && $res->num_rows > 0) {
    $report["database"] = true;
}

echo json_encode($report);
exit();
