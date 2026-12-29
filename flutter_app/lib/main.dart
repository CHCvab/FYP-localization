import 'package:attendance_flutter/screens/admin/register_classroom.dart';
import 'package:attendance_flutter/screens/student/scan_qr.dart';
import 'package:attendance_flutter/screens/login_page.dart';
import 'package:flutter/material.dart';

const Color kPrimaryBlue = Color(0xFF2563EB);
const Color kPrimaryBlueDark = Color(0xFF1D4ED8);
const Color kCardBg = Color(0xFFF6FAFF);
const Color kBorderColor = Color(0xFFDCE6F5);
const Color kTextDark = Color(0xFF10254D);
const Color kTextMuted = Color(0xFF6B7C9F);

void main() {
  runApp(const AttendanceApp());
}

class AttendanceApp extends StatelessWidget {
  const AttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Attendance Hybrid',
      theme: ThemeData(
        primaryColor: kPrimaryBlue,
        colorScheme: ColorScheme.fromSeed(seedColor: kPrimaryBlue),
        scaffoldBackgroundColor: const Color(0xFFEEF5FF),
      ),
      home: const LoginScreen(),
      routes: {
        '/login': (context) => const LoginScreen(),
        '/admin/register': (context) => const RegisterClassroomScreen(),
        '/student/scan': (context) => const ScanQrScreen(),
      },
    );
  }
}
