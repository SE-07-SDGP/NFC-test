import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
//import 'package:uuid/uuid.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _studentIdCtrl = TextEditingController();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();

  bool _isAvailable = false;
  bool _isWriting = false;
  String _status = 'Tap MIFARE card to start';

  // MIFARE Classic: Default Key A
  final Uint8List _keyA = Uint8List.fromList([0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]);

  // Block to use (Sector 1, Block 4)
  static const int _block = 4;

  @override
  void initState() {
    super.initState();
    _checkNfc();
  }

  Future<void> _checkNfc() async {
    final availability = await FlutterNfcKit.nfcAvailability;
    final isAvailable = availability != NFCAvailability.disabled;
    setState(() {
      _isAvailable = isAvailable;
      _status = isAvailable ? 'NFC Ready. Tap MIFARE card.' : 'NFC Not Available';
    });
  }

  // ----------------------------------------------------------------------
  // AUTHENTICATE + WRITE BLOCK
  // ----------------------------------------------------------------------
  Future<void> _writeToCard() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isWriting = true;
      _status = 'Tap MIFARE card to WRITE...';
    });

    try {
      final tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 30),
        iosAlertMessage: 'Hold MIFARE card near phone',
      );

      if (tag.type != NFCTagType.mifare_classic) {
        _showMsg('Not a MIFARE Classic card');
        return;
      }

      // Step 1: Authenticate Block 4 (Sector 1)
      final authCmd = Uint8List.fromList([0xFF, 0x86, 0x00, 0x00, 0x05, 0x01, 0x00, _block, 0x60, ..._keyA]);
      final authResponse = await FlutterNfcKit.transceive(authCmd);
      if (authResponse.length < 2 || authResponse[0] != 0x90 || authResponse[1] != 0x00) {
        _showMsg('Authentication failed');
        return;
      }

      // Step 2: Prepare data (16 bytes)
      final studentData = {
        'student_id': _studentIdCtrl.text.trim(),
        'first_name': _firstNameCtrl.text.trim(),
        'last_name': _lastNameCtrl.text.trim(),
        'written_at': DateTime.now().toIso8601String(),
      };
      final jsonStr = jsonEncode(studentData);
      final data = Uint8List(16);
      for (int i = 0; i < jsonStr.length && i < 16; i++) {
        data[i] = jsonStr.codeUnitAt(i);
      }

      // Step 3: Write block
      final writeCmd = Uint8List.fromList([0xFF, 0xD6, 0x00, _block, 0x10, ...data]);
      final writeResponse = await FlutterNfcKit.transceive(writeCmd);
      if (writeResponse.length < 2 || writeResponse[0] != 0x90 || writeResponse[1] != 0x00) {
        _showMsg('Write failed');
        return;
      }

      await _sendToSupabase(studentData, tag);
      _showMsg('Written to block $_block!');
    } catch (e) {
      _showMsg('Write failed: $e');
    } finally {
      await FlutterNfcKit.finish();
      setState(() => _isWriting = false);
    }
  }

  // ----------------------------------------------------------------------
  // READ BLOCK
  // ----------------------------------------------------------------------
  Future<void> _readFromCard() async {
    setState(() => _status = 'Tap MIFARE card to READ...');

    try {
      final tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 30),
        iosAlertMessage: 'Hold MIFARE card near phone',
      );

      if (tag.type != NFCTagType.mifare_classic) {
        _showMsg('Not a MIFARE Classic card');
        return;
      }

      // Authenticate
      final authCmd = Uint8List.fromList([0xFF, 0x86, 0x00, 0x00, 0x05, 0x01, 0x00, _block, 0x60, ..._keyA]);
      final authResponse = await FlutterNfcKit.transceive(authCmd);
      if (authResponse.length < 2 || authResponse[0] != 0x90 || authResponse[1] != 0x00) {
        _showMsg('Auth failed');
        return;
      }

      // Read block
      final readCmd = Uint8List.fromList([0xFF, 0xB0, 0x00, _block, 0x10]);
      final readResponse = await FlutterNfcKit.transceive(readCmd);

      if (readResponse.length < 18 || readResponse[16] != 0x90 || readResponse[17] != 0x00) {
        _showMsg('Read failed');
        return;
      }

      final raw = readResponse.sublist(0, 16);
      final text = utf8.decode(raw.takeWhile((b) => b != 0).toList());
      if (text.isEmpty) {
        _showMsg('Block is empty');
        return;
      }

      final data = jsonDecode(text);
      _studentIdCtrl.text = data['student_id'] ?? '';
      _firstNameCtrl.text = data['first_name'] ?? '';
      _lastNameCtrl.text = data['last_name'] ?? '';

      await _markBoarded(data['student_id']);
      _showMsg('Read: ${data['first_name']} ${data['last_name']}\nBoarded!');
    } catch (e) {
      _showMsg('Read failed: $e');
    } finally {
      await FlutterNfcKit.finish();
      setState(() => _status = 'Tap card again');
    }
  }

  // ----------------------------------------------------------------------
  // ERASE BLOCK
  // ----------------------------------------------------------------------
  Future<void> _deleteFromCard() async {
    setState(() => _status = 'Tap MIFARE card to ERASE...');

    try {
      final tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 30),
        iosAlertMessage: 'Hold MIFARE card near phone',
      );

      if (tag.type != NFCTagType.mifare_classic) {
        _showMsg('Not a MIFARE Classic card');
        return;
      }

      // Authenticate
      final authCmd = Uint8List.fromList([0xFF, 0x86, 0x00, 0x00, 0x05, 0x01, 0x00, _block, 0x60, ..._keyA]);
      final authResponse = await FlutterNfcKit.transceive(authCmd);
      if (authResponse.length < 2 || authResponse[0] != 0x90 || authResponse[1] != 0x00) {
        _showMsg('Auth failed');
        return;
      }

      // Write 16 zeros
      final eraseCmd = Uint8List.fromList([0xFF, 0xD6, 0x00, _block, 0x10, ...List.filled(16, 0)]);
      final eraseResponse = await FlutterNfcKit.transceive(eraseCmd);
      if (eraseResponse.length < 2 || eraseResponse[0] != 0x90 || eraseResponse[1] != 0x00) {
        _showMsg('Erase failed');
        return;
      }

      _showMsg('Block $_block erased!');
    } catch (e) {
      _showMsg('Erase failed: $e');
    } finally {
      await FlutterNfcKit.finish();
      setState(() => _status = 'Tap card again');
    }
  }

  // ----------------------------------------------------------------------
  // SUPABASE
  // ----------------------------------------------------------------------
  Future<void> _sendToSupabase(Map<String, dynamic> data, NFCTag tag) async {
  try {
    final serial = base64Encode(tag.id as List<int>); // ← FIXED LINE
    await Supabase.instance.client.from('students').upsert({
      'student_id': data['student_id'],
      'first_name': data['first_name'],
      'last_name': data['last_name'],
      'nfc_tag_id': serial,
    }, onConflict: 'student_id');
  } catch (e) {
    _showMsg('Supabase sync failed: $e');
  }
}

  Future<void> _markBoarded(String studentId) async {
    try {
      await Supabase.instance.client
          .from('students')
          .update({'boarded_at': DateTime.now().toIso8601String()})
          .eq('student_id', studentId);
    } catch (e) {
      debugPrint('Boarding failed: $e');
    }
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void dispose() {
    _studentIdCtrl.dispose();
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('MIFARE Student Boarding')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(_status, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      if (!_isAvailable)
                        const Text('Enable NFC in Settings', style: TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _studentIdCtrl,
                decoration: const InputDecoration(labelText: 'Student ID', border: OutlineInputBorder()),
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _firstNameCtrl,
                decoration: const InputDecoration(labelText: 'First Name', border: OutlineInputBorder()),
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _lastNameCtrl,
                decoration: const InputDecoration(labelText: 'Last Name', border: OutlineInputBorder()),
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton.icon(
                    onPressed: _isWriting ? null : _writeToCard,
                    icon: const Icon(Icons.nfc),
                    label: const Text('Write to Card'),
                  ),
                  ElevatedButton.icon(
                    onPressed: _readFromCard,
                    icon: const Icon(Icons.visibility),
                    label: const Text('Read Card'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: _deleteFromCard,
                icon: const Icon(Icons.delete_forever, color: Colors.red),
                label: const Text('Erase Card', style: TextStyle(color: Colors.red)),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red[50]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}