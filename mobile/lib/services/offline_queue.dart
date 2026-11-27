import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/supabase_config.dart';
import '../models/prediccion_local.dart';
import 'image_compressor.dart';
import 'supabase_service.dart';

class SyncResult {
  final int exitosos;
  final int fallidos;
  final List<String> errores;

  const SyncResult({
    required this.exitosos,
    required this.fallidos,
    required this.errores,
  });
}

class OfflineQueue {
  static const String _queueKey = 'pending_predictions_queue';
  static const String _feedbackQueueKey = 'pending_feedback_queue';
  bool _syncing = false;

  Future<void> encolarPrediccion(PrediccionLocal pred) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = prefs.getStringList(_queueKey) ?? [];
    queue.add(pred.serialize());
    await prefs.setStringList(_queueKey, queue);
  }

  Future<void> encolarFeedback({
    required String prediccionId,
    required String labelEnfermera,
    String? zonaAnatomica,
    bool? tieneAposito,
    String? calidadFoto,
    String? turno,
    String? notas,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = prefs.getStringList(_feedbackQueueKey) ?? [];
    queue.add(jsonEncode({
      'prediccionId': prediccionId,
      'labelEnfermera': labelEnfermera,
      'zonaAnatomica': zonaAnatomica,
      'tieneAposito': tieneAposito,
      'calidadFoto': calidadFoto,
      'turno': turno,
      'notas': notas,
    }));
    await prefs.setStringList(_feedbackQueueKey, queue);
  }

  Future<SyncResult> sincronizar() async {
    if (_syncing || !SupabaseConfig.isConfigured) {
      return const SyncResult(exitosos: 0, fallidos: 0, errores: []);
    }
    _syncing = true;

    int exitosos = 0;
    int fallidos = 0;
    final errores = <String>[];

    try {
      // Sincronizar predicciones pendientes
      await _sincronizarPredicciones(
        onSuccess: () => exitosos++,
        onError: (e) {
          fallidos++;
          errores.add(e);
        },
      );

      // Sincronizar feedbacks pendientes
      await _sincronizarFeedbacks(
        onSuccess: () => exitosos++,
        onError: (e) {
          fallidos++;
          errores.add(e);
        },
      );
    } finally {
      _syncing = false;
    }

    return SyncResult(exitosos: exitosos, fallidos: fallidos, errores: errores);
  }

  Future<void> _sincronizarPredicciones({
    required void Function() onSuccess,
    required void Function(String) onError,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = prefs.getStringList(_queueKey) ?? [];
    if (queue.isEmpty) return;

    final pendientes = <String>[];
    final service = SupabaseService.instance;

    for (final item in queue) {
      PrediccionLocal? actual;
      try {
        final pred = PrediccionLocal.deserialize(item);
        actual = pred;

        // 1. Insertar registro
        if (!pred.registroSubido) {
          await service.insertarPrediccion(pred);
          pred.registroSubido = true;
        }

        // 2. Subir imagen
        if (!pred.imagenSubida && File(pred.imagePath).existsSync()) {
          final imageBytes = await File(pred.imagePath).readAsBytes();
          final compressed = await ImageCompressor.compress(imageBytes);

          final storagePath = await service.subirImagen(
            prediccionId: pred.id,
            imagenComprimida: compressed.bytes,
          );

          // 3. Actualizar path
          await service.actualizarImagenPath(
            prediccionId: pred.id,
            storagePath: storagePath,
            ancho: compressed.width,
            alto: compressed.height,
            bytes: compressed.bytes.length,
          );

          pred.imagenSubida = true;
          pred.storagePathRemoto = storagePath;
        }

        onSuccess();
      } catch (e) {
        // Mantener en cola para reintentar, conservando el avance
        pendientes.add(actual?.serialize() ?? item);
        onError(e.toString());
      }
    }

    await prefs.setStringList(_queueKey, pendientes);
  }

  Future<void> _sincronizarFeedbacks({
    required void Function() onSuccess,
    required void Function(String) onError,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = prefs.getStringList(_feedbackQueueKey) ?? [];
    if (queue.isEmpty) return;

    final pendientes = <String>[];
    final service = SupabaseService.instance;

    for (final item in queue) {
      try {
        final data = jsonDecode(item) as Map<String, dynamic>;
        await service.enviarFeedback(
          prediccionId: data['prediccionId'] as String,
          labelEnfermera: data['labelEnfermera'] as String,
          zonaAnatomica: data['zonaAnatomica'] as String?,
          tieneAposito: data['tieneAposito'] as bool?,
          calidadFoto: data['calidadFoto'] as String?,
          turno: data['turno'] as String?,
          notas: data['notas'] as String?,
        );
        onSuccess();
      } catch (e) {
        pendientes.add(item);
        onError(e.toString());
      }
    }

    await prefs.setStringList(_feedbackQueueKey, pendientes);
  }

  Future<int> pendientes() async {
    final prefs = await SharedPreferences.getInstance();
    final preds = prefs.getStringList(_queueKey) ?? [];
    final fbs = prefs.getStringList(_feedbackQueueKey) ?? [];
    return preds.length + fbs.length;
  }

  void iniciarAutoSync() {
    Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((r) => r != ConnectivityResult.none)) {
        sincronizar();
      }
    });
  }
}
