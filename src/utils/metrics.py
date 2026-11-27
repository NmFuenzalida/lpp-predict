"""
Metricas de evaluacion del modelo.

En clasificacion medica no basta con accuracy global.
Necesitamos saber POR CLASE como se comporta el modelo:
  - Precision: de las que predijo como estadio_X, cuantas lo eran realmente?
  - Recall: de todas las estadio_X reales, cuantas detecto?
  - F1-score: balance entre precision y recall
"""
import numpy as np
import tensorflow as tf
from sklearn.metrics import classification_report, confusion_matrix


def obtener_predicciones(
    modelo: tf.keras.Model,
    dataset: tf.data.Dataset,
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """
    Ejecuta el modelo sobre un dataset y retorna predicciones.

    Retorna:
        y_real: etiquetas reales
        y_pred: etiquetas predichas (clase con mayor probabilidad)
        y_proba: probabilidades de cada clase
    """
    y_real = []
    y_proba = []

    for imagenes, etiquetas in dataset:
        predicciones = modelo.predict(imagenes, verbose=0)
        y_proba.append(predicciones)
        y_real.append(etiquetas.numpy())

    y_real = np.concatenate(y_real)
    y_proba = np.concatenate(y_proba)
    y_pred = np.argmax(y_proba, axis=1)

    return y_real, y_pred, y_proba


def generar_reporte(
    y_real: np.ndarray,
    y_pred: np.ndarray,
    nombres_clases: list[str],
) -> str:
    """
    Genera el classification report de sklearn.

    Muestra precision, recall y f1-score por cada estadio.
    """
    # Filtrar solo las clases que aparecen en los datos
    clases_presentes = sorted(set(y_real) | set(y_pred))
    nombres_filtrados = [nombres_clases[i] for i in clases_presentes]

    reporte = classification_report(
        y_real, y_pred,
        labels=clases_presentes,
        target_names=nombres_filtrados,
        digits=3,
        zero_division=0,
    )
    return reporte


def calcular_confusion_matrix(
    y_real: np.ndarray,
    y_pred: np.ndarray,
) -> np.ndarray:
    """
    Calcula la matriz de confusion.

    Filas = clase real, columnas = clase predicha.
    La diagonal muestra las predicciones correctas.
    Fuera de la diagonal = errores (y entre que clases se confunde).
    """
    return confusion_matrix(y_real, y_pred)
