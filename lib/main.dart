import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// --- MIFARE CLASSIC CONSTANTS ---
// Default keys for Mifare Classic cards
const String MIFARE_KEY_A = 'FFFFFFFFFFFF';
const String MIFARE_KEY_B = 'FFFFFFFFFFFF';

// We'll use Sector 1, Block 4 to store student data (avoiding sector 0)
const int MIFARE_SECTOR = 1;
const int MIFARE_BLOCK = 4; // First data block in sector 1

// --- HELPER FUNCTIONS ---

void showSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: isError ? Colors.redAccent : Colors.green,
    ),
  );
}

// Convert string to 16-byte array (Mifare Classic block size)
Uint8List stringToMifareBlock(String text) {
  final bytes = utf8.encode(text);
  final block = Uint8List(16);

  // Copy text bytes (max 15 bytes, last byte for length)
  final copyLength = bytes.length > 15 ? 15 : bytes.length;
  for (int i = 0; i < copyLength; i++) {
    block[i] = bytes[i];
  }
  block[15] = copyLength; // Store length in last byte

  return block;
}

// Convert 16-byte array to string
String mifareBlockToString(Uint8List block) {
  if (block.length < 16) return '';

  final length = block[15];
  if (length > 15) return '';

  final textBytes = block.sublist(0, length);
  return utf8.decode(textBytes);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => AppState(),
      child: MaterialApp(
        title: 'NFC Attendance App',
        theme: ThemeData(
          primarySwatch: Colors.indigo,
          visualDensity: VisualDensity.adaptivePlatformDensity,
          scaffoldBackgroundColor: Colors.grey[100],
          appBarTheme: AppBarTheme(
            backgroundColor: Colors.indigo[800],
            elevation: 0,
            titleTextStyle: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          cardTheme: CardThemeData(
            elevation: 2,
            shadowColor: Colors.black26,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo[600],
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey[400]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.indigo[600]!, width: 2),
            ),
            labelStyle: TextStyle(color: Colors.grey[700]),
          ),
        ),
        home: const MainNavigation(),
      ),
    );
  }
}

// --- MAIN APP NAVIGATION ---

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selectedIndex = 0;

  static const List<Widget> _pages = <Widget>[
    AttendancePage(),
    RegistrationPage(),
    SettingsPage(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(child: _pages.elementAt(_selectedIndex)),
      bottomNavigationBar: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(
            icon: Icon(Icons.check_circle_outline),
            label: 'Attendance',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_add_alt_1),
            label: 'Register',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.indigo[800],
        onTap: _onItemTapped,
      ),
    );
  }
}

// --- APP STATE MANAGEMENT ---

class AppState extends ChangeNotifier {
  SupabaseClient? _supabaseClient;
  bool _isInitialized = false;
  bool _isLoading = false;
  String _statusMessage = 'App Started. Please initialize settings.';

  bool get isLoading => _isLoading;
  String get statusMessage => _statusMessage;
  bool get isInitialized => _isInitialized;
  SupabaseClient? get supabaseClient => _supabaseClient;

  AppState() : _supabaseClient = null;

  AppState.isInitialized(this._supabaseClient) : _isInitialized = true {
    _statusMessage = 'Supabase initialized. Ready to scan.';
  }

  void reinitialize(SupabaseClient client) {
    _supabaseClient = client;
    _isInitialized = true;
    _statusMessage = 'Supabase initialized. Ready to scan.';
    notifyListeners();
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void _setStatus(String message) {
    _statusMessage = message;
    notifyListeners();
  }

  // --- MIFARE CLASSIC NFC OPERATIONS (Using High-Level APIs) ---

  /// Authenticate and read a block from Mifare Classic card
  Future<String?> _readMifareBlock(int sector, int block) async {
    try {
      // Authenticate to the sector using high-level API
      await FlutterNfcKit.authenticateSector(sector, keyA: MIFARE_KEY_A);

      // Read block using high-level API
      final blockData = await FlutterNfcKit.readBlock(block);

      if (blockData.isNotEmpty) {
        // Convert List<int> to Uint8List
        final uint8Data = Uint8List.fromList(blockData);
        return mifareBlockToString(uint8Data);
      }

      return null;
    } catch (e) {
      print('Error reading Mifare block: $e');
      return null;
    }
  }

  /// Authenticate and write a block to Mifare Classic card
  Future<bool> _writeMifareBlock(int sector, int block, String data) async {
    try {
      // Authenticate to the sector using high-level API
      await FlutterNfcKit.authenticateSector(sector, keyA: MIFARE_KEY_A);

      // Prepare data (16 bytes)
      final blockData = stringToMifareBlock(data);

      // Write block using high-level API
      await FlutterNfcKit.writeBlock(block, blockData);

      return true;
    } catch (e) {
      print('Error writing Mifare block: $e');
      return false;
    }
  }

  // --- SUPABASE OPERATIONS ---

  Future<void> logAttendance(String studentId, String status) async {
    if (!_isInitialized) {
      _setStatus('Error: Supabase is not initialized.');
      return;
    }
    _setStatus('Logging attendance for $studentId...');

    try {
      await _supabaseClient!.from('attendance_logs').insert({
        'student_id': studentId,
        'status': status,
      });
      _setStatus('Success! Logged $status for $studentId.');
    } catch (e) {
      _setStatus('Supabase error: ${e.toString()}');
    }
  }

  Future<Map<String, dynamic>?> getStudentDetails(String studentId) async {
    if (!_isInitialized) {
      _setStatus('Error: Supabase is not initialized.');
      return null;
    }

    try {
      final response = await _supabaseClient!
          .from('students')
          .select()
          .eq('student_id', studentId)
          .single();
      return response;
    } catch (e) {
      _setStatus('Supabase error: Could not find student $studentId.');
      return null;
    }
  }

  Future<void> registerStudent(
    String studentId,
    String studentName,
    String parentName,
    String? email,
    String? phone,
    String? address,
  ) async {
    if (!_isInitialized) {
      _setStatus('Error: Supabase is not initialized.');
      return;
    }
    _setLoading(true);
    _setStatus('Registering $studentName...');

    try {
      await _supabaseClient!.from('students').insert({
        'student_id': studentId,
        'student_name': studentName,
        'parent_name': parentName,
        'student_email': email,
        'parent_phone': phone,
        'student_address': address,
      });

      _setStatus(
        'Student $studentName registered! Now, please tap an NFC card to write their ID.',
      );
      await writeCard(studentId);
    } catch (e) {
      _setStatus('Supabase error: ${e.toString()}');
    }
    _setLoading(false);
  }

  // --- NFC READ/WRITE FOR MIFARE CLASSIC ---

  Future<void> readAndLogAttendance() async {
    if (!_isInitialized) {
      _setStatus('Error: Supabase is not initialized.');
      return;
    }
    _setLoading(true);
    _setStatus('Ready to scan... Please tap your card.');

    try {
      // Poll for NFC tag
      NFCTag tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 10),
        iosMultipleTagMessage: 'Multiple tags found!',
        iosAlertMessage: 'Scan your NFC card',
      );

      _setStatus('Card detected: ${tag.type}');

      // Check if it's a Mifare Classic card
      if (tag.type == NFCTagType.mifare_classic ||
          tag.standard == 'ISO 14443-3A') {
        // Read student ID from block 4 (sector 1) using high-level API
        final studentId = await _readMifareBlock(MIFARE_SECTOR, MIFARE_BLOCK);

        if (studentId != null && studentId.isNotEmpty) {
          _setStatus('Card read success! ID: $studentId');

          // Get student details to show name
          final student = await getStudentDetails(studentId);
          if (student != null) {
            _setStatus(
              'Student: ${student['student_name']}\nLogging attendance...',
            );
          }

          // Log attendance
          await logAttendance(studentId, 'SCANNED');
        } else {
          _setStatus('Card is empty or unreadable.');
        }
      } else {
        _setStatus(
          'This card is not a Mifare Classic card.\nDetected: ${tag.type}',
        );
      }

      await FlutterNfcKit.finish();
    } catch (e) {
      _setStatus('NFC Error: ${e.toString()}');
      try {
        await FlutterNfcKit.finish();
      } catch (_) {}
    }
    _setLoading(false);
  }

  Future<void> writeCard(String studentId) async {
    _setLoading(true);
    _setStatus('Ready to write... Please tap your Mifare Classic card.');

    try {
      NFCTag tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 10),
        iosMultipleTagMessage: 'Multiple tags found!',
        iosAlertMessage: 'Scan your NFC card',
      );

      _setStatus('Card detected: ${tag.type}');

      if (tag.type == NFCTagType.mifare_classic ||
          tag.standard == 'ISO 14443-3A') {
        // Write student ID to block 4 using high-level API
        final success = await _writeMifareBlock(
          MIFARE_SECTOR,
          MIFARE_BLOCK,
          studentId,
        );

        if (success) {
          _setStatus('Success! Wrote $studentId to card.');
        } else {
          _setStatus('Failed to write to card. Check authentication.');
        }
      } else {
        _setStatus('This card is not a Mifare Classic card.');
      }

      await FlutterNfcKit.finish();
    } catch (e) {
      _setStatus('NFC Write Error: ${e.toString()}');
      try {
        await FlutterNfcKit.finish();
      } catch (_) {}
    }
    _setLoading(false);
  }

  Future<void> eraseCard() async {
    _setLoading(true);
    _setStatus('Ready to erase... Please tap your Mifare Classic card.');

    try {
      NFCTag tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 10),
        iosMultipleTagMessage: 'Multiple tags found!',
        iosAlertMessage: 'Scan your NFC card',
      );

      if (tag.type == NFCTagType.mifare_classic ||
          tag.standard == 'ISO 14443-3A') {
        // Write empty string to erase using high-level API
        final success = await _writeMifareBlock(
          MIFARE_SECTOR,
          MIFARE_BLOCK,
          '',
        );

        if (success) {
          _setStatus('Card erased successfully.');
        } else {
          _setStatus('Failed to erase card.');
        }
      } else {
        _setStatus('This card is not a Mifare Classic card.');
      }

      await FlutterNfcKit.finish();
    } catch (e) {
      _setStatus('NFC Erase Error: ${e.toString()}');
      try {
        await FlutterNfcKit.finish();
      } catch (_) {}
    }
    _setLoading(false);
  }
}

// --- UI PAGES ---

class AttendancePage extends StatelessWidget {
  const AttendancePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, appState, child) {
        return Scaffold(
          appBar: AppBar(title: const Text('Log Attendance')),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'CURRENT STATUS:',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    appState.statusMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 30),
                  if (appState.isLoading)
                    const CircularProgressIndicator()
                  else
                    const Icon(Icons.nfc, size: 80, color: Colors.indigo),
                  const SizedBox(height: 40),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.nfc),
                    label: const Text('Scan Mifare Card'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 60),
                      textStyle: const TextStyle(fontSize: 18),
                    ),
                    onPressed: appState.isInitialized && !appState.isLoading
                        ? () {
                            appState.readAndLogAttendance();
                          }
                        : null,
                  ),
                  const SizedBox(height: 20),
                  if (kDebugMode)
                    ElevatedButton.icon(
                      icon: const Icon(Icons.bug_report),
                      label: const Text('Fake Scan (Test Logic)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange[700],
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      onPressed: appState.isInitialized && !appState.isLoading
                          ? () {
                              showSnackBar(
                                context,
                                'Testing with FAKE student_id...',
                              );
                              appState.logAttendance(
                                'fake_student_123',
                                'SCANNED',
                              );
                            }
                          : null,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({super.key});

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final _studentIdController = TextEditingController();
  final _studentNameController = TextEditingController();
  final _parentNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  @override
  void dispose() {
    _studentIdController.dispose();
    _studentNameController.dispose();
    _parentNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  void _submitForm() {
    if (_formKey.currentState!.validate()) {
      FocusManager.instance.primaryFocus?.unfocus();

      final appState = Provider.of<AppState>(context, listen: false);

      appState.registerStudent(
        _studentIdController.text,
        _studentNameController.text,
        _parentNameController.text,
        _emailController.text.isEmpty ? null : _emailController.text,
        _phoneController.text.isEmpty ? null : _phoneController.text,
        _addressController.text.isEmpty ? null : _addressController.text,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Register Student')),
      body: Consumer<AppState>(
        builder: (context, appState, child) {
          return ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              Card(
                color: Colors.indigo[50],
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    appState.statusMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.indigo[800],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    Text(
                      'Required Information',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _studentIdController,
                      decoration: const InputDecoration(
                        labelText: 'Student ID *',
                        hintText: 'e.g., S12345',
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a student ID';
                        }
                        if (value.length > 15) {
                          return 'ID must be 15 characters or less';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _studentNameController,
                      decoration: const InputDecoration(
                        labelText: 'Student Name *',
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a student name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _parentNameController,
                      decoration: const InputDecoration(
                        labelText: 'Parent Name *',
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a parent name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 30),
                    Text(
                      'Optional Information',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _emailController,
                      decoration: const InputDecoration(
                        labelText: 'Student Email',
                      ),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _phoneController,
                      decoration: const InputDecoration(
                        labelText: 'Parent Phone',
                      ),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _addressController,
                      decoration: const InputDecoration(
                        labelText: 'Student Address',
                      ),
                      keyboardType: TextInputType.streetAddress,
                    ),
                    const SizedBox(height: 30),
                    if (appState.isLoading)
                      const CircularProgressIndicator()
                    else
                      ElevatedButton.icon(
                        icon: const Icon(Icons.app_registration),
                        label: const Text('Register & Write to Card'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 60),
                          textStyle: const TextStyle(fontSize: 18),
                        ),
                        onPressed: appState.isInitialized ? _submitForm : null,
                      ),
                    const SizedBox(height: 16),
                    TextButton.icon(
                      icon: const Icon(Icons.delete_forever, color: Colors.red),
                      label: const Text(
                        'Erase Card',
                        style: TextStyle(color: Colors.red),
                      ),
                      onPressed: appState.isInitialized && !appState.isLoading
                          ? () {
                              appState.eraseCard();
                            }
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _urlController = TextEditingController();
  final _keyController = TextEditingController();

  void _initializeApp() {
    final url = _urlController.text.trim();
    final key = _keyController.text.trim();

    if (url.isEmpty || key.isEmpty) {
      showSnackBar(context, 'Please enter both URL and Key', isError: true);
      return;
    }

    try {
      final supabaseClient = SupabaseClient(url, key);
      Provider.of<AppState>(
        context,
        listen: false,
      ).reinitialize(supabaseClient);
      showSnackBar(context, 'Supabase Initialized Successfully!');
    } catch (e) {
      showSnackBar(
        context,
        'Initialization Failed: ${e.toString()}',
        isError: true,
      );
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Consumer<AppState>(
        builder: (context, appState, child) {
          return ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Supabase Connection',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Enter your Supabase project URL and anon key here.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _urlController,
                        decoration: const InputDecoration(
                          labelText: 'Supabase URL',
                          hintText: 'https://[your-project-id].supabase.co',
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _keyController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Supabase Anon Key',
                          hintText: 'ey...',
                        ),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: _initializeApp,
                        child: const Text('Initialize Connection'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Card(
                color: appState.isInitialized
                    ? Colors.green[50]
                    : Colors.red[50],
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Icon(
                        appState.isInitialized
                            ? Icons.check_circle
                            : Icons.error,
                        color: appState.isInitialized
                            ? Colors.green[700]
                            : Colors.red[700],
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          appState.isInitialized
                              ? 'Status: Connected'
                              : 'Status: Not Connected',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: appState.isInitialized
                                ? Colors.green[800]
                                : Colors.red[800],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Card(
                color: Colors.blue[50],
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.blue[700]),
                          const SizedBox(width: 8),
                          Text(
                            'Mifare Classic 1K',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue[800],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'This app is configured for Mifare Classic 1K cards.\n'
                        '• Android only support\n'
                        '• Data stored in Sector 1, Block 4\n'
                        '• Uses default factory keys (FFFFFFFFFFFF)',
                        style: TextStyle(color: Colors.blue[900]),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
