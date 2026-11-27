"""
Entrenamiento del modelo de clasificacion de LPP.

Estrategia de 2 fases:
  Fase 1: Solo cabeza (pocas epocas, LR alto) -> aprende lo basico
  Fase 2: Fine-tune (mas epocas, LR bajo) -> se ajusta a nuestras imagenes
"""
from pathlib import Path

import numpy as np
import tensorflow as tf
from sklearn.utils.class_weight import compute_class_weight

from src.config import (
    BATCH_SIZE,
    DIR_RAW,
    EPOCHS,
    ES_MIN_DELTA,
    ES_PATIENCE,
    FINE_TUNE_LR,
    LEARNING_RATE,
    RAIZ_PROYECTO,
    SEED,
)
from src.data.dataset import preparar_datasets
from src.models.classifier import (
    crear_modelo,
    descongelar_para_finetune,
    resumen_modelo,
)


def calcular_class_weights(etiquetas: list[int]) -> dict[int, float]:
    """
    Calcula pesos por clase inversamente proporcionales a su frecuencia.

    Si estadio_2 tiene 366 imgs y tejido_profundo tiene 23,
    el peso de tejido_profundo sera ~16x mayor. Asi el modelo
    penaliza mas cuando se equivoca en clases minoritarias.
    """
    clases_unicas = np.unique(etiquetas)
    pesos = compute_class_weight(
        class_weight="balanced",
        classes=clases_unicas,
        y=np.array(etiquetas),
    )
    pesos_dict = {int(c): float(p) for c, p in zip(clases_unicas, pesos)}

    print("Class weights:")
    for clase, peso in sorted(pesos_dict.items()):
        print(f"  clase {clase}: {peso:.3f}")

    return pesos_dict


def crear_callbacks(dir_checkpoints: Path) -> list[tf.keras.callbacks.Callback]:
    """
    Crea los callbacks para monitorear y controlar el entrenamiento.

    - EarlyStopping: para si val_loss no mejora en N epocas (evita overfitting)
    - ModelCheckpoint: guarda el mejor modelo segun val_loss
    - ReduceLROnPlateau: reduce el LR si val_loss se estanca
    """
    dir_checkpoints.mkdir(parents=True, exist_ok=True)

    callbacks = [
        # Parar si no mejora en ES_PATIENCE epocas
        tf.keras.callbacks.EarlyStopping(
            monitor="val_loss",
            patience=ES_PATIENCE,
            min_delta=ES_MIN_DELTA,
            restore_best_weights=True,  # Restaurar el mejor modelo, no el ultimo
            verbose=1,
        ),
        # Guardar solo el mejor modelo
        tf.keras.callbacks.ModelCheckpoint(
            filepath=str(dir_checkpoints / "mejor_modelo.keras"),
            monitor="val_loss",
            save_best_only=True,
            verbose=1,
        ),
        # Reducir LR si val_loss se estanca por 5 epocas
        tf.keras.callbacks.ReduceLROnPlateau(
            monitor="val_loss",
            factor=0.5,      # Reducir LR a la mitad
            patience=5,
            min_lr=1e-7,
            verbose=1,
        ),
    ]

    return callbacks


def entrenar(
    dir_datos: Path = DIR_RAW,
    epochs_fase1: int = 10,
    epochs_fase2: int = EPOCHS,
    batch_size: int = BATCH_SIZE,
) -> tuple[tf.keras.Model, tf.keras.callbacks.History]:
    """
    Ejecuta el entrenamiento completo en 2 fases.

    Retorna el modelo entrenado y el historial de metricas.
    """
    # 1. Preparar datos
    ds_train, ds_val, ds_test, mapeo_idx = preparar_datasets(dir_datos, batch_size)
    num_clases = len(mapeo_idx)

    # 2. Calcular class weights desde los datos de train
    # Necesitamos las etiquetas planas para compute_class_weight
    etiquetas_train = []
    for _, etiq_batch in ds_train.unbatch():
        etiquetas_train.append(int(etiq_batch.numpy()))
    class_weights = calcular_class_weights(etiquetas_train)

    # 3. Crear modelo
    print("\n=== Creando modelo ===")
    modelo = crear_modelo(num_clases=num_clases)
    resumen_modelo(modelo)

    # Directorio para guardar checkpoints
    dir_checkpoints = RAIZ_PROYECTO / "models"

    # =============================================
    # FASE 1: Entrenar solo la cabeza
    # =============================================
    print("\n" + "=" * 50)
    print("  FASE 1: Entrenando cabeza (base congelada)")
    print("=" * 50)

    modelo.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=LEARNING_RATE),
        loss="sparse_categorical_crossentropy",  # Para etiquetas enteras (0,1,2...)
        metrics=["accuracy"],
    )

    historia_fase1 = modelo.fit(
        ds_train,
        validation_data=ds_val,
        epochs=epochs_fase1,
        class_weight=class_weights,
        callbacks=crear_callbacks(dir_checkpoints),
        verbose=1,
    )

    # =============================================
    # FASE 2: Fine-tuning
    # =============================================
    print("\n" + "=" * 50)
    print("  FASE 2: Fine-tuning (ultimas 20 capas)")
    print("=" * 50)

    modelo = descongelar_para_finetune(modelo, capas_a_descongelar=20)
    resumen_modelo(modelo)

    # Recompilar con LR mas bajo para no destruir los pesos pre-entrenados
    modelo.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=FINE_TUNE_LR),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )

    historia_fase2 = modelo.fit(
        ds_train,
        validation_data=ds_val,
        epochs=epochs_fase2,
        class_weight=class_weights,
        callbacks=crear_callbacks(dir_checkpoints),
        verbose=1,
    )

    # 4. Evaluacion final en test set
    print("\n=== Evaluacion en test set ===")
    test_loss, test_acc = modelo.evaluate(ds_test, verbose=0)
    print(f"  Test loss:     {test_loss:.4f}")
    print(f"  Test accuracy: {test_acc:.4f}")

    # 5. Guardar modelo final
    ruta_final = dir_checkpoints / "modelo_final.keras"
    modelo.save(ruta_final)
    print(f"\nModelo guardado en: {ruta_final}")

    return modelo, historia_fase2
