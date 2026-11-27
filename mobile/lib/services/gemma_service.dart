import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_gemma/flutter_gemma.dart';

class GemmaResult {
  final String reasoning;
  final String suggestedCategory;
  final bool differsFromBase;

  GemmaResult({
    required this.reasoning,
    required this.suggestedCategory,
    required this.differsFromBase,
  });
}

/// Categorias que entiende el clasificador (ver assets/models/labels.txt).
const Set<String> categoriasValidas = {
  'estadio_1',
  'estadio_2',
  'estadio_3',
  'estadio_4',
  'no_estadiable',
  'tejido_profundo',
  'sin_lesion',
};

final RegExp _marcador = RegExp(r'\[CATEGORIA:\s*(.*?)\]');

/// Categoria propuesta por el LLM, o null si no respondio una valida.
String? extraerCategoria(String respuesta) {
  final valor = _marcador.firstMatch(respuesta)?.group(1)?.trim().toLowerCase();
  return categoriasValidas.contains(valor) ? valor : null;
}

class GemmaService {
  // Singleton para evitar descargas/cargas duplicadas del modelo
  static final GemmaService _instance = GemmaService._internal();
  factory GemmaService() => _instance;
  GemmaService._internal();

  /// Token de Hugging Face, inyectado al compilar. Nunca se escribe en el codigo.
  /// Ojo: queda dentro del APK, usar solo en builds de prueba propios.
  static const String hfToken = String.fromEnvironment('HF_TOKEN');
  static bool get isEnabled => hfToken.isNotEmpty;

  InferenceModel? _model;
  Future<void>? _carga;

  bool get isLoaded => _model != null;

  /// Varias pantallas pueden llamar a init(): todas esperan la misma carga.
  Future<void> init({Function(double)? onProgress}) =>
      _carga ??= _cargar(onProgress).catchError((Object e) {
        _carga = null; // permitir reintento
        throw e;
      });

  Future<void> _cargar(Function(double)? onProgress) async {
    if (!FlutterGemma.hasActiveModel()) {
      await FlutterGemma.installModel(modelType: ModelType.gemmaIt)
          .fromNetwork(
            'https://huggingface.co/google/gemma-3n-E4B-it-litert-preview/resolve/main/gemma-3n-E4B-it-int4.task',
          )
          .withProgress((progress) {
            if (onProgress != null) onProgress(progress / 100);
          })
          .install();
    }

    _model = await FlutterGemma.getActiveModel(
      maxTokens: 1024,
      preferredBackend: PreferredBackend.gpu,
      supportImage: true,
      maxNumImages: 1,
    );
  }

  Future<GemmaResult> analyzeWound({
    required File image,
    required String baseCategory,
  }) async {
    if (_model == null) {
      throw StateError('Gemma no esta cargada.');
    }

    final prompt = """
Analiza esta imagen de una Lesión por Presión (LPP).
El modelo base la clasificó como: $baseCategory.

Instrucciones:
1. Describe brevemente el tejido visible.
2. Confirma si la clasificación es correcta.
3. Termina con [CATEGORIA: x], donde x es exactamente una de:
${categoriasValidas.join(', ')}.
""";

    final Uint8List imageBytes = await image.readAsBytes();

    final userMessage = Message.withImage(
      text: prompt,
      imageBytes: imageBytes,
    );

    final chat = await _model!.createChat(
      supportImage: true,
      modelType: ModelType.gemmaIt,
    );

    final ModelResponse responseObj;
    try {
      await chat.addQuery(userMessage);
      responseObj = await chat.generateChatResponse();
    } finally {
      await chat.close();
    }

    // Cast seguro: verificar tipo antes de extraer el texto
    String response = '';
    if (responseObj is TextResponse) {
      response = responseObj.token;
    } else {
      response = responseObj.toString();
    }

    final suggestedCategory = extraerCategoria(response) ?? baseCategory;

    return GemmaResult(
      reasoning: response.replaceAll(_marcador, '').trim(),
      suggestedCategory: suggestedCategory,
      differsFromBase: suggestedCategory != baseCategory,
    );
  }
}

