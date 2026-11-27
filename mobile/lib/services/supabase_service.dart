import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/prediccion_local.dart';

class SupabaseService {
  static SupabaseService? _instance;
  SupabaseService._();

  static SupabaseService get instance {
    _instance ??= SupabaseService._();
    return _instance!;
  }

  SupabaseClient get _client => Supabase.instance.client;

  /// Inserta el registro de prediccion (sin feedback aun).
  Future<void> insertarPrediccion(PrediccionLocal pred) async {
    // insert (no upsert): la clave anon no tiene permiso de lectura ni update
    try {
      await _client.from(SupabaseConfig.tableName).insert({
      'id': pred.id,
      'categoria_modelo': pred.categoriaModelo,
      'confianza': pred.confianza,
      'probabilidades': pred.probabilidades,
      'es_no_concluyente': pred.esNoConcluyente,
      'modelo_version': pred.modeloVersion,
      'imagen_storage_path': pred.storagePathRemoto ?? 'pendiente',
      'imagen_ancho': pred.imagenAncho,
      'imagen_alto': pred.imagenAlto,
      'imagen_bytes': pred.imagenBytes,
      });
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow; // ya estaba subida (reintento)
    }
  }

  /// Sube imagen comprimida a Storage. Retorna el path remoto.
  Future<String> subirImagen({
    required String prediccionId,
    required Uint8List imagenComprimida,
  }) async {
    final now = DateTime.now();
    final path =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/$prediccionId.jpg';

    try {
      await _client.storage.from(SupabaseConfig.storageBucket).uploadBinary(
            path,
            imagenComprimida,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
    } on StorageException catch (e) {
      if (e.statusCode != '409') rethrow; // ya estaba subida (reintento)
    }

    return path;
  }

  /// Actualiza el path de imagen despues de subirla a Storage.
  Future<void> actualizarImagenPath({
    required String prediccionId,
    required String storagePath,
    int? ancho,
    int? alto,
    int? bytes,
  }) async {
    await _client.rpc('actualizar_imagen_path', params: {
      'p_prediccion_id': prediccionId,
      'p_storage_path': storagePath,
      'p_ancho': ancho,
      'p_alto': alto,
      'p_bytes': bytes,
    });
  }

  /// Envia el feedback de la enfermera via RPC segura.
  Future<bool> enviarFeedback({
    required String prediccionId,
    required String labelEnfermera,
    String? zonaAnatomica,
    bool? tieneAposito,
    String? calidadFoto,
    String? turno,
    String? notas,
  }) async {
    final result = await _client.rpc('enviar_feedback', params: {
      'p_prediccion_id': prediccionId,
      'p_label_enfermera': labelEnfermera,
      'p_zona_anatomica': zonaAnatomica,
      'p_tiene_aposito': tieneAposito,
      'p_calidad_foto': calidadFoto,
      'p_turno': turno,
      'p_notas': notas,
    });
    return result as bool? ?? false;
  }

  /// Marca una prediccion donde el LLM discrepa, para revision humana.
  Future<void> marcarParaRevision({
    required String prediccionId,
    required String sugerenciaIA,
    required String motivo,
  }) async {
    await _client.rpc('marcar_revision', params: {
      'p_prediccion_id': prediccionId,
      'p_sugerencia': sugerenciaIA,
      'p_motivo': motivo,
    });
  }

  /// Registra una correccion (aceptacion de sugerencia de Gemma).
  Future<void> corregirPrediccion({
    required String prediccionId,
    required String nuevaCategoria,
    String? comentario,
  }) async {
    // Esto equivale a un feedback de alta calidad
    await enviarFeedback(
      prediccionId: prediccionId,
      labelEnfermera: nuevaCategoria,
      notas: 'CORRECCION_GEMMA: $comentario',
    );
  }
}
