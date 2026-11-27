"""
Configuración centralizada del proyecto LPP.
Todos los parámetros del proyecto están aquí para no tener
"números mágicos" dispersos por el código.
"""
from pathlib import Path

# ============================================
# RUTAS DEL PROYECTO
# ============================================
# Path.resolve() convierte rutas relativas a absolutas.
# Usamos pathlib en vez de strings porque maneja bien
# las diferencias entre Windows (\) y Linux (/).

RAIZ_PROYECTO = Path(__file__).resolve().parent.parent
DIR_DATOS = RAIZ_PROYECTO / "data"
DIR_RAW = DIR_DATOS / "raw"
DIR_PROCESSED = DIR_DATOS / "processed"
DIR_NOTEBOOKS = RAIZ_PROYECTO / "notebooks"
DIR_MODELOS = RAIZ_PROYECTO / "models"

# ============================================
# CATEGORÍAS CLÍNICAS (NPUAP/EPUAP)
# ============================================
# Las 7 categorías de clasificación de LPP.
# El orden importa: el índice de cada categoría será
# la etiqueta numérica que usa el modelo (0, 1, 2...).

CATEGORIAS: list[str] = [
    "estadio_1",        # 0 - Eritema no blanqueable
    "estadio_2",        # 1 - Pérdida parcial del espesor de la piel
    "estadio_3",        # 2 - Pérdida total del espesor de la piel
    "estadio_4",        # 3 - Pérdida total del espesor de los tejidos
    "no_estadiable",    # 4 - Profundidad desconocida
    "tejido_profundo",  # 5 - Lesión de tejidos profundos
    "sin_lesion",       # 6 - Piel sana (control negativo)
    "dai",              # 7 - Dermatitis Asociada a Incontinencia
    "marsi",            # 8 - Lesión por adhesivos médicos
]

NUM_CLASES: int = len(CATEGORIAS)

# Mapeo de nombres en inglés (datasets) a nuestras categorías
# Se usará para remapear datasets que vienen con otros nombres
MAPEO_CATEGORIAS: dict[str, str] = {
    # PIID dataset (carpetas dentro del RAR son "1","2","3","4")
    "1": "estadio_1",
    "2": "estadio_2",
    "3": "estadio_3",
    "4": "estadio_4",
    "Stage-1": "estadio_1",
    "Stage-2": "estadio_2",
    "Stage-3": "estadio_3",
    "Stage-4": "estadio_4",
    "stage_1": "estadio_1",
    "stage_2": "estadio_2",
    "stage_3": "estadio_3",
    "stage_4": "estadio_4",
    # Kaggle pressure-ulcers-stages (nombres reales de carpetas)
    "Stage_I": "estadio_1",
    "Stage_II": "estadio_2",
    "Stage_III": "estadio_3",
    "Stage_IV": "estadio_4",
    "Stage 1": "estadio_1",
    "Stage 2": "estadio_2",
    "Stage 3": "estadio_3",
    "Stage 4": "estadio_4",
    "SDTI": "tejido_profundo",
    "Unstageable": "no_estadiable",
    "DTPI": "tejido_profundo",
    "Deep Tissue": "tejido_profundo",
    # AZH dataset (no distingue estadios, va a revisión manual)
    "pressure": "no_estadiable",
    "Pressure": "no_estadiable",
    # Roboflow / datasets adicionales
    "DTI": "tejido_profundo",
    "dti": "tejido_profundo",
    "deep_tissue": "tejido_profundo",
    "Deep Tissue Injury": "tejido_profundo",
    "deep tissue injury": "tejido_profundo",
    "sdti": "tejido_profundo",
    "Suspected Deep Tissue Injury": "tejido_profundo",
    "stage1": "estadio_1",
    "stage2": "estadio_2",
    "stage3": "estadio_3",
    "stage4": "estadio_4",
    "Stage1": "estadio_1",
    "Stage2": "estadio_2",
    "Stage3": "estadio_3",
    "Stage4": "estadio_4",
    "unstageable": "no_estadiable",
    "Unstageble": "no_estadiable",
    # Genéricos
    "normal": "sin_lesion",
    "healthy": "sin_lesion",
    "Normal": "sin_lesion",
    "Healthy": "sin_lesion",
    "normal_skin": "sin_lesion",
    "healthy_skin": "sin_lesion",
    "no_wound": "sin_lesion",
}

# ============================================
# PARÁMETROS DEL MODELO
# ============================================
# EfficientNet-B0 espera imágenes de 224x224.
# Usamos este tamaño porque es el estándar de la arquitectura
# y da buen balance entre detalle y velocidad de entrenamiento.

IMG_ALTO: int = 224
IMG_ANCHO: int = 224
IMG_CANALES: int = 3  # RGB
IMG_SHAPE: tuple[int, int, int] = (IMG_ALTO, IMG_ANCHO, IMG_CANALES)

# ============================================
# PARÁMETROS DE ENTRENAMIENTO
# ============================================
BATCH_SIZE: int = 32          # Imágenes por lote (32 cabe bien en GPU T4)
EPOCHS: int = 50              # Épocas máximas (early stopping cortará antes)
LEARNING_RATE: float = 1e-3   # Tasa de aprendizaje inicial
FINE_TUNE_LR: float = 1e-5    # LR para fine-tuning (más bajo para no destruir pesos)
SEED: int = 42                # Semilla para reproducibilidad

# Proporción de datos para cada split
# 70% entrenar, 15% validar, 15% testear
TRAIN_SPLIT: float = 0.70
VAL_SPLIT: float = 0.15
TEST_SPLIT: float = 0.15

# ============================================
# EARLY STOPPING Y CALLBACKS
# ============================================
# Patience: cuántas épocas sin mejorar antes de parar.
# Esto evita sobreentrenamiento (overfitting).
ES_PATIENCE: int = 10
ES_MIN_DELTA: float = 0.001  # Mejora mínima para considerar progreso

# ============================================
# ENTORNO
# ============================================
def en_colab() -> bool:
    """Detecta si estamos corriendo en Google Colab."""
    try:
        import google.colab  # noqa: F401
        return True
    except ImportError:
        return False


def obtener_dir_datos() -> Path:
    """
    Retorna la ruta de datos según el entorno.
    En Colab, los datos se montan desde Drive o se descargan al runtime.
    En local, se usan las carpetas del proyecto.
    """
    if en_colab():
        colab_path = Path("/content/data")
        colab_path.mkdir(parents=True, exist_ok=True)
        return colab_path
    return DIR_DATOS
