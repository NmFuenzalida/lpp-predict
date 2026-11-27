import 'dart:io';

import 'package:flutter/material.dart';

import '../data/treatments.dart';
import '../data/category_guide.dart';
import '../models/prediccion_local.dart';
import '../services/offline_queue.dart';
import '../services/supabase_service.dart';

class FeedbackScreen extends StatefulWidget {
  final PrediccionLocal prediccion;

  const FeedbackScreen({super.key, required this.prediccion});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  String? _labelSeleccionado;
  String? _zonaAnatomica;
  bool? _tieneAposito;
  String? _calidadFoto;
  String? _turno;
  final _notasController = TextEditingController();
  bool _enviando = false;

  static const Map<String, String> _zonasAnatomicas = {
    'sacro': 'Sacro',
    'talon_izq': 'Talon izquierdo',
    'talon_der': 'Talon derecho',
    'trocanter_izq': 'Trocanter izquierdo',
    'trocanter_der': 'Trocanter derecho',
    'isquion_izq': 'Isquion izquierdo',
    'isquion_der': 'Isquion derecho',
    'occipital': 'Occipital',
    'escapula_izq': 'Escapula izquierda',
    'escapula_der': 'Escapula derecha',
    'codo_izq': 'Codo izquierdo',
    'codo_der': 'Codo derecho',
    'maleolo_izq': 'Maleolo izquierdo',
    'maleolo_der': 'Maleolo derecho',
    'otra': 'Otra zona',
  };

  static const Map<String, String> _calidadesFoto = {
    'buena': 'Buena',
    'aceptable': 'Aceptable',
    'mala': 'Mala',
    'borrosa': 'Borrosa',
    'oscura': 'Oscura',
  };

  static const Map<String, String> _turnos = {
    'manana': 'Manana',
    'tarde': 'Tarde',
    'noche': 'Noche',
  };

  @override
  void initState() {
    super.initState();
    // Pre-seleccionar la categoria del modelo solo si no es "no concluyente"
    if (!widget.prediccion.esNoConcluyente) {
      _labelSeleccionado = widget.prediccion.categoriaModelo;
    }
  }

  @override
  void dispose() {
    _notasController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final confidence =
        (widget.prediccion.confianza * 100).toStringAsFixed(1);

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
                    onPressed: () => Navigator.pop(context, false),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Corregir clasificacion',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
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
                    // Mini preview de imagen
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        File(widget.prediccion.imagePath),
                        width: double.infinity,
                        height: 140,
                        fit: BoxFit.cover,
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Prediccion del modelo
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'El modelo predijo: '
                        '${categoryDisplayNames[widget.prediccion.categoriaModelo] ?? widget.prediccion.categoriaModelo} '
                        '($confidence%)',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[700],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),

                    if (widget.prediccion.esNoConcluyente) ...[
                      const SizedBox(height: 12),
                      Text(
                        'El modelo no pudo clasificar con certeza esta imagen. '
                        'Por favor, indique la clasificacion correcta.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.orange[800],
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),

                    // Clasificacion correcta (obligatorio)
                    Text(
                      'Clasificacion correcta *',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[800],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildCategoryGrid(context),

                    const SizedBox(height: 20),

                    // Zona anatomica (opcional)
                    _buildSectionLabel('Zona anatomica'),
                    const SizedBox(height: 8),
                    _buildDropdown<String>(
                      value: _zonaAnatomica,
                      hint: 'Seleccionar zona (opcional)',
                      items: _zonasAnatomicas.entries
                          .map((e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _zonaAnatomica = v),
                    ),

                    const SizedBox(height: 20),

                    // Tiene aposito
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildSectionLabel('Tiene aposito visible?'),
                        Switch(
                          value: _tieneAposito ?? false,
                          onChanged: (v) =>
                              setState(() => _tieneAposito = v),
                          activeColor: primaryColor,
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Calidad de la foto (opcional)
                    _buildSectionLabel('Calidad de la foto'),
                    const SizedBox(height: 8),
                    _buildDropdown<String>(
                      value: _calidadFoto,
                      hint: 'Seleccionar calidad (opcional)',
                      items: _calidadesFoto.entries
                          .map((e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _calidadFoto = v),
                    ),

                    const SizedBox(height: 20),

                    // Turno (opcional)
                    _buildSectionLabel('Turno'),
                    const SizedBox(height: 8),
                    _buildDropdown<String>(
                      value: _turno,
                      hint: 'Seleccionar turno (opcional)',
                      items: _turnos.entries
                          .map((e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ))
                          .toList(),
                      onChanged: (v) => setState(() => _turno = v),
                    ),

                    const SizedBox(height: 20),

                    // Notas (opcional)
                    _buildSectionLabel('Notas adicionales'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _notasController,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: InputDecoration(
                        hintText: 'Opcional. Sin nombres, RUT ni datos del paciente',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding: const EdgeInsets.all(14),
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Boton enviar
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _labelSeleccionado != null && !_enviando
                            ? _enviarFeedback
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 2,
                        ),
                        child: _enviando
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Enviar correccion',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Boton "El modelo acerto"
                    if (!widget.prediccion.esNoConcluyente)
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: TextButton(
                          onPressed: _enviando ? null : _confirmarCorrecto,
                          child: Text(
                            'El modelo acerto, no necesita correccion',
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: Colors.grey[800],
      ),
    );
  }

  Widget _buildDropdown<T>({
    required T? value,
    required String hint,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey[300]!),
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          hint: Text(hint, style: TextStyle(color: Colors.grey[500])),
          isExpanded: true,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildCategoryGrid(BuildContext context) {
    return Column(
      children: categoryGuide.entries.map((entry) {
        final info = entry.value;
        final isSelected = _labelSeleccionado == entry.key;
        final color = Color(int.parse(info.color));

        return GestureDetector(
          onTap: () => setState(() => _labelSeleccionado = entry.key),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isSelected ? color.withAlpha(20) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? color : Colors.grey[300]!,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        info.title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isSelected ? color : Colors.black87,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        info.description,
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 13,
                        ),
                      ),
                      if (isSelected) ...[
                        const SizedBox(height: 8),
                        ...info.keyPoints.map((p) => Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Row(
                                children: [
                                  const Icon(Icons.check, size: 14, color: Colors.green),
                                  const SizedBox(width: 6),
                                  Expanded(
                                      child: Text(p,
                                          style: const TextStyle(fontSize: 11))),
                                ],
                              ),
                            )),
                      ],
                    ],
                  ),
                ),
                if (isSelected)
                  const Icon(Icons.check_circle, color: Colors.green, size: 20),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Future<void> _enviarFeedback() async {
    if (_labelSeleccionado == null) return;

    setState(() => _enviando = true);

    try {
      await SupabaseService.instance.enviarFeedback(
        prediccionId: widget.prediccion.id,
        labelEnfermera: _labelSeleccionado!,
        zonaAnatomica: _zonaAnatomica,
        tieneAposito: _tieneAposito,
        calidadFoto: _calidadFoto,
        turno: _turno,
        notas: _notasController.text.isEmpty
            ? null
            : _notasController.text,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Correccion enviada. Gracias!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      // Sin conexion: encolar
      await OfflineQueue().encolarFeedback(
        prediccionId: widget.prediccion.id,
        labelEnfermera: _labelSeleccionado!,
        zonaAnatomica: _zonaAnatomica,
        tieneAposito: _tieneAposito,
        calidadFoto: _calidadFoto,
        turno: _turno,
        notas: _notasController.text.isEmpty
            ? null
            : _notasController.text,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Sin conexion. Se enviara automaticamente.'),
            backgroundColor: Colors.orange,
          ),
        );
        Navigator.pop(context, true);
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _confirmarCorrecto() async {
    setState(() => _enviando = true);

    try {
      await SupabaseService.instance.enviarFeedback(
        prediccionId: widget.prediccion.id,
        labelEnfermera: widget.prediccion.categoriaModelo,
        zonaAnatomica: _zonaAnatomica,
        tieneAposito: _tieneAposito,
        calidadFoto: _calidadFoto,
        turno: _turno,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Confirmacion registrada. Gracias!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      await OfflineQueue().encolarFeedback(
        prediccionId: widget.prediccion.id,
        labelEnfermera: widget.prediccion.categoriaModelo,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Sin conexion. Se enviara automaticamente.'),
            backgroundColor: Colors.orange,
          ),
        );
        Navigator.pop(context, true);
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }
}
