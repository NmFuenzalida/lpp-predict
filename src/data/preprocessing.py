"""
Pipeline de preprocesamiento de imagenes para el modelo.

Tres pasos principales:
1. Resize: todas las imagenes al mismo tamano (224x224)
2. Normalizacion: valores de pixeles de [0,255] a [0,1]
3. Data augmentation: variaciones artificiales para aumentar datos
"""
from pathlib import Path

import numpy as np
import tensorflow as tf

from src.config import IMG_ALTO, IMG_ANCHO, SEED


def cargar_y_preprocesar(ruta: str | Path, augmentar: bool = False) -> tf.Tensor:
    """
    Carga una imagen desde disco y la prepara para el modelo.

    Por que 224x224? Es el tamano estandar de EfficientNet-B0.
    Por que dividir entre 255? Los pixeles van de 0-255, pero las
    redes neuronales trabajan mejor con valores entre 0 y 1.
    """
    # Leer archivo como bytes y decodificar a tensor RGB
    imagen = tf.io.read_file(str(ruta))
    imagen = tf.image.decode_jpeg(imagen, channels=3)

    # Resize a 224x224 con interpolacion bilinear (suaviza la imagen al escalar)
    imagen = tf.image.resize(imagen, [IMG_ALTO, IMG_ANCHO])

    # Normalizar: [0, 255] -> [0, 1]
    imagen = imagen / 255.0

    if augmentar:
        imagen = aplicar_augmentation(imagen)

    return imagen


def aplicar_augmentation(imagen: tf.Tensor) -> tf.Tensor:
    """
    Aplica transformaciones aleatorias a una imagen.

    Por que augmentation? Con solo ~1500 imagenes, el modelo podria
    memorizar los datos (overfitting). Al crear variaciones aleatorias,
    el modelo ve "datos nuevos" en cada epoca y aprende patrones
    mas generales.

    Usamos transformaciones que tienen sentido clinico:
    - Rotacion: una LPP se puede fotografiar desde cualquier angulo
    - Flip horizontal: la lesion puede estar en cualquier lado
    - Brillo/contraste: la iluminacion varia entre fotos
    - NO usamos flip vertical porque no es natural en fotos clinicas
    """
    imagen = tf.image.random_flip_left_right(imagen, seed=SEED)
    imagen = tf.image.random_brightness(imagen, max_delta=0.2, seed=SEED)
    imagen = tf.image.random_contrast(imagen, lower=0.8, upper=1.2, seed=SEED)

    # Rotacion aleatoria hasta 20 grados (~0.35 radianes)
    # Simula que la foto no siempre se toma perfectamente alineada
    angulo = tf.random.uniform([], -0.35, 0.35, seed=SEED)
    imagen = rotate_image(imagen, angulo)

    # Asegurar que los valores sigan en [0, 1] despues de las transformaciones
    imagen = tf.clip_by_value(imagen, 0.0, 1.0)

    return imagen


def rotate_image(imagen: tf.Tensor, angulo: tf.Tensor) -> tf.Tensor:
    """Rota una imagen por un angulo en radianes."""
    # tfa (tensorflow-addons) esta deprecado, usamos scipy-style rotation
    # con tf.raw_ops o simplemente con la funcion nativa
    return tf.keras.ops.image.affine_transform(
        tf.expand_dims(imagen, 0),
        # Matriz de transformacion afin 2D para rotacion
        tf.concat([
            tf.cos(angulo)[tf.newaxis],
            -tf.sin(angulo)[tf.newaxis],
            tf.constant([0.0]),
            tf.sin(angulo)[tf.newaxis],
            tf.cos(angulo)[tf.newaxis],
            tf.constant([0.0]),
            tf.constant([0.0, 0.0]),
        ], axis=0),
    )[0]


def crear_capas_augmentation() -> tf.keras.Sequential:
    """
    Crea un bloque de augmentation como capas de Keras.

    Ventaja de usar capas vs funciones: las capas se integran
    directamente en el modelo, asi el augmentation se aplica
    automaticamente durante el entrenamiento y se desactiva
    durante la inferencia (prediccion).
    """
    return tf.keras.Sequential([
        tf.keras.layers.RandomFlip("horizontal"),
        tf.keras.layers.RandomRotation(0.1),         # +/- 10% de 360 = ~36 grados
        tf.keras.layers.RandomZoom(0.15),             # +/- 15% de zoom
        tf.keras.layers.RandomBrightness(0.2),        # +/- 20% de brillo
        tf.keras.layers.RandomContrast(0.2),          # +/- 20% de contraste
    ], name="data_augmentation")


def preprocesar_para_efficientnet(imagen: tf.Tensor) -> tf.Tensor:
    """
    Aplica el preprocesamiento especifico de EfficientNet.

    Cada arquitectura fue entrenada con un preprocesamiento particular.
    EfficientNet espera valores en [0, 255] y aplica su propia
    normalizacion internamente. Pero como nosotros ya normalizamos
    a [0,1], simplemente lo usamos asi con rescaling.
    """
    # EfficientNet de Keras Applications espera valores [0, 255]
    # Si ya normalizamos a [0,1], re-escalamos
    return imagen * 255.0
