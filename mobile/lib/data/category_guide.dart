class CategoryInfo {
  final String id;
  final String title;
  final String description;
  final List<String> keyPoints;
  final String color;

  const CategoryInfo({
    required this.id,
    required this.title,
    required this.description,
    required this.keyPoints,
    required this.color,
  });
}

const Map<String, CategoryInfo> categoryGuide = {
  'estadio_1': CategoryInfo(
    id: 'estadio_1',
    title: 'LPP Estadio 1',
    description: 'Eritema no blanqueable en piel intacta.',
    keyPoints: [
      'Piel roja que NO se pone blanca al presionar.',
      'Generalmente sobre una prominencia ósea.',
      'Suele doler o estar más caliente que el resto.'
    ],
    color: '0xFFFFC107',
  ),
  'estadio_2': CategoryInfo(
    id: 'estadio_2',
    title: 'LPP Estadio 2',
    description: 'Pérdida parcial del espesor de la piel.',
    keyPoints: [
      'Ampolla abierta o cerrada (flictena).',
      'Cama de la herida rosada o roja, húmeda.',
      'Sin tejido adiposo visible.'
    ],
    color: '0xFFFF9800',
  ),
  'estadio_3': CategoryInfo(
    id: 'estadio_3',
    title: 'LPP Estadio 3',
    description: 'Pérdida total del espesor de la piel.',
    keyPoints: [
      'Grasa visible (panículo adiposo).',
      'Puede presentar esfacelo (amarillo).',
      'Sin exposición de músculo/hueso.'
    ],
    color: '0xFFFF5722',
  ),
  'estadio_4': CategoryInfo(
    id: 'estadio_4',
    title: 'LPP Estadio 4',
    description: 'Pérdida total del espesor de piel y tejido.',
    keyPoints: [
      'Músculo, tendón o hueso visible.',
      'Suele presentar cavitaciones o túneles.',
      'Extremadamente alto riesgo de infección.'
    ],
    color: '0xFFF44336',
  ),
  'no_estadiable': CategoryInfo(
    id: 'no_estadiable',
    title: 'No Estadiable',
    description: 'Obstrucción total por tejido necrótico.',
    keyPoints: [
      'Cubierta totalmente por escara u esfacelo.',
      'No se puede ver el fondo de la herida.',
      'Requiere limpieza para clasificar realmente.'
    ],
    color: '0xFF9C27B0',
  ),
  'tejido_profundo': CategoryInfo(
    id: 'tejido_profundo',
    title: 'Tejido Profundo (SDTI)',
    description: 'Daño interno intenso con piel intacta.',
    keyPoints: [
      'Color púrpura, marrón o granate.',
      'Parece un moretón muy oscuro.',
      'Pérdida súbita de tejido en días posteriores.'
    ],
    color: '0xFF880E4F',
  ),
  'dai': CategoryInfo(
    id: 'dai',
    title: 'Dermatitis (DAI)',
    description: 'Dermatitis Asociada a Incontinencia.',
    keyPoints: [
      'Bordes irregulares o difusos.',
      'Piel macerada (blanca/húmeda).',
      'Zona perianal o entre pliegues.'
    ],
    color: '0xFF2196F3',
  ),
  'marsi': CategoryInfo(
    id: 'marsi',
    title: 'Lesión Adhesiva (MARSI)',
    description: 'Lesión relacionada a adhesivos médicos.',
    keyPoints: [
      'Sigue la forma del parche o apósito.',
      'Enrojecimiento lineal o mecánico.',
      'Ocurre al retirar cintas adhesivas.'
    ],
    color: '0xFF009688',
  ),
  'sin_lesion': CategoryInfo(
    id: 'sin_lesion',
    title: 'Sin Lesión / Otros',
    description: 'Piel sana o hallazgos no patológicos.',
    keyPoints: [
      'Piel íntegra y normal.',
      'Lunares, vello, tatuajes.',
      'Otras condiciones no relacionadas a presión.'
    ],
    color: '0xFF4CAF50',
  ),
};
