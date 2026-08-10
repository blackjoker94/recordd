import 'package:flutter/material.dart';
import 'features/call_recorder/call_recorder_screen.dart';

import 'features/call_recorder/services/recording_repository.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RecordingRepository.init();
  runApp(const RecorddApp());
}

class RecorddApp extends StatelessWidget {
  const RecorddApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Recordd',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A0A0A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFF1744),
          surface: Color(0xFF141414),
        ),
      ),
      home: const CallRecorderScreen(),
    );
  }
}
