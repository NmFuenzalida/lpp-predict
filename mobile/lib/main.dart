import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_gemma/flutter_gemma.dart';

import 'config/supabase_config.dart';
import 'screens/home_screen.dart';
import 'services/gemma_service.dart';
import 'services/offline_queue.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // LLM on-device opcional: solo con --dart-define=HF_TOKEN=...
  if (GemmaService.isEnabled) {
    await FlutterGemma.initialize(huggingFaceToken: GemmaService.hfToken);
  }

  // Inicializar Supabase solo si esta configurado
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
    );
    OfflineQueue().iniciarAutoSync();
  }

  runApp(const LppApp());
}

class LppApp extends StatelessWidget {
  const LppApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LPP Classifier',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF136DEC),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF6F7F8),
        textTheme: GoogleFonts.lexendTextTheme(),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
