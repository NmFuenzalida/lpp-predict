"""
API REST para clasificacion de LPP.

Endpoints:
  POST /predecir     - Sube una foto, retorna clasificacion + tratamiento
  GET  /tratamiento  - Consulta tratamiento por estadio
  GET  /salud        - Health check

Para correr localmente:
  uvicorn src.api.app:app --reload --port 8000

Luego abrir http://localhost:8000/docs para ver la documentacion interactiva.
"""
from io import BytesIO

from fastapi import FastAPI, File, HTTPException, UploadFile
from PIL import Image

from src.config import CATEGORIAS
from src.api.inference import predecir_imagen
from src.treatments import obtener_tratamiento

app = FastAPI(
    title="API Clasificacion LPP",
    description="Clasifica lesiones por presion y recomienda tratamiento",
    version="0.1.0",
)


@app.get("/salud")
def salud():
    """Health check. Verifica que la API esta corriendo."""
    return {"estado": "ok", "categorias": CATEGORIAS}


@app.post("/predecir")
async def predecir(archivo: UploadFile = File(...)):
    """
    Recibe una foto de LPP y retorna:
    - Clasificacion (estadio predicho + confianza)
    - Tratamiento recomendado para ese estadio

    Acepta JPG, PNG o WEBP.
    """
    # Validar tipo de archivo
    if archivo.content_type not in ("image/jpeg", "image/png", "image/webp"):
        raise HTTPException(
            status_code=400,
            detail=f"Formato no soportado: {archivo.content_type}. Usar JPG, PNG o WEBP.",
        )

    # Leer imagen
    contenido = await archivo.read()
    try:
        imagen = Image.open(BytesIO(contenido))
    except Exception:
        raise HTTPException(status_code=400, detail="No se pudo leer la imagen.")

    # Clasificar
    resultado = predecir_imagen(imagen)

    # Obtener tratamiento para la categoria predicha
    tratamiento = obtener_tratamiento(resultado["categoria"])

    return {
        "clasificacion": {
            "categoria": resultado["categoria"],
            "confianza": round(resultado["confianza"], 3),
            "probabilidades": {
                k: round(v, 3) for k, v in resultado["probabilidades"].items()
            },
        },
        "tratamiento": tratamiento,
    }


@app.get("/tratamiento/{categoria}")
def consultar_tratamiento(categoria: str):
    """
    Consulta el tratamiento recomendado para un estadio especifico.

    Categorias validas: estadio_1, estadio_2, estadio_3, estadio_4,
    no_estadiable, tejido_profundo, sin_lesion
    """
    if categoria not in CATEGORIAS:
        raise HTTPException(
            status_code=404,
            detail=f"Categoria '{categoria}' no existe. Validas: {CATEGORIAS}",
        )
    return {
        "categoria": categoria,
        "tratamiento": obtener_tratamiento(categoria),
    }
