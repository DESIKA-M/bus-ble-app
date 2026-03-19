// lib/main.dart
// Entry point for the BLE Bus Identification System.
//
// The app is intentionally single-screen and voice-first.
// No back navigation, no complex routing — just one screen that
// orchestrates TTS → STT → BLE in a continuous loop.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Force portrait — BLE assistive apps should not rotate.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  // Maximise screen real estate — hide status bar for immersion.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // Set the log level for flutter_blue_plus (none in production).
  FlutterBluePlus.setLogLevel(LogLevel.none);

  runApp(const BusBleApp());
}

class BusBleApp extends StatelessWidget {
  const BusBleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bus Finder',
      debugShowCheckedModeBanner: false,

      // Accessibility: larger base text scale.
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.1)),
          child: child!,
        );
      },

      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4FC3F7),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        // High-contrast dark theme for low-vision users.
        scaffoldBackgroundColor: const Color(0xFF0D1117),
      ),

      home: const HomeScreen(),
    );
  }
}
