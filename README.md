# LPP Predict

**Prototipo Android en desarrollo** para explorar cómo las correcciones de enfermería pueden mejorar un clasificador de lesiones por presión (LPP).

El proyecto tiene dos objetivos.

1. **Aplicación.** Tomar una foto, obtener una clasificación orientativa en el teléfono y consultar una guía por categoría.
2. **Obtención de datos.** Guardar las confirmaciones y correcciones de enfermería para construir un conjunto de ejemplos con el que reentrenar el clasificador.

Desarrollo iniciado en febrero de 2026.

> [!WARNING]
> **Prototipo para investigación y desarrollo. El clasificador actual falla incluso con piel sana y carece de validación clínica.** La demo usa casos ficticios. Revisa el [estado del modelo](#estado-del-modelo) y [qué falta por pulir](#qué-falta-por-pulir).

## Demo con casos ficticios

Cada ejemplo parte de una predicción del clasificador y una segunda lectura de Gemma. Abre el caso para ver cómo la revisión de enfermería determina qué etiqueta se exportaría para reentrenar. Las salidas de los modelos están simuladas.

<details open>
<summary><strong>Caso 1 · El clasificador indica «no estadiable» y Gemma propone «sin lesión»</strong></summary>

1. La discrepancia marca el caso para revisión.
2. Enfermería confirma **sin lesión**. La clasificación inicial fue un **falso positivo**.
3. La etiqueta humana queda como `sin_lesion`. En el flujo implementado, la foto revisada se exportaría a `data/nuevas/sin_lesion/`.

</details>

<details>
<summary><strong>Caso 2 · El clasificador indica «sin lesión» y Gemma propone «estadio 2»</strong></summary>

Enfermería confirma **estadio 2**. La clasificación inicial fue un **falso negativo** y la etiqueta humana queda como `estadio_2`.

</details>

<details>
<summary><strong>Caso 3 · El clasificador indica «estadio 3» y Gemma propone «estadio 2»</strong></summary>

Enfermería registra **no estadiable**. Ambos modelos dieron una categoría distinta a la revisión. La etiqueta humana queda como `no_estadiable`.

</details>

## Primera etapa con Gemma en el teléfono

El clasificador **EfficientNet-B0** (TFLite, unos 8 MB) genera la predicción inicial. **Gemma 3n E4B** (INT4, descarga de unos 4,4 GB) es un LLM multimodal compacto que puede dar una segunda lectura local. Si propone otra categoría, la app intenta marcar la discrepancia en Supabase para revisión humana. Una confianza inferior al 60 % se muestra como **no concluyente** en la app.

```mermaid
flowchart LR
    A["Foto"] --> B["EfficientNet-B0 · categoría inicial"]
    B --> C["Gemma 3n · segunda lectura opcional"]
    C -->|"Si difieren, marca el caso"| D["Revisión de enfermería"]
    B -->|"Confirmación o corrección manual"| D
    D --> E["Supabase · foto y etiqueta revisada"]
    E --> F["Exportación y reentrenamiento"]
```

Gemma se usa preentrenado con instrucciones en el prompt. La etiqueta que se exporta es la confirmada por una persona. Si la persona acepta la sugerencia de Gemma en la app, el registro queda marcado como `CORRECCION_GEMMA`. La integración está escrita y queda pendiente medir memoria, latencia y calidad en teléfonos reales.

<details>
<summary>Consulta de discrepancias pendientes en Supabase</summary>

```sql
select id, categoria_modelo, sugerencia_gemma, confianza
from predicciones
where revision_necesaria and label_enfermera is null;
```

</details>

## Cómo funciona

1. La persona toma una foto o la elige de la galería.
2. El clasificador entrega categoría y confianza; bajo 60 % se muestra como **no concluyente**.
3. La app muestra la guía de cuidados de esa categoría y, si está activo, el comentario del LLM.
4. La persona confirma o corrige, con zona anatómica y calidad de foto opcionales.
5. Sin conexión, los envíos quedan en cola y se reintentan.
6. Los scripts exportan las fotos con etiqueta revisada y permiten reentrenar el clasificador. [Exportación](src/data/export_supabase.py) · [Reentrenamiento](src/data/retrain.py)

Categorías: estadios 1 a 4, no estadiable, lesión de tejido profundo y sin lesión.

## Estado del modelo

**El modelo actual no sirve todavía para clasificar.** En una revisión interna con hasta 40 imágenes por categoría, la versión integrada en la app respondió solo `no_estadiable` o `tejido_profundo`, incluso ante recortes de piel sana. Las cifras de exactitud obtenidas durante el desarrollo se calcularon sobre un test con solo esas dos clases y se descartaron. Por eso este repositorio no publica pesos ni métricas.

## Qué falta por pulir

**Modelo y datos**

- [ ] Auditar las fuentes: el código asigna a `no_estadiable` imágenes de presión sin estadio, y hay archivos rotulados como heridas crónicas genéricas.
- [ ] Equilibrar clases (`sin_lesion` es la más escasa y hoy sale de recortes de esquinas).
- [ ] Separar train y test por fuente y por paciente, para evitar que el modelo aprenda a reconocer el dataset.
- [ ] Reportar métricas por clase sobre las siete categorías.
- [ ] Alinear categorías: `src/config.py` ya incluye `dai` y `marsi`, que la app y la base de datos aún no admiten.

**Aplicación**

- [ ] Medir Gemma en teléfonos reales y evaluar un modelo más liviano.
- [ ] Guardar sin conexión las marcas de revisión del LLM (hoy se pierden).
- [ ] Agregar autenticación de usuarios y registro de consentimiento.
- [ ] Pulir la interfaz y los textos, y agregar capturas con imágenes ficticias.
- [ ] Probar de extremo a extremo la base de datos y la sincronización.

## Privacidad y seguridad

- El repositorio excluye fotos clínicas, pesos, credenciales y datos de pacientes.
- Las credenciales van en `.env` (ignorado por git) o en `--dart-define`. Plantilla: [`.env.example`](.env.example).
- La clasificación y el LLM corren en el teléfono. **Si se configura Supabase, las fotos se suben** a un bucket privado.
- Antes de subir, la foto se comprime y se le quitan los metadatos EXIF (ubicación, fecha, equipo). Esto no anonimiza lo que se ve en la imagen.
- La clave `anon` queda dentro del APK, así que se trata como pública: las reglas solo permiten insertar y llamar funciones acotadas; no permiten leer la tabla ni las fotos.
- La clave `service_role` se usa únicamente en el computador que exporta datos. Nunca en la app.
- `HF_TOKEN` también queda dentro del APK: usar un token de solo lectura y no distribuir esa compilación.

Usar fotos clínicas reales exige autorización institucional, aprobación ética, consentimiento informado y autenticación de usuarios, que este prototipo no implementa.

## Ejecutar

### Entrenamiento (Python)

```bash
pip install -r requirements.txt
cp .env.example .env          # completar las claves propias
python download_datasets.py   # PIID requiere 7-Zip en Windows
python -c "from src.models.train import entrenar; entrenar()"
```

Exportar a TFLite con `notebooks/05_exportar_tflite.ipynb` y copiar `modelo_lpp_f16.tflite` a `mobile/assets/models/`.

### Base de datos (opcional)

Ejecutar [`docs/supabase_schema.sql`](docs/supabase_schema.sql) en un proyecto nuevo de Supabase. Crea la tabla, el bucket y las reglas de acceso.

```bash
python -m src.data.export_supabase   # descarga las fotos corregidas
python -c "from src.data.retrain import pipeline_reentrenamiento; pipeline_reentrenamiento()"
```

### Aplicación (Flutter, Android)

```bash
cd mobile
flutter pub get
flutter test
flutter run \
  --dart-define=SUPABASE_URL=... \
  --dart-define=SUPABASE_ANON_KEY=... \
  --dart-define=HF_TOKEN=...
```

Las tres variables son opcionales. Para clasificar fotos hay que colocar antes el archivo TFLite exportado en `mobile/assets/models/`. Para activar Gemma hay que usar un token propio y aceptar sus condiciones de uso en Hugging Face.

También hay una API FastAPI para pruebas locales (`uvicorn src.api.app:app`). No tiene autenticación: no exponerla a internet.

## Fuentes de datos

Las imágenes no se redistribuyen. Cada fuente tiene sus propias condiciones, que deben revisarse antes de usarla.

| Fuente | Identificador |
|---|---|
| PIID | Carpeta pública de Google Drive referenciada en `src/data/download.py` |
| Kaggle | `sinemgokoz/pressure-ulcers-stages`, `ibrahimfateen/wound-classification` |
| AZH Wound Care | `uwm-bigdata/wound-classification-using-images-and-locations` |
| Figshare | Artículo `17206940` |
| Roboflow Universe | `astri-q9png/pressure-ulcers`, `pressure-injury/maskrcnn-swd7w` |

Las guías de cuidado son un resumen orientativo basado en NPUAP/EPUAP y no reemplazan los protocolos de cada institución ni el juicio clínico.

## Tecnología

| Componente | Uso |
|---|---|
| Flutter | Aplicación Android |
| TensorFlow / TFLite, EfficientNet-B0 | Entrenamiento y clasificación en el teléfono |
| Gemma 3n con `flutter_gemma` | Segunda lectura local |
| Supabase | Correcciones y fotos para reentrenar |
| FastAPI | API de pruebas |
