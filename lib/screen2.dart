import 'package:flutter/material.dart';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';
import 'dart:typed_data';

class Screen2 extends StatefulWidget {
  const Screen2({super.key});

  @override
  State<Screen2> createState() => _Screen2State();
}

class _Screen2State extends State<Screen2> with TickerProviderStateMixin {
  bool scanned = false;
  String scannedData = '';
  final TextEditingController nameController = TextEditingController();
  final TextEditingController ageController = TextEditingController();
  final TextEditingController idController = TextEditingController();

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  NFCAvailability _nfcAvailability = NFCAvailability.not_supported;
  bool _isProcessing = false;
  
  bool _isFormValid = false;

  // MIFARE Classic default keys
  static const String MIFARE_KEY_A = 'FFFFFFFFFFFF'; // Default key
  static const int MIFARE_BLOCK = 4; // Block 4 in Sector 1 (safe to write)
  static const int MIFARE_SECTOR = 1; // Sector 1

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _checkNFCAvailability();

    nameController.addListener(_validateForm);
    ageController.addListener(_validateForm);
    idController.addListener(_validateForm);
  }

  void _validateForm() {
    final bool isValid = nameController.text.isNotEmpty &&
        ageController.text.isNotEmpty &&
        idController.text.isNotEmpty;
    if (isValid != _isFormValid) {
      if (mounted) {
        setState(() {
          _isFormValid = isValid;
        });
      }
    }
  }

  Future<void> _checkNFCAvailability() async {
    try {
      final availability = await FlutterNfcKit.nfcAvailability;
      if (mounted) {
        setState(() => _nfcAvailability = availability);

        if (availability == NFCAvailability.not_supported) {
          _showAlert('NFC is not supported on this device', isSuccess: false);
        } else if (availability == NFCAvailability.disabled) {
          _showAlert(
              'Please enable NFC in Settings > Connected devices > Connection preferences > NFC',
              isSuccess: false);
        }
      }
    } catch (e) {
      if (mounted) {
        _showAlert('Error checking NFC: $e', isSuccess: false);
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();

    nameController.removeListener(_validateForm);
    ageController.removeListener(_validateForm);
    idController.removeListener(_validateForm);
    
    nameController.dispose();
    ageController.dispose();
    idController.dispose();
    super.dispose();
  }

  // --- Helper Functions (No changes) ---

  Uint8List _hexToBytes(String hex) {
    final result = Uint8List(hex.length ~/ 2);
    for (int i = 0; i < hex.length; i += 2) {
      result[i ~/ 2] = int.parse(hex.substring(i, i + 2), radix: 16);
    }
    return result;
  }

  String _bytesToHex(Uint8List bytes) {
    return bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
  }

  Uint8List _padData(String data) {
    final bytes = utf8.encode(data);
    final padded = Uint8List(16);

    if (bytes.length > 16) {
      padded.setAll(0, bytes.sublist(0, 16));
    } else {
      padded.setAll(0, bytes);
    }

    return padded;
  }

  String _unpadData(Uint8List data) {
    int endIndex = data.indexOf(0);
    if (endIndex == -1) endIndex = data.length;

    try {
      return utf8.decode(data.sublist(0, endIndex));
    } catch (e) {
      return String.fromCharCodes(data.sublist(0, endIndex));
    }
  }

  // --- writeToNFC (Using High-Level Methods) ---
  Future<void> writeToNFC() async {
    if (_isProcessing) return;

    if (_nfcAvailability != NFCAvailability.available) {
      _showAlert('NFC is not available.', isSuccess: false);
      return;
    }

    if (!_isFormValid) {
      _showAlert('Please fill all fields', isSuccess: false);
      return;
    }

    setState(() => _isProcessing = true);
    _showNfcDialog('Hold your phone near the MIFARE card...');

    try {
      final tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 10),
        iosMultipleTagMessage: "Multiple tags found!",
        iosAlertMessage: "Scan your NFC tag",
      );

      print('Tag found: ${tag.type}, ${tag.id}');

      if (tag.type != NFCTagType.mifare_classic) {
         throw Exception('Not a MIFARE Classic card! Found: ${tag.type}');
      }

      final dataString =
          'Name:${nameController.text},Age:${ageController.text},ID:${idController.text}';
      final dataBytes = _padData(dataString);
      
      // 1. Authenticate (HIGH-LEVEL)
      print('Authenticating Sector $MIFARE_SECTOR...');
      await FlutterNfcKit.authenticateSector(
        MIFARE_SECTOR, 
        keyA: MIFARE_KEY_A
      );
      print('Authentication successful.');

      // 2. Write data (HIGH-LEVEL)
      print('Writing to block $MIFARE_BLOCK...');
      await FlutterNfcKit.writeBlock(
        MIFARE_BLOCK, 
        dataBytes
      );
      print('Write successful.');

      await FlutterNfcKit.finish(iosAlertMessage: "Write successful!");

      if (mounted) {
        setState(() {
          scanned = true;
          _isProcessing = false;
        });
        Navigator.pop(context);
        _showAlert('MIFARE Write Successful!\nData written to block $MIFARE_BLOCK',
            isSuccess: true);
      }
    } catch (e) {
      _handleNfcError(e, "Write");
    }
  }

  // --- readFromNFC (Using High-Level Methods) ---
  Future<void> readFromNFC() async {
    if (_isProcessing) return;

    if (_nfcAvailability != NFCAvailability.available) {
      _showAlert('NFC is not available.', isSuccess: false);
      return;
    }

    setState(() => _isProcessing = true);
    _showNfcDialog('Hold your phone near the MIFARE card...');

    try {
      final tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 10),
        iosMultipleTagMessage: "Multiple tags found!",
        iosAlertMessage: "Scan your NFC tag",
      );

      print('Tag found: ${tag.type}, ${tag.id}');

      if (tag.type != NFCTagType.mifare_classic) {
         throw Exception('Not a MIFARE Classic card! Found: ${tag.type}');
      }
      
      // 1. Authenticate (HIGH-LEVEL)
      print('Authenticating Sector $MIFARE_SECTOR...');
      await FlutterNfcKit.authenticateSector(
        MIFARE_SECTOR, 
        keyA: MIFARE_KEY_A
      );
      print('Authentication successful.');

      // 2. Read data (HIGH-LEVEL)
      print('Reading from block $MIFARE_BLOCK...');
      final readResponseBytes = await FlutterNfcKit.readBlock(MIFARE_BLOCK);
      print('Read response: $readResponseBytes');

      final decodedData = _unpadData(Uint8List.fromList(readResponseBytes));

      await FlutterNfcKit.finish(iosAlertMessage: "Read successful!");

      if (mounted) {
        setState(() {
          _isProcessing = false;
          scanned = true;
        });
        Navigator.pop(context);

        if (decodedData.isEmpty) {
          setState(() { scannedData = "[Block is empty]"; });
           _parseScannedData("");
          _showAlert('MIFARE Read Successful!\nBlock $MIFARE_BLOCK is empty.', isSuccess: true);
        } else {
          setState(() { scannedData = decodedData; });
          _parseScannedData(decodedData);
          _showAlert('MIFARE Read Successful!\nData from block $MIFARE_BLOCK', isSuccess: true);
        }
      }
    } catch (e) {
      _handleNfcError(e, "Read");
    }
  }

  // --- deleteFromNFC (Using High-Level Methods) ---
  Future<void> deleteFromNFC() async {
    if (_isProcessing) return;

    if (_nfcAvailability != NFCAvailability.available) {
      _showAlert('NFC is not available.', isSuccess: false);
      return;
    }

    bool confirm = await _showConfirmDialog();
    if (!confirm) return;

    setState(() => _isProcessing = true);
    _showNfcDialog('Hold your phone near the MIFARE card...');

    try {
      await FlutterNfcKit.poll(timeout: const Duration(seconds: 10));

      // 1. Authenticate (HIGH-LEVEL)
      print('Authenticating Sector $MIFARE_SECTOR...');
      await FlutterNfcKit.authenticateSector(
        MIFARE_SECTOR, 
        keyA: MIFARE_KEY_A
      );
      print('Authentication successful.');

      // 2. Check if card is empty first
      final dataBytes = await FlutterNfcKit.readBlock(MIFARE_BLOCK);
      final decodedData = _unpadData(Uint8List.fromList(dataBytes));

      if (decodedData.isEmpty) {
        await FlutterNfcKit.finish(iosAlertMessage: "Done");
        if (mounted) {
          setState(() => _isProcessing = false);
          Navigator.pop(context);
          _showAlert('Card is already empty. No action taken.', isSuccess: true);
        }
        return;
      }

      // 3. Write zeros (HIGH-LEVEL)
      print('Deleting data from block $MIFARE_BLOCK...');
      final zeroData = Uint8List(16); // All zeros
      await FlutterNfcKit.writeBlock(MIFARE_BLOCK, zeroData);
      print('Delete (write zeros) successful.');

      await FlutterNfcKit.finish(iosAlertMessage: "Delete successful!");

      if (mounted) {
        setState(() {
          _isProcessing = false;
          scannedData = "[Block is empty]";
        });
        Navigator.pop(context);
        _showAlert('MIFARE data deleted successfully!', isSuccess: true);
        _parseScannedData("");
      }
    } catch (e) {
      _handleNfcError(e, "Delete");
    }
  }

  // --- Helper: Error handler ---
  void _handleNfcError(dynamic e, String operation) {
    print('MIFARE $operation Error: $e');
    if (mounted) {
      setState(() => _isProcessing = false);
      Navigator.pop(context); // Close the "Scanning..." dialog

      String errorMessage = 'MIFARE $operation Failed: ';
      if (e.toString().contains('Tag was lost')) {
        errorMessage += 'Card was removed too quickly. Please hold it steady.';
      } else if (e.toString().contains('timeout')) {
        errorMessage += 'No NFC card detected. Please try again.';
      } else if (e.toString().contains('Not a MIFARE')) {
        errorMessage += 'This card is not MIFARE Classic compatible.';
      } else if (e.toString().contains('auth error') || e.toString().contains('permission denied')) {
        errorMessage += 'Authentication failed. Card may use a different key or be protected.';
      } else {
        errorMessage += e.toString();
      }
      
      if (operation == "Read") {
        setState(() => scannedData = errorMessage);
      }
      _showAlert(errorMessage, isSuccess: false);
    }

    try {
      FlutterNfcKit.finish(iosAlertMessage: "Error occurred");
    } catch (_) {}
  }


  // --- Helper: Confirmation Dialog ---
  Future<bool> _showConfirmDialog() async {
    bool confirm = false;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Confirm Delete'),
        content: const Text(
            'Are you sure you want to delete MIFARE data from this card?\n\nThis will write zeros to the block.'),
        actions: [
          TextButton(
            onPressed: () {
              confirm = false;
              Navigator.pop(context);
            },
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              confirm = true;
              Navigator.pop(context);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    return confirm;
  }

  // --- Helper: Scanning Dialog ---
  void _showNfcDialog(String message) {
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => WillPopScope(
          onWillPop: () async => false,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 20),
                Text(message, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ).then((_) {
        // This is called when the dialog is popped
        // We must finish the session if the user cancels
        FlutterNfcKit.finish(iosAlertMessage: "Cancelled by dialog close");
      });
    }
  }

  // --- Database and UI Functions (No changes) ---

  void _parseScannedData(String data) {
    if (data.isEmpty) {
        nameController.text = "";
        ageController.text = "";
        idController.text = "";
        return;
    }

    try {
      final parts = data.split(',');
      for (var part in parts) {
        if (part.contains(':')) {
          final keyValue = part.split(':');
          if (keyValue.length == 2) {
            final key = keyValue[0].trim();
            final value = keyValue[1].trim();

            switch (key) {
              case 'Name':
                nameController.text = value;
                break;
              case 'Age':
                ageController.text = value;
                break;
              case 'ID':
                idController.text = value;
                break;
            }
          }
        }
      }
    } catch (e) {
      print('Error parsing data: $e');
    }
  }

  Future<void> sendToDatabase() async {
    if (!_isFormValid) {
       _showAlert('Please fill all fields', isSuccess: false);
      return;
    }
    
    if (!scanned) {
      _showAlert('Please write to or read from an NFC card first', isSuccess: false);
      return;
    }

    try {
      await Supabase.instance.client.from('nfc_data').insert({
        'name': nameController.text,
        'age': int.tryParse(ageController.text) ?? 0,
        'card_id': idController.text,
      });

      if (mounted) {
        _showAlert('Database insert successful!', isSuccess: true);
      }
    } catch (e) {
      if (mounted) {
        _showAlert('Database insert failed: $e', isSuccess: false);
      }
    }
  }

  void _showAlert(String message, {required bool isSuccess}) {
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(
              isSuccess ? Icons.check_circle : Icons.error,
              color: isSuccess ? Colors.green : Colors.red,
            ),
            const SizedBox(width: 10),
            Text(isSuccess ? 'Success' : 'Error'),
          ],
        ),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.green.shade700,
              Colors.teal.shade800,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 10),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NFC Mode',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'MIFARE Classic (Android Only)',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.refresh, color: Colors.white),
                      onPressed: _checkNFCAvailability,
                      tooltip: 'Check NFC Status',
                    ),
                    Icon(
                      _nfcAvailability == NFCAvailability.available
                          ? Icons.check_circle
                          : Icons.error,
                      color: _nfcAvailability == NFCAvailability.available
                          ? Colors.green.shade200
                          : Colors.red.shade200,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(30),
                      topRight: Radius.circular(30),
                    ),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        ScaleTransition(
                          scale: _pulseAnimation,
                          child: Container(
                            padding: const EdgeInsets.all(30),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.nfc,
                              size: 60,
                              color: Colors.green.shade700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.orange.shade200),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.warning_amber,
                                  color: Colors.orange.shade700, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'MIFARE Classic Mode - Android Only',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.orange.shade900,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          _nfcAvailability == NFCAvailability.available
                              ? 'NFC Ready'
                              : _nfcAvailability == NFCAvailability.disabled
                                  ? 'NFC Disabled - Enable in Settings'
                                  : 'NFC Not Supported',
                          style: TextStyle(
                            fontSize: 14,
                            color:
                                _nfcAvailability == NFCAvailability.available
                                    ? Colors.green
                                    : Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 30),
                        _buildTextField(
                          controller: nameController,
                          label: 'Name',
                          icon: Icons.person,
                        ),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: ageController,
                          label: 'Age',
                          icon: Icons.cake,
                          keyboardType: TextInputType.number,
                        ),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: idController,
                          label: 'ID',
                          icon: Icons.badge,
                        ),
                        const SizedBox(height: 32),
                        
                        _buildActionButton(
                          label: 'Write to MIFARE',
                          icon: Icons.edit,
                          color: Colors.blue,
                          onPressed: (_isProcessing || !_isFormValid) ? null : writeToNFC,
                        ),
                        
                        const SizedBox(height: 12),
                        _buildActionButton(
                          label: 'Read from MIFARE',
                          icon: Icons.document_scanner,
                          color: Colors.purple,
                          onPressed: _isProcessing ? null : readFromNFC,
                        ),
                        const SizedBox(height: 12),
                        
                        _buildActionButton(
                          label: 'Send to Database',
                          icon: Icons.cloud_upload,
                          color: Colors.green,
                          onPressed: (_isProcessing || !_isFormValid || !scanned) ? null : sendToDatabase,
                        ),

                        const SizedBox(height: 12),
                        _buildActionButton(
                          label: 'Delete MIFARE Data',
                          icon: Icons.delete,
                          color: Colors.red,
                          onPressed: _isProcessing ? null : deleteFromNFC,
                        ),
                        const SizedBox(height: 24),
                        if (scannedData.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      'Scanned Data:',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      icon: const Icon(Icons.clear, size: 20),
                                      onPressed: () =>
                                          setState(() => scannedData = ''),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(scannedData),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        style: const TextStyle(
          color: Colors.black87,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(
            color: Colors.grey.shade600,
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: Icon(icon, color: Colors.green.shade700),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.all(16),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    final isDisabled = onPressed == null;

    return Container(
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDisabled
              ? [Colors.grey.shade400, Colors.grey.shade500]
              : [color, color.withOpacity(0.7)],
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: (isDisabled ? Colors.grey : color).withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(width: 12),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}