import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Screen3 extends StatefulWidget {
  const Screen3({super.key});

  @override
  State<Screen3> createState() => _Screen3State();
}

class _Screen3State extends State<Screen3> {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController ageController = TextEditingController();
  final TextEditingController idController = TextEditingController();
  
  List<Map<String, dynamic>> databaseRecords = [];
  bool isLoadingData = false;

  @override
  void dispose() {
    nameController.dispose();
    ageController.dispose();
    idController.dispose();
    super.dispose();
  }

  Future<void> sendToDatabase() async {
    if (nameController.text.isEmpty || ageController.text.isEmpty || idController.text.isEmpty) {
      _showAlert('Please fill all fields', isSuccess: false);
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
        
        // Clear fields after successful insert
        nameController.clear();
        ageController.clear();
        idController.clear();
        
        // Refresh data list if it's currently displayed
        if (databaseRecords.isNotEmpty) {
          fetchDataFromDatabase();
        }
      }
    } catch (e) {
      if (mounted) {
        _showAlert('Database insert failed: $e', isSuccess: false);
      }
    }
  }

  Future<void> fetchDataFromDatabase() async {
    setState(() => isLoadingData = true);
    
    try {
      final response = await Supabase.instance.client
          .from('nfc_data')
          .select()
          .order('created_at', ascending: false);
      
      setState(() {
        databaseRecords = List<Map<String, dynamic>>.from(response);
        isLoadingData = false;
      });
      
      if (mounted) {
        _showAlert('Data fetched successfully! Found ${databaseRecords.length} records', isSuccess: true);
      }
    } catch (e) {
      setState(() => isLoadingData = false);
      if (mounted) {
        _showAlert('Failed to fetch data: $e', isSuccess: false);
      }
    }
  }

  Future<void> deleteFromDatabase(int id, String name) async {
    bool confirm = false;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Confirm Delete'),
        content: Text('Are you sure you want to delete "$name" from the database?'),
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
    
    if (!confirm) return;

    try {
      final response = await Supabase.instance.client
          .from('nfc_data')
          .delete()
          .eq('id', id)
          .select();
      
      print('Delete response: $response'); // Debug log
      
      if (mounted) {
        if (response.isEmpty) {
          _showAlert('Delete failed: Record not found or no permission', isSuccess: false);
        } else {
          _showAlert('Record deleted successfully!', isSuccess: true);
          fetchDataFromDatabase(); // Refresh the list
        }
      }
    } catch (e) {
      print('Delete error: $e'); // Debug log
      if (mounted) {
        _showAlert('Delete failed: $e', isSuccess: false);
      }
    }
  }

  void _showAlert(String message, {required bool isSuccess}) {
    if (!mounted) return;
    
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(
              isSuccess ? Icons.check_circle : Icons.error,
              color: isSuccess ? Colors.green : Colors.red,
            ),
            const SizedBox(width: 10),
            const Text('Info'),
          ],
        ),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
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
              Colors.orange.shade600,
              Colors.deepOrange.shade700,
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
                    const Text(
                      'Direct Entry',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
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
                        Container(
                          padding: const EdgeInsets.all(30),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.edit_note,
                            size: 60,
                            color: Colors.orange.shade700,
                          ),
                        ),
                        const SizedBox(height: 30),
                        const Text(
                          'Enter data manually',
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.grey,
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
                          label: 'Send to Database',
                          icon: Icons.cloud_upload,
                          color: Colors.orange.shade600,
                          onPressed: sendToDatabase,
                        ),
                        const SizedBox(height: 12),
                        _buildActionButton(
                          label: 'Show Database Records',
                          icon: Icons.list_alt,
                          color: Colors.blue.shade600,
                          onPressed: fetchDataFromDatabase,
                        ),
                        const SizedBox(height: 24),
                        if (isLoadingData)
                          const CircularProgressIndicator(),
                        if (!isLoadingData && databaseRecords.isNotEmpty)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Database Records:',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 16),
                              ...databaseRecords.map((record) => _buildRecordCard(record)),
                            ],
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

  Widget _buildRecordCard(Map<String, dynamic> record) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record['name'] ?? 'N/A',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Age: ${record['age'] ?? 'N/A'}',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
                Text(
                  'ID: ${record['card_id'] ?? 'N/A'}',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: () => deleteFromDatabase(
              record['id'],
              record['name'] ?? 'Unknown',
            ),
          ),
        ],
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
          prefixIcon: Icon(icon, color: Colors.orange.shade700),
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
    required VoidCallback onPressed,
  }) {
    return Container(
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color, color.withOpacity(0.7)],
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.3),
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