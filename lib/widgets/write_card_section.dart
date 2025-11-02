import 'package:flutter/material.dart';

class WriteCardSection extends StatelessWidget {
  final TextEditingController studentIdController;
  final TextEditingController studentNameController;
  final TextEditingController parentNameController;
  // --- NEW: Add controllers for new fields ---
  final TextEditingController studentEmailController;
  final TextEditingController parentPhoneController;
  final TextEditingController studentAddressController;
  final VoidCallback onWrite;
  final bool isLoading;

  const WriteCardSection({
    super.key,
    required this.studentIdController,
    required this.studentNameController,
    required this.parentNameController,
    // --- NEW: Accept controllers in constructor ---
    required this.studentEmailController,
    required this.parentPhoneController,
    required this.studentAddressController,
    required this.onWrite,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withAlpha(26),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.edit_note,
                    color: Color(0xFF6366F1),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Register New Card',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'Required Info',
              style: theme.textTheme.titleMedium
                  ?.copyWith(color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: studentIdController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Student ID *',
                hintText: 'e.g., 1001',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: studentNameController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Student Name *',
                hintText: 'Full name',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: parentNameController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Parent Name *',
                hintText: 'Guardian name',
                prefixIcon: Icon(Icons.family_restroom_outlined),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Optional Info',
              style: theme.textTheme.titleMedium
                  ?.copyWith(color: theme.colorScheme.secondary),
            ),
            const SizedBox(height: 12),
            // --- NEW: Add TextFields for new fields ---
            TextField(
              controller: studentEmailController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Student Email',
                hintText: 'student@example.com',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: parentPhoneController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Parent Phone',
                hintText: '+1 234 567 890',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: studentAddressController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Student Address',
                hintText: '123 Main St, City',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
              keyboardType: TextInputType.streetAddress,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: isLoading ? null : onWrite,
              icon: const Icon(Icons.nfc),
              label: const Text('Write to Card'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFF6366F1).withAlpha(77),
              ),
            ),
          ],
        ),
      ),
    );
  }
}