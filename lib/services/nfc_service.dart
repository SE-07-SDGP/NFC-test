import 'dart:convert';
import 'dart:typed_data';
import 'dart:io' show Platform;
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';

class NFCService {
  static bool _isScanning = false;
  static String? _lastError;

  // --- NEW: Define our storage layout ---
  // We will use 4 sectors (1, 2, 3, 4).
  // Each sector has 3 data blocks (0, 1, 2) and 1 trailer block (3).
  // Total blocks: 4 sectors * 3 blocks/sector = 12 blocks.
  // Total storage: 12 blocks * 16 bytes/block = 192 bytes.
  static const List<int> _dataSectors = [1, 2, 3, 4];
  static const int _totalStorageBytes = 192;
  // We use 4 bytes for a header (Magic + Length)
  static const int _headerSizeBytes = 4;
  static const int _maxPayloadBytes = _totalStorageBytes - _headerSizeBytes;
  static const int _magicByte1 = 0x4E; // 'N'
  static const int _magicByte2 = 0x4A; // 'J'
  // ---

  static Future<NFCTag> _scanCard([String? operation]) async {
    _isScanning = true;
    _lastError = null;
    
    while (_isScanning) {
      try {
        final tag = await FlutterNfcKit.poll();
        
        if (!(Platform.isAndroid && tag.type == NFCTagType.mifare_classic)) {
          throw 'This app only supports Mifare Classic cards on Android devices';
        }
        
        return tag;
      } catch (e) {
        _lastError = e.toString();
        if (e.toString().contains('UserCanceled')) {
          _isScanning = false;
          throw 'NFC scanning was canceled';
        } else if (e.toString().contains('timeout') || 
                  e.toString().contains('lost') ||
                  e.toString().contains('disconnect') ||
                  (e.toString().contains('500') && e.toString().contains('communication error'))) {
          await FlutterNfcKit.finish();
          await Future.delayed(const Duration(milliseconds: 500));
          continue;
        } else {
          _isScanning = false;
          throw _getUserFriendlyError(e.toString(), operation);
        }
      }
    }
    
    throw 'NFC scanning was stopped';
  }
  
  static void stopScanning() {
    _isScanning = false;
  }
  
  static String _getUserFriendlyError(String error, [String? operation]) {
    if (error.contains('timeout')) {
      return 'Please hold the card steady against the device${operation != null ? " to $operation" : ""}';
    }
    if (error.contains('lost') || error.contains('disconnect')) {
      return 'Card was removed too early. Please hold it steady until the operation completes';
    }
    if (error.contains('authenticate')) {
      return 'Unable to access the card. Make sure you\'re using a compatible Mifare Classic card';
    }
    if (error.contains('UserCanceled')) {
      return 'NFC scanning was canceled';
    }
    if (error.contains('500') && error.contains('communication error')) {
      return 'Could not read the card properly. This usually happens when:\n'
             '• The card was moved too quickly\n'
             '• The card is not properly aligned\n'
             '• There\'s interference from metal objects\n\n'
             'Please try again by holding the card steady...';
    }
    return error;
  }
  
  // --- UPDATED: writeStudentData (was writeToCard) ---
  // Now accepts all fields and writes to 4 sectors
  static Future<Map<String, dynamic>> writeStudentData({
    required String studentId,
    required String studentName,
    required String parentName,
    required String studentEmail,
    required String parentPhone,
    required String studentAddress,
  }) async {
    // Use short keys to save space
    final data = {
      'i': studentId,
      'n': studentName,
      'p': parentName,
      'e': studentEmail,    // new
      'ph': parentPhone,   // new
      'a': studentAddress, // new
    };
    final jsonPayload = jsonEncode(data);

    try {
      while (true) {
        try {
          await _scanCard('write data');
          
          final payloadBytes = utf8.encode(jsonPayload);
          if (payloadBytes.length > _maxPayloadBytes) {
            throw 'Data too long for storage (max $_maxPayloadBytes bytes).';
          }
          
          // Create a buffer for all 192 bytes
          final Uint8List fullDataBuffer = Uint8List(_totalStorageBytes);
          
          // 1. Write Header
          fullDataBuffer[0] = _magicByte1; // Magic Byte 1
          fullDataBuffer[1] = _magicByte2; // Magic Byte 2
          // 2-byte length (Big Endian)
          fullDataBuffer[2] = (payloadBytes.length >> 8) & 0xFF; 
          fullDataBuffer[3] = payloadBytes.length & 0xFF;
          
          // 2. Write Payload
          fullDataBuffer.setRange(_headerSizeBytes, _headerSizeBytes + payloadBytes.length, payloadBytes);

          // 3. Write buffer to card, 3 blocks at a time
          int bufferOffset = 0;
          for (final int sectorIndex in _dataSectors) {
            await FlutterNfcKit.authenticateSector(sectorIndex, keyA: "FFFFFFFFFFFF");
            final int baseBlock = sectorIndex * 4;
            
            // Write 3 data blocks for this sector
            await FlutterNfcKit.writeBlock(baseBlock + 0, fullDataBuffer.buffer.asUint8List(bufferOffset, 16));
            bufferOffset += 16;
            await FlutterNfcKit.writeBlock(baseBlock + 1, fullDataBuffer.buffer.asUint8List(bufferOffset, 16));
            bufferOffset += 16;
            await FlutterNfcKit.writeBlock(baseBlock + 2, fullDataBuffer.buffer.asUint8List(bufferOffset, 16));
            bufferOffset += 16;
          }

          await FlutterNfcKit.finish();
          _isScanning = false;
          return {
            'success': true,
            'message': '✓ Successfully registered!\n\nStudent: $studentName\nID: $studentId'
          };
        } catch (e) {
          if (!_isScanning) {
            rethrow;
          }
          await FlutterNfcKit.finish();
          if (e.toString().contains('timeout') || 
              e.toString().contains('lost') ||
              e.toString().contains('disconnect')) {
            continue;
          }
          rethrow;
        }
      }
    } catch (e) {
      await FlutterNfcKit.finish();
      _isScanning = false;
      return {
        'success': false,
        'error': 'EXCEPTION',
        'message': _getUserFriendlyError(e.toString(), 'write data')
      };
    }
  }

  // --- UPDATED: readFromCard ---
  // Now reads from all 4 sectors
  static Future<Map<String, dynamic>> readFromCard() async {
    try {
      while (true) {
        try {
          await _scanCard('read data');

          // Read all 192 bytes from the 4 sectors
          final List<int> allBytes = [];
          for (final int sectorIndex in _dataSectors) {
            await FlutterNfcKit.authenticateSector(sectorIndex, keyA: "FFFFFFFFFFFF");
            final int baseBlock = sectorIndex * 4;
            allBytes.addAll(await FlutterNfcKit.readBlock(baseBlock + 0));
            allBytes.addAll(await FlutterNfcKit.readBlock(baseBlock + 1));
            allBytes.addAll(await FlutterNfcKit.readBlock(baseBlock + 2));
          }
          
          final bytes = Uint8List.fromList(allBytes);
          
          // 1. Check Header
          if (bytes.length < _headerSizeBytes || bytes[0] != _magicByte1 || bytes[1] != _magicByte2) {
            throw 'Card is empty or in wrong format';
          }
          
          // 2. Read 2-byte length
          final int length = (bytes[2] << 8) | bytes[3];
          
          if (length == 0 || length > _maxPayloadBytes) {
            throw 'Card data is corrupted or empty';
          }
          
          // 3. Decode Payload
          final jsonPayload = utf8.decode(bytes.sublist(_headerSizeBytes, _headerSizeBytes + length));
          final data = jsonDecode(jsonPayload) as Map<String, dynamic>;
          
          await FlutterNfcKit.finish();
          _isScanning = false;
          
          // 4. Return all fields
          return {
            'success': true,
            'studentId': data['i'] as String,
            'studentName': data['n'] as String,
            'parentName': data['p'] as String,
            'studentEmail': data['e'] as String? ?? '', // Handle missing data
            'parentPhone': data['ph'] as String? ?? '', // Handle missing data
            'studentAddress': data['a'] as String? ?? '', // Handle missing data
            'jsonPayload': jsonPayload,
          };
        } catch (e) {
          if (!_isScanning) {
            rethrow;
          }
          await FlutterNfcKit.finish();
          if (e.toString().contains('timeout') || 
              e.toString().contains('lost') ||
              e.toString().contains('disconnect')) {
            continue;
          }
          rethrow;
        }
      }
    } catch (e) {
      await FlutterNfcKit.finish();
      _isScanning = false;
      return {
        'success': false,
        'error': _getUserFriendlyError(e.toString(), 'read data'),
      };
    }
  }

  // --- UPDATED: deleteFromCard ---
  // Now erases all 4 sectors
  static Future<Map<String, dynamic>> deleteFromCard() async {
    try {
      while (true) {
        try {
          await _scanCard('erase data');
          final Uint8List emptyBlock = Uint8List(16); // 16 bytes of zeros

          // Loop over all 4 sectors and erase their 3 data blocks
          for (final int sectorIndex in _dataSectors) {
            await FlutterNfcKit.authenticateSector(sectorIndex, keyA: "FFFFFFFFFFFF");
            final int baseBlock = sectorIndex * 4;
            
            await FlutterNfcKit.writeBlock(baseBlock + 0, emptyBlock);
            await FlutterNfcKit.writeBlock(baseBlock + 1, emptyBlock);
            await FlutterNfcKit.writeBlock(baseBlock + 2, emptyBlock);
          }

          await FlutterNfcKit.finish();
          _isScanning = false;
          return {
            'success': true,
            'message': '✓ Card data erased successfully'
          };
        } catch (e) {
          if (!_isScanning) {
            rethrow;
          }
          await FlutterNfcKit.finish();
          if (e.toString().contains('timeout') || 
              e.toString().contains('lost') ||
              e.toString().contains('disconnect')) {
            continue;
          }
          rethrow;
        }
      }
    } catch (e) {
      await FlutterNfcKit.finish();
      _isScanning = false;
      return {
        'success': false,
        'error': _getUserFriendlyError(e.toString(), 'erase data'),
      };
    }
  }
}