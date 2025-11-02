import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ← REPLACE WITH YOUR ACTUAL KEYS
  await Supabase.initialize(
    url: 'https://yzbniohratjwxrfoeeen.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inl6Ym5pb2hyYXRqd3hyZm9lZWVuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjE3MzM4MDgsImV4cCI6MjA3NzMwOTgwOH0.j_h2bv7OKVZHqiyE5J8zPsv2zZA11Xc9IxbB35EbsaQ',
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NFC Student Boarding',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const HomeScreen(),
    );
  }
}