import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../services/api_service.dart';

/// Login screen — authenticates against the PHP backend.
/// Server decides validity and role-based destination.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _idCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _api = ApiService();
  bool _loading = false;

  Future<void> _login(BuildContext context) async {
    final id = _idCtrl.text.trim();
    final pw = _pwCtrl.text.trim();
    if (id.isEmpty || pw.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter User ID and Password')),
      );
      return;
    }
    setState(() => _loading = true);

    try {
      final res = await _api.login(id: id, password: pw);
      final status = res['statusCode'] as int?;

      if (!mounted) return;
      setState(() => _loading = false);

      if (res['success'] == true) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_id', res['user_id']?.toString() ?? id);
        await prefs.setString('user_name', res['name'] ?? '');
        await prefs.setString('user_role', res['role'] ?? '');
        await prefs.setBool('is_logged_in', true);

        // Server decides the destination by role.
        if (!mounted) return;
        final role = res['role'] as String?;
        switch (role) {
          case 'student':
            Navigator.pushReplacementNamed(context, '/student/scan');
            break;
          case 'lecturer':
            Navigator.pushReplacementNamed(context, '/lecturer');
            break;
          case 'admin':
          default:
            Navigator.pushReplacementNamed(context, '/admin/register');
            break;
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['error'] ?? 'Login failed (HTTP $status)'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Login error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF5FF),
      body: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/images/logo_mmu.png',
                  width: 200,
                ),
                const SizedBox(height: 24),
                const Text(
                  'Log In',
                  style: TextStyle(
                    fontSize: 32,
                    color: kTextDark,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _idCtrl,
                  decoration: InputDecoration(
                    labelText: 'User ID',
                    labelStyle: const TextStyle(color: kTextMuted),
                    filled: true,
                    fillColor: kCardBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: const BorderSide(color: kBorderColor, width: 2),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: const BorderSide(color: kBorderColor, width: 2),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: const BorderSide(color: kPrimaryBlue, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _pwCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    labelStyle: const TextStyle(color: kTextMuted),
                    filled: true,
                    fillColor: kCardBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: const BorderSide(color: kBorderColor, width: 2),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: const BorderSide(color: kBorderColor, width: 2),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: const BorderSide(color: kPrimaryBlue, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _loading ? null : () => _login(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimaryBlue,
                      foregroundColor: Colors.white,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                      elevation: 0,
                    ),
                    child: _loading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Log In',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 20),
                TextButton(
                  onPressed: () {
                    Navigator.pushReplacementNamed(context, '/login-role');
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: kPrimaryBlue,
                  ),
                  child: const Text('Role Picker'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
