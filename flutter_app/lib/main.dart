import 'package:attendance_flutter/screens/admin/register_classroom.dart';
import 'package:attendance_flutter/screens/student/scan_qr.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const AttendanceApp());
}

class AttendanceApp extends StatelessWidget {
  const AttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Attendance Hybrid',
      theme: ThemeData(primarySwatch: Colors.blue),
      // Role is stored after login; here we show a simple role picker for the FYP.
      home: const RolePicker(),
      routes: {
        '/admin/register': (context) => const RegisterClassroomScreen(),
        '/student/scan': (context) => const ScanQrScreen(),
      },
    );
  }
}

class RolePicker extends StatefulWidget {
  const RolePicker({super.key});

  @override
  State<RolePicker> createState() => _RolePickerState();
}

class _RolePickerState extends State<RolePicker> {
  Future<void> _setRole(String role) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_role', role);
    if (!mounted) return;
    if (role == 'admin') {
      Navigator.pushReplacementNamed(context, '/admin/register');
    } else {
      Navigator.pushReplacementNamed(context, '/student/scan');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Select Role')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ElevatedButton.icon(
              onPressed: () => _setRole('admin'),
              icon: const Icon(Icons.admin_panel_settings),
              label: const Text('Admin (register classroom)'),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _setRole('student'),
              icon: const Icon(Icons.person),
              label: const Text('Student (scan QR & verify)'),
            ),
          ],
        ),
      ),
    );
  }
}
