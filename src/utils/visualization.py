"""
Visualizaciones para evaluacion del modelo.
"""
import numpy as np
import matplotlib.pyplot as plt
import seaborn as sns


def graficar_confusion_matrix(
    cm: np.ndarray,
    nombres_clases: list[str],
    titulo: str = "Matriz de Confusion",
    normalizar: bool = True,
) -> None:
    """
    Grafica la matriz de confusion como heatmap.

    Si normalizar=True, muestra porcentajes en vez de conteos.
    Asi puedes comparar clases con distinta cantidad de imagenes.
    """
    if normalizar:
        # Dividir cada fila por su total para obtener porcentajes
        cm_plot = cm.astype(float) / cm.sum(axis=1, keepdims=True)
        cm_plot = np.nan_to_num(cm_plot)  # Evitar division por cero
        fmt = ".1%"
    else:
        cm_plot = cm
        fmt = "d"

    # La confusion matrix puede tener menos clases que nombres_clases
    # (ej: sin_lesion tiene 0 imagenes y no aparece en la matrix)
    n_clases_cm = cm.shape[0]
    clases_con_datos = [i for i in range(n_clases_cm) if cm.sum(axis=1)[i] > 0 or cm.sum(axis=0)[i] > 0]
    cm_filtrado = cm_plot[np.ix_(clases_con_datos, clases_con_datos)]
    nombres_filtrados = [nombres_clases[i] for i in clases_con_datos if i < len(nombres_clases)]

    fig, ax = plt.subplots(figsize=(10, 8))
    sns.heatmap(
        cm_filtrado,
        annot=True,
        fmt=fmt,
        cmap="Blues",
        xticklabels=nombres_filtrados,
        yticklabels=nombres_filtrados,
        ax=ax,
        square=True,
        linewidths=0.5,
    )
    ax.set_title(titulo, fontsize=14)
    ax.set_ylabel("Clase Real")
    ax.set_xlabel("Clase Predicha")
    plt.xticks(rotation=30, ha="right")
    plt.yticks(rotation=0)
    plt.tight_layout()
    plt.show()


def graficar_curvas_entrenamiento(
    historia,
    titulo: str = "",
) -> None:
    """
    Grafica accuracy y loss de entrenamiento vs validacion.

    Si las curvas de train y val divergen mucho = overfitting.
    Si ambas suben/bajan juntas = buen entrenamiento.
    """
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(14, 5))

    ax1.plot(historia.history["accuracy"], label="Train", linewidth=2)
    ax1.plot(historia.history["val_accuracy"], label="Val", linewidth=2)
    ax1.set_title(f"{titulo} - Accuracy")
    ax1.set_xlabel("Epoca")
    ax1.set_ylabel("Accuracy")
    ax1.legend()
    ax1.grid(True, alpha=0.3)

    ax2.plot(historia.history["loss"], label="Train", linewidth=2)
    ax2.plot(historia.history["val_loss"], label="Val", linewidth=2)
    ax2.set_title(f"{titulo} - Loss")
    ax2.set_xlabel("Epoca")
    ax2.set_ylabel("Loss")
    ax2.legend()
    ax2.grid(True, alpha=0.3)

    plt.tight_layout()
    plt.show()


def graficar_predicciones_ejemplo(
    modelo,
    dataset,
    mapeo_idx: dict[int, str],
    n_ejemplos: int = 8,
) -> None:
    """
    Muestra imagenes con su prediccion vs la clase real.
    Verde = correcto, Rojo = incorrecto.
    Util para entender visualmente donde falla el modelo.
    """
    imagenes_todas, etiquetas_todas = [], []
    for imgs, etqs in dataset.take(1):
        imagenes_todas = imgs.numpy()
        etiquetas_todas = etqs.numpy()

    n = min(n_ejemplos, len(imagenes_todas))
    predicciones = modelo.predict(imagenes_todas[:n], verbose=0)

    fig, axes = plt.subplots(2, n // 2, figsize=(4 * (n // 2), 8))
    axes = axes.flatten()

    for i in range(n):
        ax = axes[i]
        ax.imshow(imagenes_todas[i])

        real = mapeo_idx.get(int(etiquetas_todas[i]), "?")
        pred_idx = np.argmax(predicciones[i])
        pred = mapeo_idx.get(pred_idx, "?")
        confianza = predicciones[i][pred_idx] * 100

        correcto = int(etiquetas_todas[i]) == pred_idx
        color = "green" if correcto else "red"

        ax.set_title(f"Real: {real}\nPred: {pred} ({confianza:.0f}%)",
                     color=color, fontsize=9)
        ax.axis("off")

    plt.suptitle("Predicciones del modelo", fontsize=14)
    plt.tight_layout()
    plt.show()
