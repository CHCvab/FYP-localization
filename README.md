# Dual-Modality Attendance System

A web-based attendance system that verifies students through **four independent checks** before logging attendance: face recognition, a rotating QR code, GPS geofencing, and a live anti-spoofing challenge. Built as a Final Year Project at Multimedia University (MMU).

## Why

Traditional attendance methods — sign-in sheets, RFID cards, and static QR codes — can be faked, shared, or submitted from anywhere. This system requires a student to prove **who they are** (face match), **where they are** (GPS), **a currently valid QR token** (anti-forwarding), and **that they are physically present right now** (liveness check) — all from a single smartphone, with no extra hardware.

## Features

- **Hybrid Localization Verification** — GPS geofencing + Wi-Fi BSSID + BLE iBeacon RSSI as a verification factor before logging attendance
- **Dynamic QR Code** — lecturer's QR token rotates every 10 seconds (HMAC-SHA256-based), with a 30-second scan window to prevent screenshot forwarding
- **GPS Geofencing** — Haversine distance check between the student's location and a configurable classroom centre point (100–500 m radius)
- **Wi-Fi BSSID + BLE iBeacon** — hardware signature cross-check against registered classroom profile, with Kalman-filtered RSSI
- **Role-Based Dashboards** — separate student, lecturer, and admin views with real-time attendance records
- **Duplicate Rejection** — prevents the same student from being logged twice for one session

## Tech Stack

- **Frontend:** HTML, CSS, JavaScript, Geolocation API, camera capture
- **Backend:** PHP (Apache via XAMPP)
- **Database:** MySQL
- **QR Code Generation:** [phpqrcode](https://sourceforge.net/projects/phpqrcode/)
- **Flutter Client:** GPS + Wi-Fi BSSID + BLE iBeacon scanning (Android primary)

## System Architecture

The system runs on a three-tier architecture:

- **Presentation Tier** — mobile browser or Flutter app handles the QR scanner, geolocation, and Wi-Fi/BLE scanning UI
- **Business Logic Tier** — PHP/Apache validates QR tokens, timetable/time windows, GPS distance, Wi-Fi BSSID, and BLE RSSI
- **Data Tier** — MySQL stores users, students, lecturers, subjects, timetables, classroom hardware signatures, attendance sessions, and attendance records

## Setup

### Prerequisites
- XAMPP (Apache + MySQL + PHP 8)

- A webcam-enabled device with a modern mobile browser (web) or Android device (Flutter)

### 1. Clone the repository
```bash
git clone https://github.com/<your-username>/<repo-name>.git
```

### 2. Set up the database
Create a MySQL database named `attendance_fyp` and import `attendance_fyp.sql`, which contains the schema for `users`, `students`, `lecturers`, `subjects`, `student_subject`, `timetable`, `classroom_hardware_signatures`, `attendance_sessions`, and `attendance`.

```bash
mysql -u root -p attendance_fyp < attendance_fyp.sql
```

### 3. Configure the database connection
Update `connection.php` with your MySQL credentials if different from the defaults:
```php
$host = "localhost";
$user = "root";
$pass = "";
$db   = "attendance_fyp";
$port = 3306;
```

### 4. Install Python dependencies

Not required — face recognition is handled by a separate external service, not included in this repository.

### 5. Run the Flutter client

```bash
cd flutter_app
flutter pub get
flutter build apk --release
```

### 6. Run the PHP application
Place the project folder inside your XAMPP `htdocs` directory, start Apache and MySQL, then access the app via `http://localhost/<project-folder>/login.php` (or via an ngrok HTTPS tunnel for camera/geolocation access on mobile browsers, since these APIs require a secure context).

#### Server IP for phone testing
If your PC's Wi-Fi IP is fixed (manual IPv4 config), use it so the Flutter app and mobile browsers can reach the backend:

- **PC server IP (example):** `http://192.168.0.216/attendance_fyp/`
- **Flutter base URL:** set in `flutter_app/lib/services/api_service.dart` (`baseUrl` default: `http://192.168.0.216/attendance_fyp`)
- **Login credentials:** User ID `1`, Password `password123`

To set a manual IPv4 on your PC (Windows): Settings → Network & Internet → Wi-Fi/Ethernet → Hardware properties → IP assignment → Manual → IPv4: On. Use an address outside your router's DHCP range (e.g. `192.168.0.216`), subnet mask `255.255.255.0`, gateway `192.168.0.1`.

## Usage Flow

1. Lecturer registers a classroom (GPS + Wi-Fi BSSID + BLE iBeacon hardware profile)
2. Lecturer opens an attendance session for a subject
3. Student scans the QR code within the valid window
4. Student captures GPS, Wi-Fi BSSID, and BLE RSSI, then submits for verification
5. The system verifies GPS geofence, Wi-Fi BSSID, and BLE proximity before logging attendance

## Known Limitations

- Indoor GPS readings are less accurate than outdoor readings (signal attenuation/reflection through walls and roofs); classroom centre coordinates should be entered manually via Google Maps rather than captured indoors
- No server-side validation currently prevents a modified/jailbroken device from spoofing browser-reported GPS coordinates
- Tested primarily on Android; Safari/iOS location permission handling needs further work
- BLE and Wi-Fi scanning are Android-only in the Flutter build; iOS falls back to manual entry

## Future Work

- Acoustic liveness sensing (AFace-style)
- Wi-Fi access-point cross-validation for stronger location proof
- Repeated GPS readings to reduce single-reading anomalies
- Resolving Safari/iOS geolocation permission issues

## Author

**Cheng Theng Ler**
Faculty of Information Science and Technology, Multimedia University
Supervised by Ms. Sharifah Noor Masidayu binti Sayed Ismail

## License

This project was developed for academic purposes as part of a Final Year Project.
