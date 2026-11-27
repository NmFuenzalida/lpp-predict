"""
Pipeline de reentrenamiento con nuevas imagenes.

Flujo:
  1. Agregar fotos nuevas a data/nuevas/{categoria}/
  2. Ejecutar este script (o notebook 06)
  3. Las integra al dataset, reentrena el modelo y exporta TFLite

No entrena desde cero: parte del mejor modelo existente y hace
fine-tuning con los datos nuevos + los anteriores combinados.
"""
from pathlib import Path
from shutil import copy2

import numpy as np
import tensorflow as tf

from src.config import (
    BATCH_SIZE,
    CATEGORIAS,
    DIR_RAW,
    FINE_TUNE_LR,
    IMG_ALTO,
    IMG_ANCHO,
    RAIZ_PROYECTO,
    SEED,
)
from src.data.dataset import preparar_datasets
from src.models.train import calcular_class_weights, crear_callbacks


# Carpeta donde el usuario pone fotos nuevas, organizadas por categoria
DIR_NUEVAS = RAIZ_PROYECTO / "data" / "nuevas"


def integrar_imagenes_nuevas(dir_nuevas: Path = DIR_NUEVAS) -> int:
    """
    Mueve imagenes de data/nuevas/{categoria}/ a data/raw/{categoria}/.

    Renombra con prefijo 'local_' para identificar imagenes propias.
    Retorna la cantidad de imagenes integradas.
    """
    extensiones = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}
    total = 0

    for categoria in CATEGORIAS:
        carpeta_origen = dir_nuevas / categoria
        carpeta_destino = DIR_RAW / categoria

        if not carpeta_origen.exists():
            continue

        carpeta_destino.mkdir(parents=True, exist_ok=True)

        for archivo in carpeta_origen.iterdir():
            if archivo.suffix.lower() not in extensiones:
                continue

            # Prefijo local_ + nombre original para no pisar archivos existentes
            nombre_nuevo = f"local_{archivo.name}"
            destino = carpeta_destino / nombre_nuevo

            if destino.exists():
                continue

            copy2(archivo, destino)
            total += 1

    print(f"Imagenes nuevas integradas: {total}")
    return total


def reentrenar(
    epocas: int = 20,
    batch_size: int = BATCH_SIZE,
) -> tf.keras.Model:
    """
    Reentrena el modelo existente con todos los datos (originales + nuevos).

    Usa fine-tuning: descongela las ultimas capas y entrena con learning
    rate bajo para no destruir lo que ya aprendio.
    """
    dir_modelos = RAIZ_PROYECTO / "models"

    # 1. Cargar mejor modelo existente
    ruta_modelo = dir_modelos / "mejor_modelo.keras"
    if not ruta_modelo.exists():
        ruta_modelo = dir_modelos / "modelo_final.keras"

    print(f"Cargando modelo base: {ruta_modelo}")
    modelo = tf.keras.models.load_model(ruta_modelo)

    # 2. Preparar datasets (ahora incluyen las imagenes nuevas)
    ds_train, ds_val, ds_test, mapeo_idx = preparar_datasets(DIR_RAW, batch_size)

    # 3. Calcular class weights actualizados
    etiquetas_train = []
    for _, etqs in ds_train:
        etiquetas_train.extend(etqs.numpy().tolist())
    class_weights = calcular_class_weights(np.array(etiquetas_train))

    # 4. Fine-tuning con learning rate bajo
    modelo.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=FINE_TUNE_LR),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )

    callbacks = crear_callbacks(dir_modelos)

    print(f"\nReentrenando por {epocas} epocas...")
    historia = modelo.fit(
        ds_train,
        validation_data=ds_val,
        epochs=epocas,
        class_weight=class_weights,
        callbacks=callbacks,
    )

    # 5. Guardar modelo reentrenado
    ruta_final = dir_modelos / "modelo_final.keras"
    modelo.save(ruta_final)
    print(f"Modelo guardado: {ruta_final}")

    # 6. Evaluar en test
    loss, acc = modelo.evaluate(ds_test, verbose=0)
    print(f"Test accuracy post-reentrenamiento: {acc:.1%}")

    return modelo


def exportar_tflite_reentrenado() -> Path:
    """Exporta el modelo reentrenado a TFLite float16."""
    dir_modelos = RAIZ_PROYECTO / "models"
    ruta_modelo = dir_modelos / "mejor_modelo.keras"
    if not ruta_modelo.exists():
        ruta_modelo = dir_modelos / "modelo_final.keras"

    modelo = tf.keras.models.load_model(ruta_modelo)

    converter = tf.lite.TFLiteConverter.from_keras_model(modelo)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    converter.target_spec.supported_types = [tf.float16]
    tflite_bytes = converter.convert()

    ruta_tflite = dir_modelos / "modelo_lpp_f16.tflite"
    ruta_tflite.write_bytes(tflite_bytes)
    print(f"TFLite exportado: {ruta_tflite} ({len(tflite_bytes) / 1024 / 1024:.1f} MB)")
    return ruta_tflite


def pipeline_reentrenamiento(epocas: int = 20) -> None:
    """
    Pipeline completo: integrar nuevas imagenes → reentrenar → exportar TFLite.

    Uso:
      1. Poner fotos en data/nuevas/{categoria}/
      2. Ejecutar esta funcion
      3. El modelo actualizado queda en models/
    """
    print("=== PIPELINE DE REENTRENAMIENTO ===\n")

    # Paso 1: Integrar imagenes nuevas
    n_nuevas = integrar_imagenes_nuevas()
    if n_nuevas == 0:
        print("No hay imagenes nuevas en data/nuevas/. Agrega fotos y reintenta.")
        return

    # Paso 2: Reentrenar
    reentrenar(epocas=epocas)

    # Paso 3: Exportar TFLite
    exportar_tflite_reentrenado()

    print("\n=== REENTRENAMIENTO COMPLETADO ===")
    print("Copiar modelo_lpp_f16.tflite a la app movil.")
