import 'package:supabase_flutter/supabase_flutter.dart';

class DatabaseService {
  static final _supabase = Supabase.instance.client;

  // --- UPDATED: saveStudent ---
  // Now accepts all 6 fields
  static Future<void> saveStudent({
    required String studentId,
    required String studentName,
    required String parentName,
    required String studentEmail,
    required String parentPhone,
    required String studentAddress,
  }) async {
    await _supabase.from('students').upsert({
      'student_id': studentId,
      'student_name': studentName,
      'parent_name': parentName,
      'student_email': studentEmail,     // new
      'parent_phone': parentPhone,       // new
      'student_address': studentAddress, // new
    });
  }

  // Get last attendance status and toggle
  static Future<String> toggleAttendanceStatus(String studentId) async {
    final lastLog = await _supabase
        .from('attendance_log')
        .select('status')
        .eq('student_id', studentId)
        .order('timestamp', ascending: false)
        .limit(1);
        
    final lastStatus = lastLog.isNotEmpty 
        ? lastLog.first['status'] as String 
        : 'OFF BUS';
        
    final newStatus = lastStatus == 'ON BUS' ? 'OFF BUS' : 'ON BUS';
    
    return newStatus;
  }

  // Log attendance
  static Future<void> logAttendance({
    required String studentId,
    required String status,
    required String readData,
  }) async {
    await _supabase.from('attendance_log').insert({
      'student_id': studentId,
      'status': status,
      'read_data': readData,
    });
  }
}