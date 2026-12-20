import 'package:flutter/material.dart';

import 'ai.dart';
import 'sohbet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Ai.i.baslat();
  } catch (_) {
    // Başlatma hatası sohbet ekranında gösterilir.
  }
  runApp(const DartexAiApp());
}

class DartexAiApp extends StatelessWidget {
  const DartexAiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dartex AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF26A69A),
      ),
      home: const SohbetSayfasi(),
    );
  }
}
