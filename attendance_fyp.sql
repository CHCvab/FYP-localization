-- phpMyAdmin SQL Dump
-- version 5.2.1
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1
-- Generation Time: Jun 17, 2026 at 05:50 PM
-- Server version: 10.4.32-MariaDB
-- PHP Version: 8.2.12

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Database: `attendance_fyp`
--

-- --------------------------------------------------------

--
-- Table structure for table `attendance`
-- (extended with RF audit columns for hybrid GPS + Wi-Fi BSSID + BLE verification)
--

CREATE TABLE `attendance` (
  `id` int(11) NOT NULL,
  `student_id` varchar(20) DEFAULT NULL,
  `subject_id` varchar(30) NOT NULL,
  `attend_date` date NOT NULL,
  `attend_time` time NOT NULL,
  `status` varchar(20) NOT NULL DEFAULT 'Present',
  `mode` varchar(20) NOT NULL,
  `face_accuracy` decimal(5,2) DEFAULT NULL,
  `session_id` int(11) DEFAULT NULL,
  `gps_distance` decimal(10,2) DEFAULT NULL,
  `wifi_match` tinyint(1) DEFAULT NULL,
  `ble_match` tinyint(1) DEFAULT NULL,
  `raw_rssi` int(11) DEFAULT NULL,
  `filtered_rssi` decimal(10,2) DEFAULT NULL,
  `spoof_status` varchar(30) DEFAULT 'CLEAN'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Table structure for table `classroom_hardware_signatures`
-- Each registered classroom's hardware profile (GPS + Wi-Fi BSSID + BLE iBeacon)
--

CREATE TABLE `classroom_hardware_signatures` (
  `id` int(11) NOT NULL,
  `classroom_code` varchar(50) NOT NULL,
  `classroom_name` varchar(100) NOT NULL,
  `latitude` double DEFAULT NULL,
  `longitude` double DEFAULT NULL,
  `geofence_radius` int(11) DEFAULT NULL,
  `wifi_bssid` varchar(17) DEFAULT NULL,
  `ble_uuid` varchar(36) DEFAULT NULL,
  `ble_major` varchar(10) DEFAULT NULL,
  `ble_minor` varchar(10) DEFAULT NULL,
  `tx_power` int(11) DEFAULT NULL,
  `rssi_threshold` int(11) DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Table structure for table `attendance_sessions`
-- Tracks open/close state per session
--

CREATE TABLE `attendance_sessions` (
  `id` int(11) NOT NULL,
  `classroom_id` int(11) NOT NULL,
  `subject_id` varchar(30) NOT NULL,
  `session_status` enum('OPEN','CLOSED') NOT NULL DEFAULT 'CLOSED',
  `started_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `lecturer_id` varchar(30) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `lecturers`
--

CREATE TABLE `lecturers` (
  `id` int(11) NOT NULL,
  `lecturer_id` varchar(30) NOT NULL,
  `faculty` varchar(100) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Table structure for table `students`
--

CREATE TABLE `students` (
  `id` int(11) NOT NULL,
  `student_id` varchar(30) NOT NULL,
  `faculty` varchar(100) DEFAULT NULL,
  `batch` varchar(50) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Table structure for table `student_subject`
--

CREATE TABLE `student_subject` (
  `id` int(11) NOT NULL,
  `student_id` varchar(50) DEFAULT NULL,
  `subject_id` varchar(50) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Table structure for table `subjects`
--

CREATE TABLE `subjects` (
  `id` int(11) NOT NULL,
  `subject_id` varchar(30) NOT NULL,
  `subject_name` varchar(100) NOT NULL,
  `faculty` varchar(100) NOT NULL,
  `lecturer` varchar(100) NOT NULL,
  `total_student_enroll` int(11) DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Table structure for table `timetable`
--

CREATE TABLE `timetable` (
  `id` int(11) NOT NULL,
  `subject_id` varchar(30) NOT NULL,
  `class_date` date NOT NULL,
  `start_time` time NOT NULL,
  `end_time` time NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Table structure for table `users`
--

CREATE TABLE `users` (
  `id` int(11) NOT NULL,
  `name` varchar(100) NOT NULL,
  `email` varchar(100) DEFAULT NULL,
  `phone` varchar(20) DEFAULT NULL,
  `address` text DEFAULT NULL,
  `password` varchar(100) NOT NULL,
  `role` enum('admin','student','lecturer') NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Indexes for table `attendance`
--

ALTER TABLE `attendance`
  ADD PRIMARY KEY (`id`),
  ADD KEY `student_id` (`student_id`),
  ADD KEY `subject_id` (`subject_id`),
  ADD KEY `session_id` (`session_id`),
  ADD UNIQUE KEY `unique_student_session` (`student_id`,`subject_id`,`session_id`);

--
-- Indexes for table `classroom_hardware_signatures`
--

ALTER TABLE `classroom_hardware_signatures`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `classroom_code` (`classroom_code`);

--
-- Table structure for table `classroom_rssi_points`
-- Multiple RSSI readings recorded during classroom registration to map
-- the effective coverage range / box of the classroom hardware.

CREATE TABLE `classroom_rssi_points` (
  `id` int(11) NOT NULL,
  `classroom_id` int(11) NOT NULL,
  `rssi` int(11) DEFAULT NULL,
  `source_type` enum('wifi','ble') DEFAULT NULL,
  `source_id` varchar(100) DEFAULT NULL,
  `latitude` double DEFAULT NULL,
  `longitude` double DEFAULT NULL,
  `recorded_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- Indexes for table `classroom_rssi_points`

ALTER TABLE `classroom_rssi_points`
  ADD PRIMARY KEY (`id`),
  ADD KEY `classroom_id` (`classroom_id`);

-- AUTO_INCREMENT for dumped tables

ALTER TABLE `classroom_rssi_points`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;

-- Constraints for dumped tables

ALTER TABLE `classroom_rssi_points`
  ADD CONSTRAINT `classroom_rssi_points_ibfk_1` FOREIGN KEY (`classroom_id`) REFERENCES `classroom_hardware_signatures` (`id`) ON DELETE CASCADE;


-- Indexes for table `attendance_sessions`
--

ALTER TABLE `attendance_sessions`
  ADD PRIMARY KEY (`id`),
  ADD KEY `classroom_id` (`classroom_id`),
  ADD KEY `subject_id` (`subject_id`);




--
-- Indexes for table `lecturers`
--

ALTER TABLE `lecturers`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `lecturer_id` (`lecturer_id`);

--
-- Indexes for table `students`
--

ALTER TABLE `students`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `student_id` (`student_id`);

--
-- Indexes for table `student_subject`
--

ALTER TABLE `student_subject`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `student_subject_unique` (`student_id`, `subject_id`);

--
-- Indexes for table `subjects`
--

ALTER TABLE `subjects`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `subject_id` (`subject_id`);

--
-- Indexes for table `timetable`
--

ALTER TABLE `timetable`
  ADD PRIMARY KEY (`id`),
  ADD KEY `subject_id` (`subject_id`);

--
-- Indexes for table `users`
--

ALTER TABLE `users`
  ADD PRIMARY KEY (`id`);

-- --------------------------------------------------------

--
-- AUTO_INCREMENT for dumped tables
--

ALTER TABLE `attendance`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=269;

ALTER TABLE `classroom_hardware_signatures`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;

ALTER TABLE `attendance_sessions`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;



ALTER TABLE `student_subject`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=53;

ALTER TABLE `subjects`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=8;

ALTER TABLE `timetable`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=202;

ALTER TABLE `users`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=22;

-- --------------------------------------------------------

--
-- Constraints for dumped tables
--

ALTER TABLE `attendance`
  ADD CONSTRAINT `attendance_ibfk_1` FOREIGN KEY (`session_id`) REFERENCES `attendance_sessions` (`id`) ON DELETE SET NULL,
  ADD CONSTRAINT `attendance_ibfk_2` FOREIGN KEY (`subject_id`) REFERENCES `subjects` (`subject_id`) ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE `attendance_sessions`
  ADD CONSTRAINT `attendance_sessions_ibfk_1` FOREIGN KEY (`classroom_id`) REFERENCES `classroom_hardware_signatures` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `attendance_sessions_ibfk_2` FOREIGN KEY (`subject_id`) REFERENCES `subjects` (`subject_id`) ON DELETE CASCADE ON UPDATE CASCADE;


ALTER TABLE `lecturers`
  ADD CONSTRAINT `lecturers_ibfk_1` FOREIGN KEY (`id`) REFERENCES `users` (`id`) ON DELETE CASCADE;

ALTER TABLE `students`
  ADD CONSTRAINT `students_ibfk_1` FOREIGN KEY (`id`) REFERENCES `users` (`id`) ON DELETE CASCADE;

ALTER TABLE `timetable`
  ADD CONSTRAINT `timetable_ibfk_1` FOREIGN KEY (`subject_id`) REFERENCES `subjects` (`subject_id`) ON DELETE CASCADE ON UPDATE CASCADE;

COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
