import 'package:flutter/material.dart';

void main() {
  runApp(const PeakItApp());
}

class PeakItApp extends StatelessWidget {
  const PeakItApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PEAK-IT',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF111111),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF6C20),
          brightness: Brightness.dark,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Center(
          child: Text(
            'PEAK-IT',
            style: TextStyle(
              color: Color(0xFFFF6C20),
              fontSize: 36,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
            ),
          ),
        ),
      ),
    );
  }
}