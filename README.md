# LPP Predict

> [!IMPORTANT]
> 🚧 **Aplicación en desarrollo.** Todavía está en construcción y falta pulir muchas cosas: la interfaz, el modelo, los datos y las pruebas en teléfonos. Revisa [qué falta por pulir](#qué-falta-por-pulir).

Aplicación Android para que profesionales de enfermería fotografíen una lesión por presión (LPP), reciban una clasificación orientativa y **devuelvan correcciones que alimentan el reentrenamiento del modelo**.

El proyecto tiene dos objetivos:

1. **Aplicación**: clasificar en el teléfono, sin conexión, y mostrar una guía de cuidados por categoría.
2. **Obtención de datos**: reunir ejemplos corregidos por personas, en especial los errores del modelo, para entrenar versiones mejores.

Desarrollo iniciado en febrero de 2026.

> [!WARNING]
> **Prototipo de investigación. No es un dispositivo médico y no debe usarse para decidir sobre pacientes.** El modelo no está validado (ver [Estado del modelo](#estado-del-modelo)).

## Primera etapa: un LLM pequeño apoya al clasificador

El clasificador (EfficientNet-B0, unos 8 MB) todavía tiene pocos datos. En esta etapa se integró además un LLM multimodal compacto que corre en el teléfono, **Gemma 3n E4B** (INT4, descarga de unos 4,4 GB), como segunda lectura de cada foto.

Cuando ambos discrepan, el caso queda marcado como candidato a **falso positivo, falso negativo o confusión de estadio**. Una persona lo revisa, y su etiqueta es la que entra al reentrenamiento.

```mermaid
flowchart TD
    A[Foto] --> B[EfficientNet-B0 en el teléfono]
    A --> C[Gemma 3n en el teléfono]
    B -->|categoría inicial| C
    B --> D{¿Discrepan o la confianza<br/>es menor a 60 %?}
    C --> D
    D --> E[Revisión de enfermería]
    E --> F[(Supabase: foto + etiqueta)]
    F --> G[Exportar y reentrenar]
    G -->|nuevo .tflite| B
```

| Clasificador | Persona que revisa | Ejemplo para reentrenar |
|---|---|---|
| Lesión | `sin_lesion` | Falso positivo |
| `sin_lesion` | Lesión | Falso negativo |
| Un estadio | Otro estadio | Confusión entre estadios |
| Categoría X | Categoría X | Acierto confirmado |

Límites del diseño:

- El LLM **no entrena ni ajusta** al clasificador por sí solo: propone casos a revisar. Gemma se usa preentrenado, con instrucciones en el prompt.
- Una sugerencia del LLM solo se vuelve etiqueta si una persona la acepta, y queda anotada como `CORRECCION_GEMMA` para poder separarla.
- Sin `HF_TOKEN`, la app funciona solo con el clasificador.
- La integración está escrita, pero falta medir memoria, latencia y calidad en teléfonos reales.

Cola de revisión pendiente:

```sql
select id, categoria_modelo, sugerencia_gemma, confianza
from predicciones
where revision_necesaria and label_enfermera is null;
```

## Cómo funciona

1. La persona toma una foto o la elige de la galería.
2. El clasificador entrega categoría y confianza; bajo 60 % se muestra como **no concluyente**.
3. La app muestra la guía de cuidados de esa categoría y, si está activo, el comentario del LLM.
4. La persona confirma o corrige, con zona anatómica y calidad de foto opcionales.
5. Sin conexión, los envíos quedan en cola y se reintentan.
6. `export_supabase.py` descarga las fotos corregidas y `retrain.py` reentrena.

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

- El repositorio **no incluye** imágenes, pesos, credenciales ni datos de pacientes.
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

Los tres parámetros son opcionales. Para Gemma hay que aceptar sus condiciones de uso en Hugging Face.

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
