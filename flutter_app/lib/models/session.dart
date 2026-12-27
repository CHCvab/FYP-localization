/// Active attendance session joined with its classroom hardware signature.
import 'package:attendance_flutter/models/classroom.dart';

class Session {
  final int id;
  final int classroomId;
  final String subjectId;
  final String sessionStatus;
  final Classroom classroom;

  Session({
    required this.id,
    required this.classroomId,
    required this.subjectId,
    required this.sessionStatus,
    required this.classroom,
  });

  factory Session.fromJson(Map<String, dynamic> json) {
    return Session(
      id: int.tryParse(json['id'].toString()) ?? 0,
      classroomId: int.tryParse(json['classroom_id'].toString()) ?? 0,
      subjectId: json['subject_id'] ?? '',
      sessionStatus: json['session_status'] ?? '',
      classroom: Classroom.fromJson(json),
    );
  }
}
