"""
Arquitectura del clasificador de LPP basado en EfficientNet-B0.

Estrategia de transfer learning en 2 fases:
  Fase 1: Congelar EfficientNet, entrenar solo la cabeza (capas nuevas)
  Fase 2: Descongelar las ultimas capas de EfficientNet y fine-tune

Por que EfficientNet-B0 y no ResNet o VGG?
  - Es mas liviana (5.3M parametros vs 25M de ResNet-50)
  - Mejor accuracy por parametro (eficiente para exportar a TFLite)
  - Ideal para dispositivos moviles
"""
import tensorflow as tf

from src.config import IMG_SHAPE, NUM_CLASES
from src.data.preprocessing import crear_capas_augmentation


def crear_modelo(
    num_clases: int = NUM_CLASES,
    incluir_augmentation: bool = True,
) -> tf.keras.Model:
    """
    Crea el modelo completo: augmentation + EfficientNet-B0 + cabeza clasificadora.

    Usa input_shape (no input_tensor) para que EfficientNet quede como
    sub-modelo accesible, necesario para descongelar capas en fine-tuning.
    """
    entrada = tf.keras.layers.Input(shape=IMG_SHAPE, name="imagen_input")
    x = entrada

    # Augmentation (se desactiva automaticamente en model.predict)
    if incluir_augmentation:
        augmentation = crear_capas_augmentation()
        x = augmentation(x)

    # EfficientNet-B0 como extractor de features
    # input_shape en vez de input_tensor: asi queda como sub-modelo buscable
    base_model = tf.keras.applications.EfficientNetB0(
        include_top=False,
        weights="imagenet",
        input_shape=IMG_SHAPE,
    )
    base_model.trainable = False
    x = base_model(x)

    # Cabeza clasificadora
    x = tf.keras.layers.GlobalAveragePooling2D(name="gap")(x)
    x = tf.keras.layers.Dropout(0.3, name="dropout_1")(x)
    x = tf.keras.layers.Dense(128, activation="relu", name="dense_intermedia")(x)
    x = tf.keras.layers.Dropout(0.2, name="dropout_2")(x)
    salida = tf.keras.layers.Dense(
        num_clases, activation="softmax", name="clasificador"
    )(x)

    modelo = tf.keras.Model(inputs=entrada, outputs=salida, name="lpp_classifier")
    return modelo


def descongelar_para_finetune(
    modelo: tf.keras.Model,
    capas_a_descongelar: int = 20,
) -> tf.keras.Model:
    """
    Fase 2: Descongela las ultimas N capas de EfficientNet para fine-tuning.
    Busca el sub-modelo con mas de 10 capas (EfficientNet tiene 200+).
    """
    # Buscar sub-modelo grande (EfficientNet), no el Sequential de augmentation (~5 capas)
    base = None
    for layer in modelo.layers:
        if isinstance(layer, tf.keras.Model) and len(layer.layers) > 10:
            base = layer
            break

    if base is None:
        print("No se encontro la capa base de EfficientNet")
        return modelo

    # Descongelar las ultimas N capas
    base.trainable = True
    for capa in base.layers[:-capas_a_descongelar]:
        capa.trainable = False

    total = len(base.layers)
    entrenables = sum(1 for c in base.layers if c.trainable)
    print(f"Fine-tuning: {entrenables}/{total} capas de EfficientNet descongeladas")

    return modelo


def resumen_modelo(modelo: tf.keras.Model) -> None:
    """Imprime un resumen conciso del modelo."""
    total = modelo.count_params()
    entrenables = sum(
        tf.keras.backend.count_params(w)
        for w in modelo.trainable_weights
    )
    no_entrenables = total - entrenables

    print(f"Parametros totales:      {total:>10,}")
    print(f"Parametros entrenables:  {entrenables:>10,}")
    print(f"Parametros congelados:   {no_entrenables:>10,}")
