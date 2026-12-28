// Basic Flutter widget test: verifies the app builds without crashing.

import 'package:flutter_test/flutter_test.dart';

import 'package:attendance_flutter/main.dart';

void main() {
  testWidgets('Attendance app builds smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const AttendanceApp());

    // Verify the role picker screen is shown.
    expect(find.text('Select Role'), findsOneWidget);
  });
}
