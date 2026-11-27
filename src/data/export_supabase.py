"""
Exportacion de imagenes corregidas desde Supabase para reentrenamiento.

Flujo:
  1. Conectar a Supabase con service_role key (NO anon key)
  2. Consultar predicciones con feedback de enfermera, no excluidas
  3. Descargar imagenes de Storage
  4. Guardar en data/nuevas/{label_enfermera}/ (la categoria de la ENFERMERA)
  5. Generar reporte de estadisticas

Uso:
  python -m src.data.export_supabase
  python -m src.data.export_supabase --desde 2026-02-01
  python -m src.data.export_supabase --solo-no-concluyentes
"""
import argparse
import json
import os
from collections import Counter
from datetime import datetime
from pathlib import Path

from dotenv import load_dotenv
from supabase import Client, create_client

from src.config import CATEGORIAS, RAIZ_PROYECTO

DIR_NUEVAS = RAIZ_PROYECTO / "data" / "nuevas"
REGISTRO_EXPORTADAS = RAIZ_PROYECTO / "data" / "exportadas.json"


def conectar_supabase() -> Client:
    """Conecta usando service_role key (desde .env)."""
    load_dotenv()

    url = os.getenv("SUPABASE_URL")
    key = os.getenv("SUPABASE_SERVICE_KEY")

    if not url or not key:
        raise ValueError(
            "Falta SUPABASE_URL o SUPABASE_SERVICE_KEY en .env\n"
            "La service_role key se obtiene en Supabase > Settings > API"
        )

    return create_client(url, key)


def obtener_predicciones_corregidas(
    client: Client,
    desde: datetime | None = None,
    solo_no_concluyentes: bool = False,
    modelo_version: str | None = None,
) -> list[dict]:
    """Consulta predicciones con feedback de enfermera, no excluidas."""
    query = (
        client.table("predicciones")
        .select(
            "id, categoria_modelo, label_enfermera, confianza, "
            "es_no_concluyente, imagen_storage_path, modelo_version, "
            "feedback_at, zona_anatomica, calidad_foto"
        )
        .not_.is_("label_enfermera", "null")
        .eq("excluida", False)
    )

    if desde:
        query = query.gte("feedback_at", desde.isoformat())

    if solo_no_concluyentes:
        query = query.eq("es_no_concluyente", True)

    if modelo_version:
        query = query.eq("modelo_version", modelo_version)

    resultado = query.order("feedback_at").execute()
    return resultado.data


def descargar_imagenes(
    client: Client,
    predicciones: list[dict],
    dir_destino: Path = DIR_NUEVAS,
) -> dict:
    """
    Descarga imagenes de Storage y las guarda en data/nuevas/{categoria}/.
    Usa la label de la ENFERMERA como categoria destino.
    """
    exportadas: set[str] = set()
    if REGISTRO_EXPORTADAS.exists():
        exportadas = set(json.loads(REGISTRO_EXPORTADAS.read_text()))

    stats = {"descargadas": 0, "saltadas": 0, "errores": 0}

    for pred in predicciones:
        pred_id = pred["id"]

        if pred_id in exportadas:
            stats["saltadas"] += 1
            continue

        categoria = pred["label_enfermera"]
        if categoria not in CATEGORIAS:
            print(f"  WARN: categoria desconocida '{categoria}' en {pred_id}")
            stats["errores"] += 1
            continue

        storage_path = pred["imagen_storage_path"]
        if storage_path.startswith("no_subida") or storage_path == "pendiente":
            stats["saltadas"] += 1
            continue

        carpeta = dir_destino / categoria
        carpeta.mkdir(parents=True, exist_ok=True)

        try:
            data = client.storage.from_("feedback-images").download(storage_path)
            extension = Path(storage_path).suffix or ".jpg"
            archivo_destino = carpeta / f"fb_{pred_id[:8]}{extension}"
            archivo_destino.write_bytes(data)

            exportadas.add(pred_id)
            stats["descargadas"] += 1
            print(f"  OK: {categoria}/fb_{pred_id[:8]}{extension}")
        except Exception as e:
            print(f"  ERROR descargando {pred_id}: {e}")
            stats["errores"] += 1

    REGISTRO_EXPORTADAS.parent.mkdir(parents=True, exist_ok=True)
    REGISTRO_EXPORTADAS.write_text(json.dumps(list(exportadas), indent=2))

    return stats


def generar_reporte(predicciones: list[dict], stats: dict) -> None:
    """Imprime estadisticas para decidir si reentrenar."""
    print("\n=== REPORTE DE EXPORTACION ===")
    print(f"Total predicciones con feedback: {len(predicciones)}")
    print(f"Descargadas: {stats['descargadas']}")
    print(f"Saltadas (ya existian o sin imagen): {stats['saltadas']}")
    print(f"Errores: {stats['errores']}")

    dist = Counter(p["label_enfermera"] for p in predicciones)
    print("\nDistribucion por categoria (label enfermera):")
    for cat in CATEGORIAS:
        print(f"  {cat}: {dist.get(cat, 0)}")

    correctas = sum(
        1 for p in predicciones if p["categoria_modelo"] == p["label_enfermera"]
    )
    if len(predicciones) > 0:
        accuracy = correctas / len(predicciones)
        print(f"\nAccuracy real del modelo: {accuracy:.1%} ({correctas}/{len(predicciones)})")

    errores = [
        p for p in predicciones if p["categoria_modelo"] != p["label_enfermera"]
    ]
    if errores:
        print("\nConfusiones mas frecuentes:")
        confusiones = Counter(
            (p["categoria_modelo"], p["label_enfermera"]) for p in errores
        )
        for (modelo, real), count in confusiones.most_common(10):
            print(f"  {modelo} -> {real}: {count}")

    no_concluyentes = sum(1 for p in predicciones if p["es_no_concluyente"])
    print(f"\nPredicciones no concluyentes: {no_concluyentes}/{len(predicciones)}")


def main():
    parser = argparse.ArgumentParser(
        description="Exportar imagenes corregidas de Supabase para reentrenamiento"
    )
    parser.add_argument("--desde", type=str, help="Fecha minima (YYYY-MM-DD)")
    parser.add_argument(
        "--solo-no-concluyentes",
        action="store_true",
        help="Solo exportar predicciones donde el modelo no estaba seguro",
    )
    parser.add_argument("--modelo", type=str, help="Filtrar por version de modelo")
    args = parser.parse_args()

    desde = datetime.fromisoformat(args.desde) if args.desde else None

    print("Conectando a Supabase...")
    client = conectar_supabase()

    print("Consultando predicciones corregidas...")
    predicciones = obtener_predicciones_corregidas(
        client,
        desde=desde,
        solo_no_concluyentes=args.solo_no_concluyentes,
        modelo_version=args.modelo,
    )

    print(f"Encontradas: {len(predicciones)}")

    if len(predicciones) == 0:
        print("No hay predicciones corregidas para exportar.")
        return

    print("Descargando imagenes...")
    stats = descargar_imagenes(client, predicciones)

    generar_reporte(predicciones, stats)

    print("\n=== SIGUIENTE PASO ===")
    print("Ejecutar: python -m src.data.retrain")
    print("(o usar el notebook de Colab, celda 6)")


if __name__ == "__main__":
    main()
