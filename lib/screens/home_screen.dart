// lib/screens/home_screen.dart
// Primary (and only) screen of the app.
//
// Orchestrates the full voice-driven flow:
//   1. On mount → TTS prompt → STT listen
//   2. On speech result → BLE scan
//   3. On BLE match → TTS announce + vibrate
//
// UI is intentionally minimal — large status text readable at a glance,
// with the entire screen acting as a visual status indicator.

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vibration/vibration.dart';

import '../services/ble_service.dart';
import '../services/speech_service.dart';
import '../services/tts_service.dart';

/// Enumeration of the app's operational states — drives both UI and TTS.
enum AppState {
  idle,
  requestingPermissions,
  prompting,   // TTS is speaking the initial prompt
  listening,   // STT is active
  scanning,    // BLE scanning is in progress
  detected,    // Bus matched and announced
  error,
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  // ── Services ──────────────────────────────────────────────────────────────
  final TtsService _tts = TtsService();
  final SpeechService _speech = SpeechService();
  final BleService _ble = BleService();

  // ── State ─────────────────────────────────────────────────────────────────
  AppState _appState = AppState.idle;
  String _recognisedInput = '';
  String _statusMessage = 'Starting up…';
  String _detectedBus = '';

  // ── Animation ─────────────────────────────────────────────────────────────
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  // ─────────────────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _setupPulseAnimation();
    _setupServices();
    _startFlow();
  }

  void _setupPulseAnimation() {
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  // ── Service wiring ────────────────────────────────────────────────────────

  void _setupServices() {
    // Speech-to-Text callbacks
    _speech.onResult = (text) {
      // User said something — store it and begin BLE scan.
      setState(() {
        _recognisedInput = text;
        _statusMessage = 'Heard: "$text"\nScanning for bus…';
      });
      _startBleScan(text);
    };

    _speech.onError = (error) {
      _setStatus(AppState.error, 'Mic error: $error\nTap to retry.');
      _tts.speak('Could not hear you. Please try again.');
    };

    _speech.onListeningState = (isListening) {
      if (isListening) {
        _setStatus(AppState.listening, 'Listening…\nSay a bus number or location.');
      }
    };

    // BLE callbacks
    _ble.onStatus = (status) {
      if (mounted && _appState == AppState.scanning) {
        setState(() => _statusMessage = status);
      }
    };

    _ble.onBusMatched = (busRoute, avgRssi) async {
      // Bus detected — announce and vibrate.
      final announced = await _tts.announceArrival();
      if (announced) {
        _setStatus(AppState.detected, 'Bus $busRoute detected!\nRSSI: ${avgRssi.toStringAsFixed(1)} dBm');
        setState(() => _detectedBus = busRoute);
        _vibrate();
      }
    };
  }

  // ── Main flow ─────────────────────────────────────────────────────────────

  Future<void> _startFlow() async {
    _setStatus(AppState.requestingPermissions, 'Requesting permissions…');

    final granted = await _requestPermissions();
    if (!granted) {
      _setStatus(AppState.error, 'Permissions denied.\nCannot operate without BLE and microphone access.');
      await _tts.speak('Permissions denied. Please grant Bluetooth and microphone access in Settings.');
      return;
    }

    await _tts.init();
    final speechAvailable = await _speech.init();

    if (!speechAvailable) {
      _setStatus(AppState.error, 'Speech recognition not available on this device.');
      await _tts.speak('Speech recognition is not available on this device.');
      return;
    }

    // ── TTS prompt ─────────────────────────────────────────────────────────
    _setStatus(AppState.prompting, 'Please say a bus number or location…');
    await _tts.speak('Please say bus number or location');

    // ── Immediately start STT ──────────────────────────────────────────────
    await _startListening();
  }

  Future<void> _startListening() async {
    _setStatus(AppState.listening, 'Listening…\nSay a bus number or location.');
    await _speech.startListening();
  }

  Future<void> _startBleScan(String target) async {
    _setStatus(AppState.scanning, 'Scanning for "$target"…');
    await _ble.startScan(target);
  }

  // ── Permissions ───────────────────────────────────────────────────────────

  Future<bool> _requestPermissions() async {
  // Request each permission individually for better compatibility
  final mic = await Permission.microphone.request();
  final location = await Permission.locationWhenInUse.request();
  final btScan = await Permission.bluetoothScan.request();
  final btConnect = await Permission.bluetoothConnect.request();

  return mic.isGranted &&
      location.isGranted &&
      btScan.isGranted &&
      btConnect.isGranted;
}

  // ── Helpers ───────────────────────────────────────────────────────────────

  void _setStatus(AppState state, String message) {
    if (!mounted) return;
    setState(() {
      _appState = state;
      _statusMessage = message;
    });
  }

  Future<void> _vibrate() async {
    if (await Vibration.hasVibrator() ?? false) {
      // Three short pulses — universally recognised attention pattern.
      Vibration.vibrate(pattern: [0, 300, 200, 300, 200, 300]);
    }
  }

  /// Allow user to tap the screen to restart the flow from the listening step.
  Future<void> _onScreenTap() async {
    if (_appState == AppState.scanning || _appState == AppState.detected) {
      await _ble.stopScan();
    }
    setState(() {
      _recognisedInput = '';
      _detectedBus = '';
    });
    await _tts.speak('Please say bus number or location');
    await _startListening();
  }

  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColour,
      body: GestureDetector(
        onTap: _onScreenTap,
        behavior: HitTestBehavior.opaque,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildHeader(),
                _buildCentreIcon(),
                _buildStatusArea(),
                _buildHint(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── UI sub-widgets ────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Column(
      children: [
        Text(
          'Bus Finder',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: _foregroundColour,
          ),
          semanticsLabel: 'Bus Finder application',
        ),
        const SizedBox(height: 4),
        Text(
          'Assistive BLE Navigation',
          style: TextStyle(
            fontSize: 13,
            letterSpacing: 2,
            color: _foregroundColour.withOpacity(0.55),
          ),
        ),
      ],
    );
  }

  Widget _buildCentreIcon() {
    return ScaleTransition(
      scale: _appState == AppState.listening ? _pulseAnimation
          : AlwaysStoppedAnimation(1.0),
      child: Container(
        width: 160,
        height: 160,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _iconBackground,
          boxShadow: [
            BoxShadow(
              color: _accentColour.withOpacity(0.35),
              blurRadius: 48,
              spreadRadius: 8,
            ),
          ],
        ),
        child: Icon(
          _centreIcon,
          size: 76,
          color: _accentColour,
          semanticLabel: _iconSemanticsLabel,
        ),
      ),
    );
  }

  Widget _buildStatusArea() {
    return Column(
      children: [
        // State chip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: _accentColour.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _accentColour.withOpacity(0.4)),
          ),
          child: Text(
            _stateLabel,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
              color: _accentColour,
            ),
          ),
        ),

        const SizedBox(height: 20),

        // Main status message
        Text(
          _statusMessage,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w500,
            height: 1.5,
            color: _foregroundColour,
          ),
          semanticsLabel: _statusMessage,
        ),

        // Recognised input display
        if (_recognisedInput.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Target: "$_recognisedInput"',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: _foregroundColour.withOpacity(0.65),
              letterSpacing: 0.5,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildHint() {
    return Text(
      'Tap anywhere to restart listening',
      style: TextStyle(
        fontSize: 12,
        color: _foregroundColour.withOpacity(0.35),
        letterSpacing: 0.8,
      ),
    );
  }

  // ── Theming helpers ───────────────────────────────────────────────────────

  Color get _backgroundColour {
    return switch (_appState) {
      AppState.detected => const Color(0xFF0A2A1A),
      AppState.error    => const Color(0xFF2A0A0A),
      _                 => const Color(0xFF0D1117),
    };
  }

  Color get _accentColour {
    return switch (_appState) {
      AppState.listening => const Color(0xFF4FC3F7), // Blue — active mic
      AppState.scanning  => const Color(0xFFFFA726), // Amber — searching
      AppState.detected  => const Color(0xFF66BB6A), // Green — found
      AppState.error     => const Color(0xFFEF5350), // Red — error
      _                  => const Color(0xFF90A4AE), // Grey — idle
    };
  }

  Color get _foregroundColour => const Color(0xFFECEFF1);
  Color get _iconBackground => _accentColour.withOpacity(0.12);

  IconData get _centreIcon {
    return switch (_appState) {
      AppState.listening => Icons.mic,
      AppState.scanning  => Icons.bluetooth_searching,
      AppState.detected  => Icons.directions_bus,
      AppState.error     => Icons.error_outline,
      _                  => Icons.mic_none,
    };
  }

  String get _iconSemanticsLabel {
    return switch (_appState) {
      AppState.listening => 'Microphone active',
      AppState.scanning  => 'Bluetooth scanning',
      AppState.detected  => 'Bus detected',
      AppState.error     => 'Error',
      _                  => 'Idle',
    };
  }

  String get _stateLabel {
    return switch (_appState) {
      AppState.idle                  => 'IDLE',
      AppState.requestingPermissions => 'PERMISSIONS',
      AppState.prompting             => 'PROMPTING',
      AppState.listening             => 'LISTENING',
      AppState.scanning              => 'SCANNING',
      AppState.detected              => 'BUS DETECTED',
      AppState.error                 => 'ERROR',
    };
  }

  // ─────────────────────────────────────────────────────────────────────────
  @override
  void dispose() {
    _pulseController.dispose();
    _tts.dispose();
    _ble.dispose();
    super.dispose();
  }
}
