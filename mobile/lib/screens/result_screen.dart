import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../config/model_version.dart';
import '../config/supabase_config.dart';
import '../data/treatments.dart';
import '../models/prediccion_local.dart';
import '../services/classifier_service.dart';
import '../services/image_compressor.dart';
import '../services/offline_queue.dart';
import '../services/supabase_service.dart';
import '../services/gemma_service.dart';
import 'feedback_screen.dart';

class ResultScreen extends StatefulWidget {
  final String imagePath;
  final ClassifierResult result;

  const ResultScreen({
    super.key,
    required this.imagePath,
    required this.result,
  });

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  late final PrediccionLocal _prediccion;
  bool _subiendo = false;
  bool _feedbackEnviado = false;
  
  // Gemma Logic
  final GemmaService _gemma = GemmaService();
  GemmaResult? _gemmaResult;
  bool _analizandoGemma = false;
  String _errorGemma = '';
  late final Future<void> _subida;

  @override
  void initState() {
    super.initState();
    final esNoConcluyente =
        widget.result.confidence < SupabaseConfig.umbralNoConcluyente;

    _prediccion = PrediccionLocal(
      id: const Uuid().v4(),
      categoriaModelo: widget.result.category,
      confianza: widget.result.confidence,
      probabilidades: widget.result.probabilities,
      esNoConcluyente: esNoConcluyente,
      modeloVersion: ModelVersion.current,
      imagePath: widget.imagePath,
      createdAt: DateTime.now(),
    );

    _subida = _subirEnBackground();
    if (GemmaService.isEnabled) _iniciarAnalisisGemma();
  }

  Future<void> _iniciarAnalisisGemma() async {
    setState(() {
      _analizandoGemma = true;
      _errorGemma = '';
    });

    try {
      await _gemma.init();
      final result = await _gemma.analyzeWound(
        image: File(widget.imagePath),
        baseCategory: widget.result.category,
      );

      if (mounted) {
        setState(() {
          _gemmaResult = result;
          _analizandoGemma = false;
        });
        
        // Si Gemma difiere, actualizamos en Supabase que esta prediccion es "Sospechosa"
        // para revision manual y mejora del dataset
        if (result.differsFromBase) {
          _marcarComoRevisionNecesaria(result.suggestedCategory);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorGemma = 'No se pudo activar Gemma: $e';
          _analizandoGemma = false;
        });
      }
    }
  }

  Future<void> _marcarComoRevisionNecesaria(String sugerenciaGemma) async {
    if (!SupabaseConfig.isConfigured) return;
    try {
      await _subida; // la fila debe existir antes de marcarla
      // ponytail: sin conexion la marca se pierde; encolarla si eso importa
      await SupabaseService.instance.marcarParaRevision(
        prediccionId: _prediccion.id,
        sugerenciaIA: sugerenciaGemma,
        motivo: 'Divergencia con Gemma 3n',
      );
    } catch (e) {
      debugPrint('No se pudo marcar para revision: $e');
    }
  }

  Future<void> _subirEnBackground() async {
    if (!SupabaseConfig.isConfigured) return;

    setState(() => _subiendo = true);
    String? persistentPath;

    try {
      // Copiar imagen a directorio persistente
      final appDir = await getApplicationDocumentsDirectory();
      persistentPath = '${appDir.path}/${_prediccion.id}.jpg';
      await File(widget.imagePath).copy(persistentPath);

      // 1. Insertar registro con path pendiente
      await SupabaseService.instance.insertarPrediccion(_prediccion);
      _prediccion.registroSubido = true;

      // 2. Comprimir y subir imagen
      final imageBytes = await File(persistentPath).readAsBytes();
      final compressed = await ImageCompressor.compress(imageBytes);

      final storagePath = await SupabaseService.instance.subirImagen(
        prediccionId: _prediccion.id,
        imagenComprimida: compressed.bytes,
      );

      // 3. Actualizar path de imagen
      await SupabaseService.instance.actualizarImagenPath(
        prediccionId: _prediccion.id,
        storagePath: storagePath,
        ancho: compressed.width,
        alto: compressed.height,
        bytes: compressed.bytes.length,
      );

      _prediccion.imagenSubida = true;
      _prediccion.storagePathRemoto = storagePath;
      _prediccion.imagenAncho = compressed.width;
      _prediccion.imagenAlto = compressed.height;
      _prediccion.imagenBytes = compressed.bytes.length;

      // Limpiar copia local
      try {
        await File(persistentPath).delete();
      } catch (_) {}
    } catch (e) {
      // Sin conexion: encolar para despues, apuntando a la copia persistente
      if (persistentPath != null && File(persistentPath).existsSync()) {
        _prediccion.imagePath = persistentPath;
      }
      await OfflineQueue().encolarPrediccion(_prediccion);
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  Color _severityColor(String category) {
    switch (category) {
      case 'sin_lesion':
        return Colors.green;
      case 'estadio_1':
        return Colors.amber;
      case 'estadio_2':
        return Colors.orange;
      case 'estadio_3':
        return Colors.deepOrange;
      case 'estadio_4':
        return Colors.red;
      case 'no_estadiable':
        return Colors.purple;
      case 'tejido_profundo':
        return Colors.red.shade900;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final treatment = getTreatment(widget.result.category);
    final displayName =
        categoryDisplayNames[widget.result.category] ?? widget.result.category;
    final subtitle = categorySubtitles[widget.result.category] ?? '';
    final severity = _prediccion.esNoConcluyente
        ? Colors.grey
        : _severityColor(widget.result.category);
    final confidence = (widget.result.confidence * 100).toStringAsFixed(1);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Resultado',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const Spacer(),
                  if (_subiendo)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Banner "No concluyente"
                    if (_prediccion.esNoConcluyente) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.orange[50],
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.orange.shade300),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.help_outline,
                                color: Colors.orange[800], size: 24),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Resultado no concluyente. El modelo no tiene '
                                'suficiente certeza. Se requiere evaluacion '
                                'clinica.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.orange[900],
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Image preview
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.file(
                        File(widget.imagePath),
                        width: double.infinity,
                        height: 220,
                        fit: BoxFit.cover,
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Classification card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: severity.withAlpha(40),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: severity.withAlpha(25),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              displayName,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: severity,
                              ),
                            ),
                          ),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[600],
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.analytics_outlined,
                                  color: severity, size: 20),
                              const SizedBox(width: 6),
                              Text(
                                _prediccion.esNoConcluyente
                                    ? 'Confianza: $confidence% (no concluyente)'
                                    : 'Confianza: $confidence%',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: severity,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // Confidence bar
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: widget.result.confidence,
                              backgroundColor: Colors.grey[200],
                              color: severity,
                              minHeight: 8,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Boton de feedback
                    if (SupabaseConfig.isConfigured && !_feedbackEnviado)
                      SizedBox(
                        width: double.infinity,
                        child: _prediccion.esNoConcluyente
                            ? ElevatedButton.icon(
                                icon: const Icon(
                                    Icons.rate_review_outlined,
                                    size: 20),
                                label: const Text(
                                    'Indicar clasificacion correcta'),
                                onPressed: _irAFeedback,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      Theme.of(context).colorScheme.primary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              )
                            : OutlinedButton.icon(
                                icon: const Icon(
                                    Icons.rate_review_outlined,
                                    size: 20),
                                label:
                                    const Text('Corregir clasificacion'),
                                onPressed: _irAFeedback,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.grey[700],
                                  side:
                                      BorderSide(color: Colors.grey[300]!),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                      ),

                    if (_feedbackEnviado)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.green[50],
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.check_circle_outline,
                                color: Colors.green[700], size: 20),
                            const SizedBox(width: 8),
                            Text(
                              'Correccion registrada',
                              style: TextStyle(
                                color: Colors.green[700],
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
 
                    const SizedBox(height: 20),

                    // SECTION: GEMMA 4 REASONING
                    if (GemmaService.isEnabled) ...[
                      _buildGemmaSection(),
                      const SizedBox(height: 20),
                    ],

                    // Disclaimer si es no concluyente
                    if (_prediccion.esNoConcluyente) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.amber[50],
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'El siguiente tratamiento es orientativo. '
                          'Confirme la clasificacion antes de aplicar.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.amber[900],
                            fontStyle: FontStyle.italic,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],

                    // Treatment info
                    _buildSection(
                      context,
                      'Descripcion',
                      Icons.description_outlined,
                      child: Text(
                        treatment.descripcion,
                        style: const TextStyle(fontSize: 14, height: 1.5),
                      ),
                    ),

                    _buildSection(
                      context,
                      'Objetivos',
                      Icons.track_changes_outlined,
                      child: Column(
                        children: treatment.objetivos
                            .map((o) => _bulletItem(o))
                            .toList(),
                      ),
                    ),

                    _buildSection(
                      context,
                      'Intervenciones',
                      Icons.medical_services_outlined,
                      child: Column(
                        children: treatment.intervenciones
                            .map((i) => _bulletItem(i))
                            .toList(),
                      ),
                    ),

                    _buildSection(
                      context,
                      'Insumos Necesarios',
                      Icons.inventory_2_outlined,
                      child: Column(
                        children: treatment.insumos
                            .map((i) => _bulletItem(i))
                            .toList(),
                      ),
                    ),

                    _buildSection(
                      context,
                      'Frecuencia',
                      Icons.schedule_outlined,
                      child: Text(
                        treatment.frecuencia,
                        style: const TextStyle(fontSize: 14, height: 1.5),
                      ),
                    ),

                    // Alert card
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 20),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.red[50],
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              color: Colors.red[700], size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Alerta',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: Colors.red[700],
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  treatment.alerta,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.red[800],
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Disclaimer
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Text(
                        'Esta herramienta es de apoyo educativo y NO reemplaza el juicio clinico profesional.',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey[500],
                          fontStyle: FontStyle.italic,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGemmaSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F0FF), // Soft purple for AI
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.purple.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: Colors.purple, size: 20),
              const SizedBox(width: 8),
              Text(
                'Segunda lectura: Gemma 3n',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Colors.purple[900],
                  fontSize: 16,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.purple[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'LOCAL',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.purple),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_analizandoGemma)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.purple)),
                    SizedBox(height: 8),
                    Text('Analizando tejido localmente...', style: TextStyle(fontSize: 12, color: Colors.purple)),
                  ],
                ),
              ),
            )
          else if (_errorGemma.isNotEmpty)
            Text(_errorGemma, style: const TextStyle(color: Colors.red, fontSize: 13))
          else if (_gemmaResult != null) ...[
            Text(
              _gemmaResult!.reasoning,
              style: TextStyle(fontSize: 14, color: Colors.purple[900], height: 1.5),
            ),
            if (_gemmaResult!.differsFromBase) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.info_outline, color: Colors.orange, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Gemma sugiere una categoría distinta:',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.orange[900]),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          categoryDisplayNames[widget.result.category] ?? '',
                          style: const TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey),
                        ),
                        const Icon(Icons.arrow_right_alt, color: Colors.orange),
                        Text(
                          categoryDisplayNames[_gemmaResult!.suggestedCategory] ?? '',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (SupabaseConfig.isConfigured) ElevatedButton(
                      onPressed: () => _aceptarSugerenciaGemma(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 36),
                      ),
                      child: const Text('Aceptar sugerencia de Gemma'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  void _aceptarSugerenciaGemma() async {
    if (_gemmaResult == null) return;
    
    // Aquí implementamos la lógica de feedback automático
    setState(() => _subiendo = true);
    
    try {
      await SupabaseService.instance.corregirPrediccion(
        prediccionId: _prediccion.id,
        nuevaCategoria: _gemmaResult!.suggestedCategory,
        comentario: 'Aceptada sugerencia de Gemma 3n',
      );
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gracias. Tu feedback ayudará a balancear el modelo.')),
        );
        Navigator.pop(context); // Volvemos al inicio tras corregir
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al guardar feedback: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  void _irAFeedback() async {
    final resultado = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FeedbackScreen(prediccion: _prediccion),
      ),
    );
    if (resultado == true && mounted) {
      setState(() => _feedbackEnviado = true);
    }
  }

  Widget _buildSection(
    BuildContext context,
    String title,
    IconData icon, {
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(10),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _bulletItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Colors.grey,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 14, height: 1.4)),
          ),
        ],
      ),
    );
  }
}
