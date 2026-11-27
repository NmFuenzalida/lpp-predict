"""
Script principal para descargar datasets de heridas/LPP.

Uso local:
    python download_datasets.py

Uso en Colab:
    !python download_datasets.py --colab

Este script intenta descargar de todas las fuentes disponibles.
Si una fuente falla (por credenciales, red, etc.), avisa y sigue
con las demás. Al final muestra un reporte con el conteo total.
"""
import argparse
import sys
from pathlib import Path

# Agregar la raíz del proyecto al path para poder importar src/
sys.path.insert(0, str(Path(__file__).resolve().parent))

# Cargar variables de entorno desde .env (credenciales de Kaggle, etc.)
from dotenv import load_dotenv
load_dotenv()

from src.config import DIR_RAW, en_colab, obtener_dir_datos
from src.data.download import descargar_todos_los_datasets


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Descarga datasets de heridas/LPP desde múltiples fuentes"
    )
    parser.add_argument(
        "--colab",
        action="store_true",
        help="Usar rutas de Colab (/content/data/raw)",
    )
    parser.add_argument(
        "--dir",
        type=str,
        default=None,
        help="Directorio destino personalizado para las imágenes",
    )
    args = parser.parse_args()

    # Determinar directorio de destino
    if args.dir:
        dir_destino = Path(args.dir)
    elif args.colab or en_colab():
        dir_destino = obtener_dir_datos() / "raw"
    else:
        dir_destino = DIR_RAW

    print(f"Directorio de destino: {dir_destino}\n")

    # Ejecutar descarga
    conteo = descargar_todos_los_datasets(dir_destino)

    # Resumen rápido
    total = sum(conteo.values())
    if total == 0:
        print("\nNo se descargaron imágenes. Revisa los mensajes de error arriba.")
        print("Puedes descargar manualmente y colocar las imágenes en:")
        print(f"  {dir_destino}/<nombre_categoria>/")
    else:
        print(f"\nTotal: {total} imágenes listas en {dir_destino}")
        print("Siguiente paso: ejecutar el notebook de exploración de datos.")


if __name__ == "__main__":
    main()
