<?php
declare(strict_types=1);

/* =========================
   HYBRID INDOOR LOCALIZATION HELPERS
   GPS geofence + Wi-Fi BSSID + BLE iBeacon
   ========================= */

/* Haversine great-circle distance in meters between two lat/lng points. */
function haversineDistance(float $lat1, float $lon1, float $lat2, float $lon2): float {
    $earth = 6371000.0;
    $dLat  = deg2rad($lat2 - $lat1);
    $dLon  = deg2rad($lon2 - $lon1);
    $a     = sin($dLat / 2) * sin($dLat / 2)
           + cos(deg2rad($lat1)) * cos(deg2rad($lat2)) * sin($dLon / 2) * sin($dLon / 2);
    return $earth * 2 * atan2(sqrt($a), sqrt(1 - $a));
}

/*
 * 1D Kalman filter over an array of RSSI samples.
 * Returns ['raw'=>[...], 'filtered'=>[...], 'raw_rssi'=>int|null, 'filtered_rssi'=>float|null]
 */
function kalmanFilter1D(array $samples, float $processVariance = 0.01, float $measurementVariance = 0.1): array {
    $x = 0.0; // state estimate
    $p = 1.0; // error covariance
    $raw = [];
    $filtered = [];
    foreach ($samples as $rssi) {
        $r = (float)$rssi;
        // predict
        $p = $p + $processVariance;
        // update
        $k = $p / ($p + $measurementVariance);
        $x = $x + $k * ($r - $x);
        $p = (1.0 - $k) * $p;
        $raw[] = (int)$r;
        $filtered[] = (float)$x;
    }
    return [
        'raw'         => $raw,
        'filtered'    => $filtered,
        'raw_rssi'    => count($raw)    ? (int) end($raw)    : null,
        'filtered_rssi' => count($filtered) ? (float) end($filtered) : null,
    ];
}

/* Normalize a Wi-Fi BSSID to lowercase hex without separators. */
function normalizeBssid(?string $bssid): ?string {
    if ($bssid === null || $bssid === '') {
        return null;
    }
    return strtolower(preg_replace('/[^0-9a-fA-F]/', '', $bssid));
}

/* Normalize a BLE UUID to lowercase (hyphens preserved). */
function normalizeUuid(?string $uuid): ?string {
    if ($uuid === null || $uuid === '') {
        return null;
    }
    return strtolower(preg_replace('/[^0-9a-fA-F-]/', '', $uuid));
}
?>
