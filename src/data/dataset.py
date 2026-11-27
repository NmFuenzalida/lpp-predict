"""
Creacion de datasets para entrenamiento, validacion y test.

Concepto clave: DATA LEAKAGE
Si una imagen de test se filtra al entrenamiento, el modelo la "memoriza"
y las metricas son falsamente optimistas. Por eso dividimos ANTES de
cualquier augmentation, y usamos seeds fijos para reproducibilidad.
"""
from pathlib import Path

import numpy as np
import tensorflow as tf
from sklearn.model_selection import train_test_split

from src.config import (
    BATCH_SIZE,
    CATEGORIAS,
    DIR_RAW,
    IMG_ALTO,
    IMG_ANCHO,
    SEED,
    TEST_SPLIT,
    TRAIN_SPLIT,
    VAL_SPLIT,
)


def _imagen_valida(ruta: Path) -> bool:
    """Verifica que un archivo es una imagen valida que TF puede leer."""
    try:
        from PIL import Image
        img = Image.open(ruta)
        img.verify()
        return True
    except Exception:
        return False


def obtener_rutas_y_etiquetas(
    dir_datos: Path = DIR_RAW,
    validar: bool = True,
) -> tuple[list[str], list[int], dict[int, str]]:
    """
    Escanea las carpetas de categorias y retorna las rutas de imagenes
    con sus etiquetas numericas. Filtra imagenes corruptas.

    Retorna:
        rutas: lista de paths absolutos a cada imagen
        etiquetas: lista de indices (0=estadio_1, 1=estadio_2, ...)
        mapeo_idx: diccionario {indice: nombre_categoria}
    """
    extensiones = {".jpg", ".jpeg", ".png", ".bmp", ".tiff", ".webp"}
    rutas: list[str] = []
    etiquetas: list[int] = []
    mapeo_idx: dict[int, str] = {}
    corruptas = 0

    for idx, categoria in enumerate(CATEGORIAS):
        mapeo_idx[idx] = categoria
        carpeta = dir_datos / categoria

        if not carpeta.exists():
            continue

        for archivo in carpeta.iterdir():
            if archivo.suffix.lower() in extensiones:
                if validar and not _imagen_valida(archivo):
                    corruptas += 1
                    continue
                rutas.append(str(archivo))
                etiquetas.append(idx)

    if corruptas > 0:
        print(f"  Advertencia: {corruptas} imagenes corruptas filtradas")
    print(f"Total: {len(rutas)} imagenes validas en {len(mapeo_idx)} categorias")
    return rutas, etiquetas, mapeo_idx


def dividir_datos(
    rutas: list[str],
    etiquetas: list[int],
) -> dict[str, tuple[list[str], list[int]]]:
    """
    Divide los datos en train/val/test con estratificacion.

    Estratificacion significa que cada split mantiene la misma
    proporcion de clases que el dataset original. Sin esto,
    podrias terminar con un test set sin estadio_4 por ejemplo.
    """
    # Primer split: separar test del resto
    rutas_resto, rutas_test, etiq_resto, etiq_test = train_test_split(
        rutas, etiquetas,
        test_size=TEST_SPLIT,
        random_state=SEED,
        stratify=etiquetas,  # Mantener proporcion de clases
    )

    # Segundo split: separar validacion del train
    # VAL_SPLIT es relativo al total, asi que ajustamos la proporcion
    val_relativo = VAL_SPLIT / (TRAIN_SPLIT + VAL_SPLIT)

    rutas_train, rutas_val, etiq_train, etiq_val = train_test_split(
        rutas_resto, etiq_resto,
        test_size=val_relativo,
        random_state=SEED,
        stratify=etiq_resto,
    )

    splits = {
        "train": (rutas_train, etiq_train),
        "val": (rutas_val, etiq_val),
        "test": (rutas_test, etiq_test),
    }

    # Reporte
    for nombre, (r, e) in splits.items():
        print(f"  {nombre:<6}: {len(r):>5} imagenes")

    return splits


def crear_dataset_tf(
    rutas: list[str],
    etiquetas: list[int],
    batch_size: int = BATCH_SIZE,
    augmentar: bool = False,
    shuffle: bool = True,
) -> tf.data.Dataset:
    """
    Crea un tf.data.Dataset optimizado para entrenamiento.

    Por que tf.data y no cargar todo en memoria?
    Con 1500+ imagenes de 224x224x3, necesitarias ~700MB de RAM.
    tf.data carga las imagenes bajo demanda (lazy loading) y usa
    prefetch para cargar el siguiente batch mientras la GPU procesa
    el actual. Esto maximiza el uso de GPU.
    """
    def cargar_imagen(ruta: tf.Tensor, etiqueta: tf.Tensor):
        """Lee y preprocesa una imagen individual."""
        imagen = tf.io.read_file(ruta)
        # decode_image maneja jpg, png, bmp automaticamente
        imagen = tf.image.decode_image(imagen, channels=3, expand_animations=False)
        imagen = tf.image.resize(imagen, [IMG_ALTO, IMG_ANCHO])
        # Solo convertir a float32, SIN dividir por 255
        # EfficientNet tiene su propia capa de normalizacion interna
        # que espera pixeles en rango [0, 255]
        imagen = tf.cast(imagen, tf.float32)
        return imagen, etiqueta

    # Crear dataset base desde listas
    dataset = tf.data.Dataset.from_tensor_slices((rutas, etiquetas))

    if shuffle:
        dataset = dataset.shuffle(buffer_size=len(rutas), seed=SEED)

    # Cargar imagenes en paralelo (AUTOTUNE deja que TF decida cuantos hilos usar)
    dataset = dataset.map(cargar_imagen, num_parallel_calls=tf.data.AUTOTUNE)

    # Agrupar en batches y prefetch (cargar siguiente batch anticipadamente)
    dataset = dataset.batch(batch_size)
    dataset = dataset.prefetch(tf.data.AUTOTUNE)

    return dataset


def preparar_datasets(
    dir_datos: Path = DIR_RAW,
    batch_size: int = BATCH_SIZE,
) -> tuple[tf.data.Dataset, tf.data.Dataset, tf.data.Dataset, dict[int, str]]:
    """
    Funcion principal: carga datos, divide y crea datasets listos para entrenar.

    Retorna:
        ds_train, ds_val, ds_test, mapeo_idx
    """
    print("=== Preparando datasets ===")

    # 1. Obtener rutas y etiquetas
    rutas, etiquetas, mapeo_idx = obtener_rutas_y_etiquetas(dir_datos)

    # 2. Dividir en train/val/test
    splits = dividir_datos(rutas, etiquetas)

    # 3. Crear tf.data.Datasets
    # Train: con shuffle (orden aleatorio cada epoca)
    # Val y Test: sin shuffle (para metricas reproducibles)
    ds_train = crear_dataset_tf(
        *splits["train"], batch_size=batch_size, shuffle=True,
    )
    ds_val = crear_dataset_tf(
        *splits["val"], batch_size=batch_size, shuffle=False,
    )
    ds_test = crear_dataset_tf(
        *splits["test"], batch_size=batch_size, shuffle=False,
    )

    print("Datasets listos.\n")
    return ds_train, ds_val, ds_test, mapeo_idx
