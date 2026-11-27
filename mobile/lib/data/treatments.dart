class Treatment {
  final String descripcion;
  final List<String> objetivos;
  final List<String> intervenciones;
  final List<String> insumos;
  final String frecuencia;
  final String alerta;

  const Treatment({
    required this.descripcion,
    required this.objetivos,
    required this.intervenciones,
    required this.insumos,
    required this.frecuencia,
    required this.alerta,
  });
}

const Map<String, String> categoryDisplayNames = {
  'estadio_1': 'Estadio 1',
  'estadio_2': 'Estadio 2',
  'estadio_3': 'Estadio 3',
  'estadio_4': 'Estadio 4',
  'no_estadiable': 'No Estadiable',
  'tejido_profundo': 'Tejido Profundo',
  'sin_lesion': 'Sin Lesion',
};

const Map<String, String> categorySubtitles = {
  'estadio_1': 'Eritema no blanqueable',
  'estadio_2': 'Perdida parcial del espesor de la piel',
  'estadio_3': 'Perdida total del espesor de la piel',
  'estadio_4': 'Perdida total del espesor de los tejidos',
  'no_estadiable': 'Profundidad desconocida',
  'tejido_profundo': 'Lesion de tejidos profundos (SDTI)',
  'sin_lesion': 'Piel sana',
};

final Map<String, Treatment> treatments = {
  'estadio_1': const Treatment(
    descripcion:
        'Piel intacta con eritema no blanqueable. '
        'La zona puede estar mas caliente, edematosa o indurada.',
    objetivos: [
      'Eliminar la presion sobre la zona',
      'Mantener la piel hidratada',
      'Prevenir progresion a estadio 2',
    ],
    intervenciones: [
      'Reposicionar al paciente cada 2 horas',
      'Aplicar acidos grasos hiperoxigenados (AGHO) en la zona',
      'Colocar aposito de espuma/hidrocoloide fino como proteccion',
      'Revisar superficie de apoyo (colchon antiescaras)',
      'Optimizar nutricion: proteinas y vitamina C',
    ],
    insumos: [
      'AGHO (Corpitol, Mepentol o similar)',
      'Hidrocoloide extrafino o espuma fina',
      'Crema barrera si hay humedad',
    ],
    frecuencia: 'Revision cada turno (8h). Cambio de aposito cada 3-5 dias.',
    alerta: 'Si el eritema no mejora en 48-72h, reevaluar estadio.',
  ),
  'estadio_2': const Treatment(
    descripcion:
        'Perdida parcial del espesor de la piel. '
        'Se presenta como ampolla (flictena) o herida superficial.',
    objetivos: [
      'Mantener ambiente humedo para la cicatrizacion',
      'Proteger el lecho de la herida',
      'Prevenir infeccion',
    ],
    intervenciones: [
      'Lavar con suero fisiologico a baja presion',
      'Si hay flictena intacta: NO reventar, proteger con aposito',
      'Si hay flictena rota: retirar piel muerta, aplicar hidrocoloide',
      'Aplicar aposito de espuma o hidrocoloide segun exudado',
      'Continuar cambios posturales cada 2 horas',
    ],
    insumos: [
      'Suero fisiologico 0.9%',
      'Hidrocoloide (Duoderm, Comfeel o similar)',
      'Espuma de poliuretano (Mepilex, Allevyn o similar)',
      'Gasas esteriles',
    ],
    frecuencia: 'Curacion cada 3-5 dias o si aposito se despega/satura.',
    alerta:
        'Si aparecen signos de infeccion (olor, exudado purulento, fiebre), avisar a medico.',
  ),
  'estadio_3': const Treatment(
    descripcion:
        'Perdida total del espesor de la piel. '
        'Grasa subcutanea visible. Puede haber cavitacion.',
    objetivos: [
      'Desbridar tejido necrotico si existe',
      'Controlar exudado',
      'Promover granulacion desde el fondo',
    ],
    intervenciones: [
      'Lavar con suero fisiologico irrigando la cavidad',
      'Desbridamiento autolitico (hidrogel) o cortante segun protocolo',
      'Rellenar cavidad con alginato o hidrofibra si hay exudado moderado-alto',
      'Cubrir con espuma secundaria',
      'Valorar terapia de presion negativa (VAC) si disponible',
      'Solicitar valoracion nutricional',
    ],
    insumos: [
      'Suero fisiologico 0.9%',
      'Hidrogel (Intrasite, Purilon o similar)',
      'Alginato de calcio (Kaltostat, Sorbalgon o similar)',
      'Hidrofibra (Aquacel o similar)',
      'Espuma de poliuretano como aposito secundario',
    ],
    frecuencia: 'Curacion cada 2-3 dias. Evaluar progresion semanal.',
    alerta:
        'Derivar a equipo de heridas. Si hay exposicion osea o tendinosa, reclasificar.',
  ),
  'estadio_4': const Treatment(
    descripcion:
        'Perdida total del espesor de piel y tejido. '
        'Hueso, tendon o musculo visible o palpable.',
    objetivos: [
      'Manejo multidisciplinario',
      'Desbridamiento del tejido necrotico',
      'Control de infeccion',
      'Promover granulacion',
    ],
    intervenciones: [
      'Derivar a equipo de heridas/cirugia',
      'Desbridamiento quirurgico o cortante segun estado del paciente',
      'Lavar con suero fisiologico irrigando todas las cavidades',
      'Rellenar con alginato o hidrofibra',
      'Aposito secundario de espuma',
      'Considerar terapia VAC',
      'Cultivo de herida si sospecha de infeccion',
      'Optimizar nutricion: proteinas altas, zinc, vitaminas A y C',
    ],
    insumos: [
      'Suero fisiologico 0.9%',
      'Alginato de calcio',
      'Hidrofibra',
      'Espuma de poliuretano',
      'Aposito de plata si infeccion (Aquacel Ag, Acticoat o similar)',
      'Set de curacion esteril',
    ],
    frecuencia: 'Curacion cada 1-2 dias. Evaluacion medica semanal.',
    alerta:
        'Urgente si hay sepsis, osteomielitis o deterioro rapido. Interconsulta cirugia.',
  ),
  'no_estadiable': const Treatment(
    descripcion:
        'Perdida total del espesor de la piel cubierta por '
        'escara (negra/marron) o esfacelo (amarillo). '
        'No se puede determinar el estadio real.',
    objetivos: [
      'Remover tejido necrotico para visualizar lecho',
      'Reclasificar una vez limpio el lecho',
    ],
    intervenciones: [
      'NO desbridar escara seca en talon (actua como cobertura biologica)',
      'En otras zonas: desbridamiento autolitico con hidrogel + aposito oclusivo',
      'Valorar desbridamiento cortante si hay fluctuacion o infeccion',
      'Lavar con suero fisiologico',
      'Una vez limpio el lecho, reclasificar el estadio real',
    ],
    insumos: [
      'Hidrogel (Intrasite, Purilon o similar)',
      'Film transparente o hidrocoloide para ocluir',
      'Suero fisiologico 0.9%',
      'Set de curacion esteril',
    ],
    frecuencia: 'Curacion cada 2-3 dias hasta lograr desbridamiento.',
    alerta: 'Si hay celulitis, crepitacion o mal olor: derivar urgente.',
  ),
  'tejido_profundo': const Treatment(
    descripcion:
        'Lesion por presion de tejido profundo (SDTI). '
        'Piel intacta con area purpura/marron oscuro, o '
        'flictena con sangre. Dano subyacente por presion intensa.',
    objetivos: [
      'Aliviar presion de forma inmediata',
      'Monitorizar evolucion estrecha',
      'Prevenir deterioro a estadio 3-4',
    ],
    intervenciones: [
      'Descargar completamente la zona afectada',
      'Aplicar AGHO o crema barrera',
      'NO masajear la zona (empeora el dano)',
      'Fotografiar y medir cada 24h para seguimiento',
      'Considerar colchon de presion alterna',
      'Si evoluciona a herida abierta, reclasificar estadio',
    ],
    insumos: [
      'AGHO (Corpitol, Mepentol o similar)',
      'Espuma protectora o hidrocoloide fino',
      'Superficie especial de manejo de presion (SEMP)',
    ],
    frecuencia: 'Evaluacion cada turno (8h). Fotografias diarias.',
    alerta:
        'Puede evolucionar rapidamente a estadio 3-4. Vigilancia estrecha.',
  ),
  'sin_lesion': const Treatment(
    descripcion: 'Piel sana, sin evidencia de lesion por presion.',
    objetivos: [
      'Mantener integridad de la piel',
      'Prevenir aparicion de LPP',
    ],
    intervenciones: [
      'Aplicar escala de Braden para evaluar riesgo',
      'Cambios posturales cada 2 horas',
      'Hidratacion de la piel con AGHO',
      'Nutricion adecuada',
      'Manejo de humedad (incontinencia)',
    ],
    insumos: [
      'AGHO',
      'Crema barrera',
      'Superficie de apoyo adecuada segun riesgo',
    ],
    frecuencia: 'Evaluacion de riesgo al ingreso y cada 48h.',
    alerta: 'Si Braden < 14: iniciar protocolo de prevencion intensivo.',
  ),
};

Treatment getTreatment(String category) {
  return treatments[category] ??
      const Treatment(
        descripcion: 'Categoria no reconocida.',
        objetivos: ['Evaluar manualmente'],
        intervenciones: [
          'Solicitar valoracion presencial por equipo de heridas',
        ],
        insumos: [],
        frecuencia: 'N/A',
        alerta: 'Categoria no reconocida, evaluar manualmente.',
      );
}
