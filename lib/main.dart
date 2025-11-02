// lib/main.dart
import 'dart:typed_data';
import 'dart:io' show Platform;
import 'dart:convert' show utf8;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';

// --- SUPABASE CONFIGURATION ---
// ⚠️ ACTION REQUIRED: REPLACE with your actual Supabase URL and Anon Key
const String supabaseUrl = 'https://dknsgxmjaqpswmfwdhip.supabase.co';
const String supabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImRrbnNneG1qYXFwc3dtZndkaGlwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjE3NDkyODgsImV4cCI6MjA3NzMyNTI4OH0.uSTQzvRRvqrDosCVgrnMWwGdwpahlfAvliX_M72ozqs';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  runApp(const MyApp());
}

final supabase = Supabase.instance.client;

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NFC Bus App',
      theme: ThemeData(
        primarySwatch: Colors.indigo,
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.grey[50],
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // Controllers
  final TextEditingController _studentIdController = TextEditingController();
  final TextEditingController _studentNameController = TextEditingController();
  final TextEditingController _parentNameController = TextEditingController();

  // UI state
  bool _isScanning = false;
  String _statusMessage = 'Ready';
  String _errorMessage = '';

  // Last scan summary
  Map<String, dynamic>? _lastStudent;
  String _lastStatus = '';

  // MIFARE Classic defaults
  final String _mifareKeyHex = 'FFFFFFFFFFFF'; // default key A (hex string)
  static const int _sectorIndex = 1;
  static const int _dataBlockIndex = 4; // block where student ID is stored

  @override
  void initState() {
    super.initState();
    if (!Platform.isAndroid) {
      _statusMessage = 'NFC MIFARE Classic fully supported on Android only.';
      _errorMessage = 'Limited NFC support on this platform.';
    }
  }

  @override
  void dispose() {
    _studentIdController.dispose();
    _studentNameController.dispose();
    _parentNameController.dispose();
    FlutterNfcKit.finish();
    super.dispose();
  }

  // -----------------------------
  // PROVISION: Upsert student table + write to card (NO attendance log)
  // -----------------------------
  Future<void> _provisionCard() async {
    if (!Platform.isAndroid) {
      _showError('Provisioning is supported on Android only.');
      return;
    }
    if (_isScanning) return;

    final studentId = _studentIdController.text.trim();
    final studentName = _studentNameController.text.trim();
    final parentName = _parentNameController.text.trim();

    if (studentId.isEmpty || studentName.isEmpty || parentName.isEmpty) {
      _showError('All fields (ID, Student Name, Parent Name) are required.');
      return;
    }

    // prepare bytes (16-byte block)
    Uint8List studentIdBytes;
    try {
      studentIdBytes = _padStringTo16Bytes(studentId);
    } catch (e) {
      _showError(e.toString());
      return;
    }

    setState(() {
      _isScanning = true;
      _statusMessage = 'Provisioning: please tap the card...';
      _errorMessage = '';
    });

    try {
      // 1. Upsert student into students table (no attendance log here)
      await supabase.from('students').upsert({
        'student_id': studentId,
        'student_name': studentName,
        'parent_name': parentName,
      }, onConflict: 'student_id');

      // 2. Start NFC poll for write
      final NFCTag tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 20),
        readIso14443A: true,
        iosAlertMessage: 'Hold tag near device to provision card',
      );

      if (!tag.type.toString().toLowerCase().contains('mifare')) {
        throw Exception('Tag is not MIFARE Classic. Cannot write.');
      }

      final bool auth = await FlutterNfcKit.authenticateSector<String>(
        _sectorIndex,
        keyA: _mifareKeyHex,
      );

      if (!auth) throw Exception('Authentication failed. Wrong key?');

      await FlutterNfcKit.writeBlock(_dataBlockIndex, studentIdBytes);

      setState(() {
        _statusMessage = 'Provision successful: $studentName';
        _errorMessage = '';
        _studentIdController.clear();
        _studentNameController.clear();
        _parentNameController.clear();
      });

      _showSnack('Card written & student record updated for $studentName');
    } catch (e) {
      _showError('Provisioning error: ${_extractExceptionMessage(e)}');
    } finally {
      setState(() {
        _isScanning = false;
      });
      await FlutterNfcKit.finish();
    }
  }

  // -----------------------------
  // SCAN: Read card, toggle attendance status and log into attendance_log
  // -----------------------------
  Future<void> _readAndToggleAttendance() async {
    if (!Platform.isAndroid) {
      _showError('Scanning is supported on Android only.');
      return;
    }
    if (_isScanning) return;

    setState(() {
      _isScanning = true;
      _statusMessage = 'Scan: tap card to log attendance...';
      _errorMessage = '';
      _lastStudent = null;
      _lastStatus = '';
    });

    try {
      final NFCTag tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 20),
        readIso14443A: true,
        iosAlertMessage: 'Hold tag near device to log attendance',
      );

      if (!tag.type.toString().toLowerCase().contains('mifare')) {
        throw Exception('Not a MIFARE Classic tag.');
      }

      final bool auth = await FlutterNfcKit.authenticateSector<String>(
        _sectorIndex,
        keyA: _mifareKeyHex,
      );

      if (!auth) {
        throw Exception('Authentication failed. Is the key correct?');
      }

      final Uint8List idBytes = await FlutterNfcKit.readBlock(_dataBlockIndex);
      final String studentId = _unpadBytesToString(idBytes);

      if (studentId.isEmpty) {
        throw Exception('Card is empty. Provision the card first.');
      }

      // Fetch student record
      final studentDataResp = await supabase
          .from('students')
          .select()
          .eq('student_id', studentId)
          .maybeSingle();

      if (studentDataResp == null) {
        // Student not found in DB
        setState(() {
          _statusMessage = 'Unknown student ID: $studentId';
          _errorMessage = 'Student not found. Please provision first.';
        });
        return;
      }

      final Map<String, dynamic> studentData =
          Map<String, dynamic>.from(studentDataResp as Map);

      // Fetch last attendance for this student
      final lastLog = await supabase
          .from('attendance_log')
          .select('status')
          .eq('student_id', studentId)
          .order('timestamp', ascending: false)
          .limit(1)
          .maybeSingle();

      final String lastStatus = (lastLog?['status'] as String?) ?? 'OFF BUS';
      final String newStatus = (lastStatus == 'OFF BUS') ? 'ON BUS' : 'OFF BUS';

      // Insert new log row (only in scan flow)
      await supabase.from('attendance_log').insert({
        'student_id': studentId,
        'status': newStatus,
        'read_data': studentData,
      });

      setState(() {
        _lastStudent = studentData;
        _lastStatus = newStatus;
        _statusMessage = 'Logged $newStatus for ${studentData['student_name']}';
        _errorMessage = '';
      });
    } catch (e) {
      _showError('Scanning error: ${_extractExceptionMessage(e)}');
      setState(() {
        _statusMessage = 'Scan failed. Try again.';
      });
    } finally {
      setState(() {
        _isScanning = false;
      });
      await FlutterNfcKit.finish();
    }
  }

  // -----------------------------
  // DELETE student by scanning the card and confirming
  // -----------------------------
  Future<void> _deleteStudentByScan() async {
    if (!Platform.isAndroid) {
      _showError('Delete-by-scan is supported on Android only.');
      return;
    }
    if (_isScanning) return;

    setState(() {
      _isScanning = true;
      _statusMessage = 'Delete: tap card to identify student to delete...';
      _errorMessage = '';
    });

    try {
      final NFCTag tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 20),
        readIso14443A: true,
        iosAlertMessage: 'Hold tag near device to select student for deletion',
      );

      if (!tag.type.toString().toLowerCase().contains('mifare')) {
        throw Exception('Not a MIFARE Classic tag.');
      }

      final bool auth = await FlutterNfcKit.authenticateSector<String>(
        _sectorIndex,
        keyA: _mifareKeyHex,
      );

      if (!auth) throw Exception('Authentication failed. Is the key correct?');

      final Uint8List idBytes = await FlutterNfcKit.readBlock(_dataBlockIndex);
      final String studentId = _unpadBytesToString(idBytes);

      if (studentId.isEmpty) {
        throw Exception('Card is empty. Cannot delete.');
      }

      final studentDataResp = await supabase
          .from('students')
          .select()
          .eq('student_id', studentId)
          .maybeSingle();

      if (studentDataResp == null) {
        _showError('Student ID $studentId not found in database.');
        return;
      }

      final Map<String, dynamic> studentData =
          Map<String, dynamic>.from(studentDataResp as Map);

      // Ask user to confirm deletion
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('Confirm Deletion'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Delete student and ALL attendance history?'),
                const SizedBox(height: 8),
                Text('Name: ${studentData['student_name'] ?? 'N/A'}'),
                Text('ID: $studentId'),
                Text('Parent: ${studentData['parent_name'] ?? 'N/A'}'),
              ],
            ),
            actions: <Widget>[
              TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Delete Permanently'),
              ),
            ],
          );
        },
      );

      if (confirmed != true) {
        setState(() {
          _statusMessage = 'Deletion cancelled.';
        });
        return;
      }

      // Proceed with deletion
      await supabase
          .from('attendance_log')
          .delete()
          .eq('student_id', studentId);
      await supabase.from('students').delete().eq('student_id', studentId);

      setState(() {
        _statusMessage =
            'Deleted student ${studentData['student_name']} ($studentId) and history.';
        _errorMessage = '';
      });

      _showSnack('Deleted ${studentData['student_name']}');
    } catch (e) {
      _showError('Deletion error: ${_extractExceptionMessage(e)}');
      setState(() {
        _statusMessage = 'Deletion failed.';
      });
    } finally {
      setState(() {
        _isScanning = false;
      });
      await FlutterNfcKit.finish();
    }
  }

  // -----------------------------
  // Helper functions
  // -----------------------------
  Uint8List _padStringTo16Bytes(String input) {
    final bytes = utf8.encode(input);
    if (bytes.length > 16) {
      throw Exception('Student ID too long; max 16 characters.');
    }
    final padded = Uint8List(16);
    padded.setRange(0, bytes.length, bytes);
    return padded;
  }

  String _unpadBytesToString(Uint8List bytes) {
    final int idx = bytes.indexOf(0);
    final int end = (idx == -1) ? bytes.length : idx;
    return utf8.decode(bytes.sublist(0, end));
  }

  void _showError(String message) {
    setState(() {
      _errorMessage = message;
    });
    _showSnack(message, isError: true);
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
      duration: const Duration(seconds: 3),
    ));
  }

  String _extractExceptionMessage(dynamic e) {
    try {
      return e.toString().split(':').length > 1 ? e.toString() : e.toString();
    } catch (_) {
      return e.toString();
    }
  }

  // -----------------------------
  // UI build
  // -----------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('NFC Bus Attendance (MIFARE)'),
        backgroundColor: Theme.of(context).primaryColor,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isScanning ? null : _readAndToggleAttendance,
        label: Text(_isScanning ? 'Scanning...' : 'Start Scan'),
        icon: Icon(_isScanning ? Icons.sync : Icons.nfc),
        backgroundColor: _isScanning ? Colors.grey : Colors.green.shade600,
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Scanner Status',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color:
                    _errorMessage.isEmpty ? Colors.green[50] : Colors.red[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: _errorMessage.isEmpty
                        ? Colors.green.shade200
                        : Colors.red.shade200),
              ),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _statusMessage,
                      style: TextStyle(
                          color: _errorMessage.isEmpty
                              ? Colors.green.shade800
                              : Colors.red.shade800,
                          fontWeight: FontWeight.bold),
                    ),
                    if (_errorMessage.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('Error: $_errorMessage',
                            style: const TextStyle(color: Colors.red)),
                      ),
                  ]),
            ),
            const SizedBox(height: 20),
            if (_lastStudent != null) _buildLastReadCard(),
            const SizedBox(height: 24),
            const Divider(thickness: 2),
            const SizedBox(height: 12),
            _buildProvisionSection(),
            const SizedBox(height: 100),
          ]),
        ),
      ),
    );
  }

  Widget _buildLastReadCard() {
    final bool isOnBus = _lastStatus == 'ON BUS';
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Icon(isOnBus ? Icons.directions_bus : Icons.person_off,
              size: 40, color: isOnBus ? Colors.green : Colors.orange),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_lastStudent?['student_name'] ?? 'Unknown',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('ID: ${_lastStudent?['student_id'] ?? 'N/A'}'),
              const SizedBox(height: 6),
              Text('Parent: ${_lastStudent?['parent_name'] ?? 'N/A'}',
                  style: const TextStyle(fontStyle: FontStyle.italic)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isOnBus ? Colors.green.shade100 : Colors.orange.shade100,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(_lastStatus,
                style: TextStyle(
                    color: isOnBus
                        ? Colors.green.shade800
                        : Colors.orange.shade800,
                    fontWeight: FontWeight.bold)),
          ),
        ]),
      ),
    );
  }

  Widget _buildProvisionSection() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Provision & Management',
          style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      TextField(
        controller: _studentIdController,
        decoration: const InputDecoration(
            labelText: 'Student ID (Primary Key)',
            prefixIcon: Icon(Icons.badge)),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _studentNameController,
        decoration: const InputDecoration(
            labelText: 'Student Name', prefixIcon: Icon(Icons.person)),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _parentNameController,
        decoration: const InputDecoration(
            labelText: 'Parent Name', prefixIcon: Icon(Icons.family_restroom)),
      ),
      const SizedBox(height: 20),
      ElevatedButton.icon(
        onPressed: Platform.isAndroid && !_isScanning ? _provisionCard : null,
        icon: const Icon(Icons.edit_document),
        label: Text(_isScanning
            ? 'Busy...'
            : 'Provision/Update Student Card (Write only)'),
        style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14)),
      ),
      const SizedBox(height: 16),
      const Divider(height: 1),
      const SizedBox(height: 12),
      Text('⚠️ Delete Student Record (Scan card to delete)',
          style: TextStyle(
              color: Colors.red.shade700, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Text('Tap the button and then tap the student card you want to delete.'),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed:
            Platform.isAndroid && !_isScanning ? _deleteStudentByScan : null,
        icon: const Icon(Icons.delete_forever),
        label: const Text('Delete Student & History (Scan Card)'),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.red,
          side: const BorderSide(color: Colors.red),
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    ]);
  }
}
