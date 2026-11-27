"""
Inferencia con modelo TFLite.

Carga el modelo una sola vez en memoria y expone predecir_imagen()
para clasificar fotos de LPP. Usa numpy en vez de TensorFlow completo
para que el servidor sea mas liviano (~50MB vs ~500MB de RAM).
"""
from pathlib import Path

import numpy as np
from PIL import Image

from src.config import CATEGORIAS, IMG_ALTO, IMG_ANCHO, RAIZ_PROYECTO

# Ruta al modelo TFLite (float16 cuantizado, mas liviano)
RUTA_MODELO = RAIZ_PROYECTO / "models" / "modelo_lpp_f16.tflite"


class ClasificadorLPP:
    """
    Clasificador de lesiones por presion usando TFLite.

    Se carga una vez y se reutiliza en cada request.
    Usa ai_edge_litert si esta disponible (recomendado por Google),
    si no, cae a tf.lite.Interpreter como fallback.
    """

    def __init__(self, ruta_modelo: Path = RUTA_MODELO):
        # Cargar modelo como bytes para evitar problemas con tildes en rutas
        modelo_bytes = ruta_modelo.read_bytes()

        # Intentar usar ai_edge_litert (recomendado), fallback a tf.lite
        try:
            from ai_edge_litert.interpreter import Interpreter
            self._interpreter = Interpreter(model_content=modelo_bytes)
        except ImportError:
            import tensorflow as tf
            self._interpreter = tf.lite.Interpreter(model_content=modelo_bytes)

        self._interpreter.allocate_tensors()
        self._input_details = self._interpreter.get_input_details()
        self._output_details = self._interpreter.get_output_details()

    def predecir_imagen(self, imagen: Image.Image) -> dict:
        """
        Clasifica una imagen PIL y retorna predicciones.

        Args:
            imagen: imagen PIL (cualquier tamano, se redimensiona)

        Returns:
            dict con:
                - categoria: nombre de la clase predicha
                - confianza: probabilidad (0-1)
                - probabilidades: dict {categoria: probabilidad} para todas las clases
        """
        # Preprocesar: resize + normalizar igual que en entrenamiento
        imagen = imagen.convert("RGB")
        imagen = imagen.resize((IMG_ANCHO, IMG_ALTO))
        # Sin dividir por 255: EfficientNet normaliza internamente
        arr = np.array(imagen, dtype=np.float32)
        arr = np.expand_dims(arr, axis=0)  # Agregar dimension batch: (1, 224, 224, 3)

        # Ejecutar inferencia
        self._interpreter.set_tensor(self._input_details[0]["index"], arr)
        self._interpreter.invoke()
        salida = self._interpreter.get_tensor(self._output_details[0]["index"])[0]

        # Extraer resultados
        idx_pred = int(np.argmax(salida))
        confianza = float(salida[idx_pred])
        probabilidades = {
            CATEGORIAS[i]: float(salida[i]) for i in range(len(salida))
        }

        return {
            "categoria": CATEGORIAS[idx_pred],
            "confianza": confianza,
            "probabilidades": probabilidades,
        }


# Instancia global (se carga al importar el modulo)
# Si el modelo no existe aun, se crea al primer uso
_clasificador: ClasificadorLPP | None = None


def obtener_clasificador() -> ClasificadorLPP:
    """Retorna el clasificador (singleton). Lo crea si no existe."""
    global _clasificador
    if _clasificador is None:
        _clasificador = ClasificadorLPP()
    return _clasificador


def predecir_imagen(imagen: Image.Image) -> dict:
    """Atajo para clasificar una imagen sin manejar el singleton."""
    return obtener_clasificador().predecir_imagen(imagen)
