<?php
require_once "../connection.php";
require_once "../includes/rf_helpers.php";

$pass = 0;
$fail = 0;

function test($name, $condition) {
    global $pass, $fail;
    if ($condition) {
        $pass++;
        echo "PASS: $name\n";
    } else {
        $fail++;
        echo "FAIL: $name\n";
    }
}

/* Haversine distance: two identical points = 0 meters */
test("haversine same point = 0m",
    abs(haversineDistance(3.1390, 101.6869, 3.1390, 101.6869)) < 0.01);

/* Haversine distance: ~111 km per degree of latitude at equator */
$d = haversineDistance(0.0, 0.0, 1.0, 0.0);
test("haversine 1 deg lat ≈ 111 km", $d > 110000 && $d < 112000);

/* Haversine distance: just below radius boundary */
$classroomLat = 3.1390;
$classroomLng = 101.6869;
$radius = 100; // meters
// ~50 meters north ≈ 0.00045 deg
$d50 = haversineDistance($classroomLat, $classroomLng, $classroomLat + 0.00045, $classroomLng);
test("haversine 50m <= radius 100m", $d50 <= $radius);

// ~150 meters north ≈ 0.00135 deg
$d150 = haversineDistance($classroomLat, $classroomLng, $classroomLat + 0.00135, $classroomLng);
test("haversine 150m > radius 100m", $d150 > $radius);

/* Kalman filter: constant value converges to that value */
$samples = [ -70, -70, -70, -70, -70 ];
$kf = kalmanFilter1D($samples);
test("kalman constant converges", abs($kf['filtered_rssi'] - (-70)) < 0.5);

/* Kalman filter: empty array returns null */
$kfEmpty = kalmanFilter1D([]);
test("kalman empty returns null", $kfEmpty['raw_rssi'] === null && $kfEmpty['filtered_rssi'] === null);

/* normalizeBssid: uppercase with colons becomes lowercase no separators */
test("normalizeBssid uppercase", normalizeBssid("AA:BB:CC:DD:EE:FF") === "aabbccddeeff");

/* normalizeBssid: null returns null */
test("normalizeBssid null", normalizeBssid(null) === null);

/* normalizeBssid: empty string returns null */
test("normalizeBssid empty", normalizeBssid("") === null);

/* normalizeUuid: mixed case with hyphens stays lowercase with hyphens */
test("normalizeUuid mixed case", normalizeUuid("E2C5-6DB5-DFFB-48D2-B060-D0F5A71096E0") === "e2c5-6db5-dffb-48d2-b060-d0f5a71096e0");

/* normalizeUuid: null returns null */
test("normalizeUuid null", normalizeUuid(null) === null);

echo "\n$pass passed, $fail failed\n";
exit($fail > 0 ? 1 : 0);