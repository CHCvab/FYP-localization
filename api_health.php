<?php
/* Health check endpoint for the Flutter admin app.
   Reports server and database status as JSON. */
include "connection.php";

header("Content-Type: application/json");

$report = ["server" => true, "database" => false];

/* Database: run a trivial query to confirm the connection is alive. */
$res = db_select("SELECT 1 AS ok");
if ($res !== false && $res->num_rows > 0) {
    $report["database"] = true;
}

echo json_encode($report);
exit();
