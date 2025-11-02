import 'package:flutter/material.dart';
import '../services/nfc_service.dart';
import '../services/database_service.dart';
import '../widgets/status_card.dart';
import '../widgets/write_card_section.dart';
import '../widgets/scan_card_section.dart';

class NFCTesterScreen extends StatefulWidget {
  const NFCTesterScreen({super.key});

  @override
  State<NFCTesterScreen> createState() => _NFCTesterScreenState();
}

class _NFCTesterScreenState extends State<NFCTesterScreen> with SingleTickerProviderStateMixin {
  final _studentIdController = TextEditingController();
  final _studentNameController = TextEditingController();
  final _parentNameController = TextEditingController();
  final _studentEmailController = TextEditingController();
  final _parentPhoneController = TextEditingController();
  final _studentAddressController = TextEditingController();

  final _scrollController = ScrollController();

  String _status = 'Ready to scan';
  bool _isLoading = false;
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _studentIdController.dispose();
    _studentNameController.dispose();
    _parentNameController.dispose();
    _studentEmailController.dispose();
    _parentPhoneController.dispose();
    _studentAddressController.dispose();
    _pulseController.dispose();
    _scrollController.dispose();
    NFCService.stopScanning();
    super.dispose();
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _stopCurrentOperation() {
    NFCService.stopScanning();
    setState(() {
      _isLoading = false;
      _status = 'Ready to scan';
    });
  }

  Future<void> _writeData() async {
    // --- **FIX: Call setState FIRST** ---
    setState(() {
      _status = 'Preparing to write...';
      _isLoading = true;
    });
    // --- **Then call scroll** ---
    _scrollToTop();

    final studentId = _studentIdController.text;
    final studentName = _studentNameController.text;
    final parentName = _parentNameController.text;
    final studentEmail = _studentEmailController.text;
    final parentPhone = _parentPhoneController.text;
    final studentAddress = _studentAddressController.text;

    if (studentId.isEmpty || studentName.isEmpty || parentName.isEmpty) {
      setState(() {
        _status = 'Please fill in required fields (ID, Name, Parent Name)';
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _status = 'Hold your device near the NFC card...';
    });

    final result = await NFCService.writeStudentData(
      studentId: studentId,
      studentName: studentName,
      parentName: parentName,
      studentEmail: studentEmail,
      parentPhone: parentPhone,
      studentAddress: studentAddress,
    );

    if (result['success']) {
      setState(() {
        _status = 'Card written. Syncing with database...';
      });

      await DatabaseService.saveStudent(
        studentId: studentId,
        studentName: studentName,
        parentName: parentName,
        studentEmail: studentEmail,
        parentPhone: parentPhone,
        studentAddress: studentAddress,
      );

      setState(() {
        _status = '✓ Successfully registered!\n\n'
            'ID: $studentId\n'
            'Name: $studentName\n'
            'Parent: $parentName\n'
            'Email: ${studentEmail.isNotEmpty ? studentEmail : 'N/A'}\n'
            'Phone: ${parentPhone.isNotEmpty ? parentPhone : 'N/A'}\n'
            'Address: ${studentAddress.isNotEmpty ? studentAddress : 'N/A'}';
      });

      _studentIdController.clear();
      _studentNameController.clear();
      _parentNameController.clear();
      _studentEmailController.clear();
      _parentPhoneController.clear();
      _studentAddressController.clear();
    } else {
      setState(() {
        _status = result['message'];
      });
    }

    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _readData({bool isRetry = false}) async {
    // --- **FIX: Call setState FIRST** ---
    setState(() {
      _status = isRetry 
          ? 'Ready for next card. Hold your device near another NFC card...' 
          : 'Hold your device near the NFC card...';
      _isLoading = true;
    });
    
    // --- **Then call scroll (if it's the first press)** ---
    if (!isRetry) {
      _scrollToTop();
    }
    
    final result = await NFCService.readFromCard();

    if (result['success']) {
      final studentId = result['studentId'];
      final studentName = result['studentName'];
      final jsonPayload = result['jsonPayload'];

      setState(() {
        _status = 'Processing attendance...';
      });

      final newStatus = await DatabaseService.toggleAttendanceStatus(studentId);

      await DatabaseService.logAttendance(
        studentId: studentId,
        status: newStatus,
        readData: jsonPayload,
      );

      setState(() {
        _status = '✓ Attendance logged\n\n'
            'Name: $studentName\n'
            'ID: $studentId\n\n'
            'Status: ${newStatus == "ON BUS" ? "🟢" : "🔴"} $newStatus\n\n'
            'Ready to scan next card...';
      });

      Future.delayed(const Duration(seconds: 2), () {
        if (mounted && _isLoading) {
          _readData(isRetry: true);
        }
      });
    } else {
      setState(() {
        _status = 'Error: ${result['error']}';
        _isLoading = false;
      });
    }
  }

  Future<void> _deleteData() async {
    // --- **FIX: Call setState FIRST** ---
    setState(() {
      _status = 'Hold your device near the card to erase...';
      _isLoading = true;
    });
    // --- **Then call scroll** ---
    _scrollToTop();

    final result = await NFCService.deleteFromCard();

    setState(() {
      _status = result['success'] 
          ? result['message'] 
          : 'Error: ${result['error']}';
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.2,
            colors: [
              const Color(0xFF6366F1).withAlpha(77),
              const Color(0xFF8B5CF6).withAlpha(51),
              const Color(0xFF000000),
              const Color(0xFF000000),
            ],
            stops: const [0.0, 0.15, 0.4, 1.0],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            controller: _scrollController,
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'NFC Test with Supabase',
                    style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                
                  const SizedBox(height: 32),
                  
                  StatusCard(
                    status: _status,
                    isLoading: _isLoading,
                    pulseController: _pulseController,
                    onStop: _isLoading ? _stopCurrentOperation : null,
                  ),
                  const SizedBox(height: 32),
                  
                  WriteCardSection(
                    studentIdController: _studentIdController,
                    studentNameController: _studentNameController,
                    parentNameController: _parentNameController,
                    studentEmailController: _studentEmailController,
                    parentPhoneController: _parentPhoneController,
                    studentAddressController: _studentAddressController,
                    onWrite: _writeData,
                    isLoading: _isLoading,
                  ),
                  const SizedBox(height: 24),
                  
                  ScanCardSection(
                    onScan: _readData,
                    onDelete: _deleteData,
                    isLoading: _isLoading,
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}