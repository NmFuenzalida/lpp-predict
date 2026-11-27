import 'dart:convert';

class PrediccionLocal {
  final String id;
  final String categoriaModelo;
  final double confianza;
  final Map<String, double> probabilidades;
  final bool esNoConcluyente;
  final String modeloVersion;
  String imagePath;
  final DateTime createdAt;

  String? labelEnfermera;
  String? zonaAnatomica;
  bool? tieneAposito;
  String? calidadFoto;
  String? turno;
  String? notasEnfermera;
  DateTime? feedbackAt;

  bool imagenSubida;
  bool registroSubido;
  bool feedbackSubido;
  String? storagePathRemoto;
  int? imagenAncho;
  int? imagenAlto;
  int? imagenBytes;

  PrediccionLocal({
    required this.id,
    required this.categoriaModelo,
    required this.confianza,
    required this.probabilidades,
    required this.esNoConcluyente,
    required this.modeloVersion,
    required this.imagePath,
    required this.createdAt,
    this.imagenSubida = false,
    this.registroSubido = false,
    this.feedbackSubido = false,
    this.storagePathRemoto,
    this.imagenAncho,
    this.imagenAlto,
    this.imagenBytes,
    this.labelEnfermera,
    this.zonaAnatomica,
    this.tieneAposito,
    this.calidadFoto,
    this.turno,
    this.notasEnfermera,
    this.feedbackAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'categoriaModelo': categoriaModelo,
        'confianza': confianza,
        'probabilidades': probabilidades,
        'esNoConcluyente': esNoConcluyente,
        'modeloVersion': modeloVersion,
        'imagePath': imagePath,
        'createdAt': createdAt.toIso8601String(),
        'imagenSubida': imagenSubida,
        'registroSubido': registroSubido,
        'feedbackSubido': feedbackSubido,
        'storagePathRemoto': storagePathRemoto,
        'imagenAncho': imagenAncho,
        'imagenAlto': imagenAlto,
        'imagenBytes': imagenBytes,
        'labelEnfermera': labelEnfermera,
        'zonaAnatomica': zonaAnatomica,
        'tieneAposito': tieneAposito,
        'calidadFoto': calidadFoto,
        'turno': turno,
        'notasEnfermera': notasEnfermera,
        'feedbackAt': feedbackAt?.toIso8601String(),
      };

  factory PrediccionLocal.fromJson(Map<String, dynamic> json) {
    return PrediccionLocal(
      id: json['id'] as String,
      categoriaModelo: json['categoriaModelo'] as String,
      confianza: (json['confianza'] as num).toDouble(),
      probabilidades: (json['probabilidades'] as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, (v as num).toDouble())),
      esNoConcluyente: json['esNoConcluyente'] as bool,
      modeloVersion: json['modeloVersion'] as String,
      imagePath: json['imagePath'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      imagenSubida: json['imagenSubida'] as bool? ?? false,
      registroSubido: json['registroSubido'] as bool? ?? false,
      feedbackSubido: json['feedbackSubido'] as bool? ?? false,
      storagePathRemoto: json['storagePathRemoto'] as String?,
      imagenAncho: json['imagenAncho'] as int?,
      imagenAlto: json['imagenAlto'] as int?,
      imagenBytes: json['imagenBytes'] as int?,
      labelEnfermera: json['labelEnfermera'] as String?,
      zonaAnatomica: json['zonaAnatomica'] as String?,
      tieneAposito: json['tieneAposito'] as bool?,
      calidadFoto: json['calidadFoto'] as String?,
      turno: json['turno'] as String?,
      notasEnfermera: json['notasEnfermera'] as String?,
      feedbackAt: json['feedbackAt'] != null
          ? DateTime.parse(json['feedbackAt'] as String)
          : null,
    );
  }

  String serialize() => jsonEncode(toJson());

  factory PrediccionLocal.deserialize(String data) =>
      PrediccionLocal.fromJson(jsonDecode(data) as Map<String, dynamic>);
}
