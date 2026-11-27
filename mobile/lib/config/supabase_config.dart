class SupabaseConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );
  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String storageBucket = 'feedback-images';
  static const String tableName = 'predicciones';

  static const double umbralNoConcluyente = 0.60;

  static const int maxImageDimension = 1024;
  static const int jpegQuality = 75;
  static const int maxFileSizeBytes = 2 * 1024 * 1024;

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}
