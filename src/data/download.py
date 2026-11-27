"""
Funciones de descarga de datasets de heridas/LPP.
Cada función descarga de una fuente específica y organiza
las imágenes en las carpetas por categoría.

Patrón: cada función retorna un dict con el conteo de imágenes
descargadas por categoría, o un dict vacío si falla.
"""
import os
import shutil
import zipfile
from pathlib import Path

import requests
from tqdm import tqdm

from src.config import CATEGORIAS, DIR_RAW, MAPEO_CATEGORIAS


# ============================================
# UTILIDADES COMUNES
# ============================================

def descargar_archivo(url: str, destino: Path, descripcion: str = "") -> bool:
    """
    Descarga un archivo desde una URL con barra de progreso.
    Retorna True si fue exitoso, False si falló.
    """
    try:
        respuesta = requests.get(url, stream=True, timeout=60)
        respuesta.raise_for_status()

        # Obtener tamaño total para la barra de progreso
        total = int(respuesta.headers.get("content-length", 0))
        destino.parent.mkdir(parents=True, exist_ok=True)

        with open(destino, "wb") as f:
            with tqdm(total=total, unit="B", unit_scale=True, desc=descripcion) as barra:
                for chunk in respuesta.iter_content(chunk_size=8192):
                    f.write(chunk)
                    barra.update(len(chunk))
        return True

    except Exception as e:
        print(f"  ERROR descargando {descripcion}: {e}")
        return False


def mover_imagen_a_categoria(
    ruta_imagen: Path,
    categoria_original: str,
    dir_destino: Path,
) -> bool:
    """
    Mueve una imagen a la carpeta de categoría correcta,
    aplicando el mapeo de nombres si es necesario.
    """
    # Verificar que es una imagen válida
    extensiones_validas = {".jpg", ".jpeg", ".png", ".bmp", ".tiff", ".webp"}
    if ruta_imagen.suffix.lower() not in extensiones_validas:
        return False

    # Mapear categoría original a nuestra nomenclatura
    categoria = MAPEO_CATEGORIAS.get(categoria_original, "")
    if not categoria or categoria not in CATEGORIAS:
        return False

    carpeta_destino = dir_destino / categoria
    carpeta_destino.mkdir(parents=True, exist_ok=True)

    # Evitar sobreescribir: si ya existe, agregar sufijo
    nombre_final = ruta_imagen.name
    destino_final = carpeta_destino / nombre_final
    if destino_final.exists():
        nombre_final = f"{ruta_imagen.stem}_dup{ruta_imagen.suffix}"
        destino_final = carpeta_destino / nombre_final

    shutil.copy2(ruta_imagen, destino_final)
    return True


def contar_imagenes(dir_datos: Path) -> dict[str, int]:
    """Cuenta imágenes por categoría en un directorio."""
    extensiones = {".jpg", ".jpeg", ".png", ".bmp", ".tiff", ".webp"}
    conteo: dict[str, int] = {}
    for categoria in CATEGORIAS:
        carpeta = dir_datos / categoria
        if carpeta.exists():
            n = sum(1 for f in carpeta.iterdir() if f.suffix.lower() in extensiones)
            conteo[categoria] = n
        else:
            conteo[categoria] = 0
    return conteo


def extraer_zip(ruta_zip: Path, dir_destino: Path) -> bool:
    """Extrae un archivo ZIP en el directorio destino."""
    try:
        with zipfile.ZipFile(ruta_zip, "r") as z:
            z.extractall(dir_destino)
        return True
    except Exception as e:
        print(f"  ERROR extrayendo {ruta_zip.name}: {e}")
        return False


# ============================================
# FUENTE 1: PIID (GitHub / Google Drive)
# ============================================
# Dataset de 1091 imágenes de lesiones por presión
# Estadios 1-4, tamaño 299x299px
# Alojado en Google Drive

def descargar_piid(dir_destino: Path) -> dict[str, int]:
    """
    Descarga el dataset PIID desde Google Drive.
    Usa gdown porque Google Drive no permite descargas directas
    de archivos grandes con requests.
    El archivo viene en .rar, se extrae con 7-Zip via subprocess.
    """
    import subprocess

    print("\n--- Fuente 1: PIID (Pressure Injury Images Dataset) ---")
    print("  1091 imagenes, estadios 1-4, 299x299px")

    try:
        import gdown
    except ImportError:
        print("  ERROR: gdown no esta instalado. Ejecuta: pip install gdown")
        return {}

    # Verificar que 7-Zip esta disponible
    seven_zip = r"C:\Program Files\7-Zip\7z.exe"
    if not Path(seven_zip).exists():
        print("  ERROR: 7-Zip no encontrado. Instalalo desde https://7-zip.org")
        return {}

    # ID de la carpeta de Google Drive del PIID
    folder_id = "12JouktrzXIo6ywpSe2OYWRYNNIxlEKvK"
    dir_temp = dir_destino.parent / "_temp_piid"
    dir_temp.mkdir(parents=True, exist_ok=True)

    try:
        print("  Descargando desde Google Drive (puede tardar unos minutos)...")
        gdown.download_folder(
            id=folder_id,
            output=str(dir_temp),
            quiet=False,
        )

        # Extraer archivos .rar con 7-Zip directamente (mas confiable que rarfile)
        archivos_rar = list(dir_temp.rglob("*.rar"))
        for rar_path in archivos_rar:
            print(f"  Extrayendo {rar_path.name} con 7-Zip...")
            resultado = subprocess.run(
                [seven_zip, "x", str(rar_path), f"-o{dir_temp}", "-y"],
                capture_output=True, text=True,
            )
            if resultado.returncode != 0:
                print(f"  ERROR extrayendo: {resultado.stderr[:200]}")
                continue

        # Recorrer las carpetas descargadas y mover a nuestras categorias
        imagenes_movidas = 0
        for carpeta in dir_temp.rglob("*"):
            if carpeta.is_dir():
                nombre_carpeta = carpeta.name
                for imagen in carpeta.iterdir():
                    if mover_imagen_a_categoria(imagen, nombre_carpeta, dir_destino):
                        imagenes_movidas += 1

        print(f"  OK: {imagenes_movidas} imagenes procesadas del PIID")

    except Exception as e:
        print(f"  ERROR descargando PIID: {e}")
        print("  Puedes descargarlo manualmente desde:")
        print("  https://drive.google.com/drive/folders/12JouktrzXIo6ywpSe2OYWRYNNIxlEKvK")

    finally:
        if dir_temp.exists():
            shutil.rmtree(dir_temp, ignore_errors=True)

    return contar_imagenes(dir_destino)


# ============================================
# FUENTE 2: Kaggle - Pressure Ulcers Stages
# ============================================
# Requiere configurar kaggle.json con tus credenciales

def descargar_kaggle_pu_stages(dir_destino: Path) -> dict[str, int]:
    """
    Descarga el dataset 'pressure-ulcers-stages' desde Kaggle.
    Requiere: archivo kaggle.json con credenciales de la API.
    """
    print("\n--- Fuente 2: Kaggle - Pressure Ulcers Stages ---")

    try:
        from kaggle.api.kaggle_api_extended import KaggleApi
    except ImportError:
        print("  ERROR: kaggle no está instalado. Ejecuta: pip install kaggle")
        return {}

    try:
        api = KaggleApi()
        api.authenticate()
    except Exception:
        print("  ERROR: No se encontró kaggle.json o las credenciales son inválidas.")
        print("  Para configurar:")
        print("    1. Ve a https://www.kaggle.com/settings → API → Create New Token")
        print("    2. Guarda kaggle.json en ~/.kaggle/ (Linux) o C:\\Users\\TU_USUARIO\\.kaggle\\ (Windows)")
        return {}

    dir_temp = dir_destino.parent / "_temp_kaggle_pu"
    dir_temp.mkdir(parents=True, exist_ok=True)

    try:
        print("  Descargando dataset...")
        api.dataset_download_files(
            "sinemgokoz/pressure-ulcers-stages",
            path=str(dir_temp),
            unzip=True,
        )

        # Recorrer carpetas descargadas y mapear categorías
        imagenes_movidas = 0
        for carpeta in dir_temp.rglob("*"):
            if carpeta.is_dir() and not carpeta.name.startswith("_"):
                nombre_carpeta = carpeta.name
                for imagen in carpeta.iterdir():
                    if mover_imagen_a_categoria(imagen, nombre_carpeta, dir_destino):
                        imagenes_movidas += 1

        print(f"  OK: {imagenes_movidas} imágenes procesadas de Kaggle PU Stages")

    except Exception as e:
        print(f"  ERROR: {e}")

    finally:
        if dir_temp.exists():
            shutil.rmtree(dir_temp, ignore_errors=True)

    return contar_imagenes(dir_destino)


# ============================================
# FUENTE 3: Kaggle - Wound Classification
# ============================================

def descargar_kaggle_wound_class(dir_destino: Path) -> dict[str, int]:
    """
    Descarga el dataset 'wound-classification' de Ibrahim Fateen.
    Contiene heridas categorizadas en múltiples tipos.
    """
    print("\n--- Fuente 3: Kaggle - Wound Classification ---")

    try:
        from kaggle.api.kaggle_api_extended import KaggleApi
    except ImportError:
        print("  ERROR: kaggle no instalado.")
        return {}

    try:
        api = KaggleApi()
        api.authenticate()
    except Exception:
        print("  ERROR: Credenciales de Kaggle no configuradas.")
        return {}

    dir_temp = dir_destino.parent / "_temp_kaggle_wc"
    dir_temp.mkdir(parents=True, exist_ok=True)

    try:
        print("  Descargando dataset...")
        api.dataset_download_files(
            "ibrahimfateen/wound-classification",
            path=str(dir_temp),
            unzip=True,
        )

        imagenes_movidas = 0
        for carpeta in dir_temp.rglob("*"):
            if carpeta.is_dir() and not carpeta.name.startswith("_"):
                nombre_carpeta = carpeta.name
                for imagen in carpeta.iterdir():
                    if mover_imagen_a_categoria(imagen, nombre_carpeta, dir_destino):
                        imagenes_movidas += 1

        print(f"  OK: {imagenes_movidas} imágenes procesadas de Kaggle Wound Classification")

    except Exception as e:
        print(f"  ERROR: {e}")

    finally:
        if dir_temp.exists():
            shutil.rmtree(dir_temp, ignore_errors=True)

    return contar_imagenes(dir_destino)


# ============================================
# FUENTE 4: AZH Wound Care (GitHub UWM)
# ============================================
# 730 imágenes: venosa, diabética, presión, quirúrgica

def descargar_azh(dir_destino: Path) -> dict[str, int]:
    """
    Descarga el dataset AZH desde el repo de GitHub de UWM.
    Solo nos interesan las imágenes de tipo 'pressure'.
    """
    print("\n--- Fuente 4: AZH Wound Care Dataset ---")
    print("  730 imágenes totales, filtraremos solo tipo 'pressure'")

    base_url = "https://github.com/uwm-bigdata/wound-classification-using-images-and-locations/raw/main/dataset"
    dir_temp = dir_destino.parent / "_temp_azh"
    dir_temp.mkdir(parents=True, exist_ok=True)

    archivos_zip = ["Train.zip", "Test.zip"]
    exito = False

    for nombre_zip in archivos_zip:
        url = f"{base_url}/{nombre_zip}"
        ruta_zip = dir_temp / nombre_zip

        print(f"  Descargando {nombre_zip}...")
        if descargar_archivo(url, ruta_zip, nombre_zip):
            if extraer_zip(ruta_zip, dir_temp):
                exito = True

    if exito:
        # AZH usa letras para categorias: P=Pressure, D=Diabetic, V=Venous, S=Surgical
        # Solo nos interesan las de tipo P (presion)
        imagenes_movidas = 0
        for carpeta in dir_temp.rglob("*"):
            if carpeta.is_dir() and carpeta.name == "P":
                for imagen in carpeta.iterdir():
                    if mover_imagen_a_categoria(imagen, "Pressure", dir_destino):
                        imagenes_movidas += 1

        print(f"  OK: {imagenes_movidas} imagenes de presion procesadas del AZH")
    else:
        print("  ERROR: No se pudieron descargar los archivos del AZH.")
        print("  Descarga manual: https://github.com/uwm-bigdata/wound-classification-using-images-and-locations")

    # Limpiar
    if dir_temp.exists():
        shutil.rmtree(dir_temp, ignore_errors=True)

    return contar_imagenes(dir_destino)


# ============================================
# FUENTE 5: Figshare - Pressure Ulcer Images
# ============================================

def descargar_figshare(dir_destino: Path) -> dict[str, int]:
    """
    Descarga imágenes de LPP desde Figshare.
    Este dataset tiene ~40 archivos con imágenes de úlceras
    y sus segmentaciones.
    """
    print("\n--- Fuente 5: Figshare - Pressure Ulcer Images ---")

    # API de Figshare para obtener archivos del artículo
    article_id = "17206940"
    api_url = f"https://api.figshare.com/v2/articles/{article_id}/files"

    dir_temp = dir_destino.parent / "_temp_figshare"
    dir_temp.mkdir(parents=True, exist_ok=True)

    try:
        print("  Consultando API de Figshare...")
        respuesta = requests.get(api_url, timeout=30)
        respuesta.raise_for_status()
        archivos = respuesta.json()

        imagenes_descargadas = 0
        extensiones_img = {".jpg", ".jpeg", ".png", ".bmp", ".tiff"}

        for archivo in archivos:
            nombre = archivo.get("name", "")
            ext = Path(nombre).suffix.lower()

            # Solo descargar archivos de imagen (no JSONs ni segmentaciones)
            if ext in extensiones_img and "label" not in nombre.lower():
                url = archivo.get("download_url", "")
                if url:
                    ruta_local = dir_temp / nombre
                    if descargar_archivo(url, ruta_local, nombre):
                        # Estas imágenes son todas de LPP sin estadio específico,
                        # las asignamos a no_estadiable para revisión manual
                        carpeta = dir_destino / "no_estadiable"
                        carpeta.mkdir(parents=True, exist_ok=True)
                        shutil.copy2(ruta_local, carpeta / nombre)
                        imagenes_descargadas += 1

        print(f"  OK: {imagenes_descargadas} imágenes descargadas de Figshare")

    except Exception as e:
        print(f"  ERROR: {e}")

    finally:
        if dir_temp.exists():
            shutil.rmtree(dir_temp, ignore_errors=True)

    return contar_imagenes(dir_destino)


# ============================================
# FUENTE 6: Roboflow Universe (DTPI/SDTI)
# ============================================
# Datasets de deteccion de ulceras con categoria DTPI.
# Se descargan en formato YOLO y se parsean los labels
# para extraer la clase de cada imagen.

def _integrar_yolo_dataset(dataset_dir: Path, dir_destino: Path) -> int:
    """
    Parsea un dataset en formato YOLO y copia las imagenes
    a las carpetas de categoria correspondientes.

    Lee data.yaml para obtener el mapeo class_id -> nombre,
    luego lee cada archivo .txt de labels para saber la clase.
    """
    import yaml

    # Buscar data.yaml
    data_yaml = dataset_dir / "data.yaml"
    if not data_yaml.exists():
        yamls = list(dataset_dir.rglob("data.yaml"))
        if yamls:
            data_yaml = yamls[0]
        else:
            print("    No se encontro data.yaml")
            return 0

    with open(data_yaml) as f:
        config = yaml.safe_load(f)

    # Mapeo: id_clase -> nombre_clase
    nombres_clases = config.get("names", {})
    if isinstance(nombres_clases, list):
        nombres_clases = {i: name for i, name in enumerate(nombres_clases)}

    print(f"    Clases en dataset: {list(nombres_clases.values())}")

    imagenes_movidas = 0
    extensiones_img = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}

    # Recorrer splits: train, valid, test
    for split in ["train", "valid", "test"]:
        img_dir = dataset_dir / split / "images"
        label_dir = dataset_dir / split / "labels"

        if not img_dir.exists():
            continue

        for img_path in img_dir.iterdir():
            if img_path.suffix.lower() not in extensiones_img:
                continue

            # Buscar archivo de labels correspondiente
            label_path = label_dir / f"{img_path.stem}.txt"
            if not label_path.exists():
                continue

            # Leer primera linea para obtener clase principal
            try:
                texto = label_path.read_text().strip()
                if not texto:
                    continue
                primera_linea = texto.split("\n")[0]
                class_id = int(primera_linea.split()[0])
                nombre_clase = nombres_clases.get(class_id, "")
            except (ValueError, IndexError):
                continue

            # Mapear a nuestra categoria y copiar
            if mover_imagen_a_categoria(img_path, nombre_clase, dir_destino):
                imagenes_movidas += 1

    return imagenes_movidas


def descargar_roboflow(dir_destino: Path) -> dict[str, int]:
    """
    Descarga datasets de LPP desde Roboflow Universe.
    Especialmente valioso por las imagenes de DTPI (tejido profundo)
    que son escasas en otras fuentes.

    Requiere: pip install roboflow
    API key gratuita en https://app.roboflow.com/settings/api
    """
    print("\n--- Fuente 6: Roboflow Universe (DTPI) ---")

    try:
        from roboflow import Roboflow
    except ImportError:
        print("  ERROR: roboflow no instalado. Ejecuta: pip install roboflow")
        return {}

    api_key = os.environ.get("ROBOFLOW_API_KEY", "")
    if not api_key:
        print("  ERROR: Necesitas una API key de Roboflow (gratis)")
        print("  1. Crear cuenta en https://app.roboflow.com")
        print("  2. Ir a Settings > API Keys")
        print("  3. Configurar: os.environ['ROBOFLOW_API_KEY'] = 'tu_key'")
        return {}

    rf = Roboflow(api_key=api_key)

    # Datasets de Roboflow Universe que contienen DTPI
    datasets_config = [
        {
            "workspace": "astri-q9png",
            "project": "pressure-ulcers",
            "version": 1,
            "desc": "ASTRI Pressure Ulcers (~300 DTPI)",
        },
        {
            "workspace": "pressure-injury",
            "project": "maskrcnn-swd7w",
            "version": 1,
            "desc": "Pressure Injury Staging (720 imgs con DTI)",
        },
    ]

    dir_temp = dir_destino.parent / "_temp_roboflow"
    dir_temp.mkdir(parents=True, exist_ok=True)
    imagenes_totales = 0

    for cfg in datasets_config:
        try:
            print(f"  Descargando: {cfg['desc']}...")
            project = rf.workspace(cfg["workspace"]).project(cfg["project"])
            project.version(cfg["version"]).download(
                "yolov8",
                location=str(dir_temp / cfg["project"]),
            )

            # Parsear labels YOLO e integrar a nuestras carpetas
            dataset_dir = dir_temp / cfg["project"]
            n = _integrar_yolo_dataset(dataset_dir, dir_destino)
            imagenes_totales += n
            print(f"  OK: {n} imagenes integradas de {cfg['desc']}")

        except Exception as e:
            print(f"  ERROR con {cfg['desc']}: {e}")

    # Limpiar
    if dir_temp.exists():
        shutil.rmtree(dir_temp, ignore_errors=True)

    print(f"  Total Roboflow: {imagenes_totales} imagenes")
    return contar_imagenes(dir_destino)


# ============================================
# FUNCIÓN PRINCIPAL: DESCARGAR TODO
# ============================================

def descargar_todos_los_datasets(dir_destino: Path | None = None) -> dict[str, int]:
    """
    Ejecuta todas las funciones de descarga secuencialmente.
    Si una falla, continúa con la siguiente (graceful degradation).

    Retorna el conteo final de imágenes por categoría.
    """
    if dir_destino is None:
        dir_destino = DIR_RAW

    # Asegurar que existen las carpetas de categorías
    for categoria in CATEGORIAS:
        (dir_destino / categoria).mkdir(parents=True, exist_ok=True)

    print("=" * 55)
    print("  DESCARGA DE DATASETS DE HERIDAS / LPP")
    print("=" * 55)

    # Lista de funciones de descarga en orden
    # Cada una es independiente: si una falla, las demás siguen
    fuentes = [
        ("PIID", descargar_piid),
        ("Kaggle PU Stages", descargar_kaggle_pu_stages),
        # Kaggle Wound Classification omitido: solo tiene Abrasions, no LPP
        ("AZH Wound Care", descargar_azh),
        ("Figshare", descargar_figshare),
        ("Roboflow DTPI", descargar_roboflow),
    ]

    resultados: dict[str, dict[str, int]] = {}
    for nombre, funcion in fuentes:
        try:
            conteo = funcion(dir_destino)
            resultados[nombre] = conteo
        except Exception as e:
            print(f"\n  ERROR INESPERADO en {nombre}: {e}")
            resultados[nombre] = {}

    # Conteo final acumulado
    conteo_final = contar_imagenes(dir_destino)

    # Imprimir reporte
    print("\n" + "=" * 55)
    print("  REPORTE FINAL DE DESCARGA")
    print("=" * 55)
    total = 0
    for categoria in CATEGORIAS:
        n = conteo_final.get(categoria, 0)
        total += n
        barra = "#" * min(n // 5, 40)  # Barra visual proporcional
        print(f"  {categoria:<20} {n:>5} imgs  {barra}")

    print(f"  {'TOTAL':<20} {total:>5} imgs")
    print("=" * 55)

    return conteo_final
