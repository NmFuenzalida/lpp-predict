# Datos del Proyecto LPP

## Estructura
- `raw/` — Imágenes originales organizadas por categoría (no se suben a git)
- `processed/` — Imágenes preprocesadas listas para el modelo

## Categorías
| Carpeta | Estadio | Descripción |
|---------|---------|-------------|
| estadio_1 | I | Eritema no blanqueable |
| estadio_2 | II | Pérdida parcial del espesor de la piel |
| estadio_3 | III | Pérdida total del espesor de la piel |
| estadio_4 | IV | Pérdida total del espesor de los tejidos |
| no_estadiable | — | Profundidad desconocida |
| tejido_profundo | — | Lesión de tejidos profundos |
| sin_lesion | — | Piel sana (control) |

## Cómo obtener los datos
Ejecutar `python download_datasets.py` desde la raíz del proyecto.
