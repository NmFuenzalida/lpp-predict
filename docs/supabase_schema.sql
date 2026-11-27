-- ==============================================================
-- SCHEMA SUPABASE - Proyecto LPP
-- Ejecutar en: Supabase Dashboard > SQL Editor
-- ==============================================================

-- ==============================================================
-- TABLA PRINCIPAL: predicciones
-- Cada fila = una clasificacion realizada en la app
-- ==============================================================
CREATE TABLE predicciones (
    id              UUID DEFAULT gen_random_uuid() PRIMARY KEY,

    -- Resultado del modelo
    categoria_modelo    TEXT NOT NULL,
    confianza           REAL NOT NULL CHECK (confianza >= 0.0 AND confianza <= 1.0),
    probabilidades      JSONB NOT NULL,
    es_no_concluyente   BOOLEAN NOT NULL DEFAULT false,

    -- Version del modelo
    modelo_version      TEXT NOT NULL DEFAULT 'v1.0_efficientnet_b0_f16',

    -- Imagen
    imagen_storage_path TEXT NOT NULL,
    imagen_ancho        INTEGER,
    imagen_alto         INTEGER,
    imagen_bytes        INTEGER,

    -- Feedback de enfermera (NULL si no corrigio)
    label_enfermera     TEXT,
    correccion_coincide BOOLEAN GENERATED ALWAYS AS (
        CASE
            WHEN label_enfermera IS NULL THEN NULL
            ELSE label_enfermera = categoria_modelo
        END
    ) STORED,

    -- Contexto clinico (todos opcionales)
    zona_anatomica      TEXT,
    tiene_aposito       BOOLEAN,
    calidad_foto        TEXT,
    turno               TEXT,
    notas_enfermera     TEXT,

    -- Segunda lectura del LLM: candidatos a falso positivo / falso negativo
    revision_necesaria  BOOLEAN NOT NULL DEFAULT false,
    sugerencia_gemma    TEXT CHECK (
        sugerencia_gemma IS NULL OR sugerencia_gemma IN (
            'estadio_1', 'estadio_2', 'estadio_3', 'estadio_4',
            'no_estadiable', 'tejido_profundo', 'sin_lesion'
        )
    ),
    motivo_revision     TEXT,

    -- Control de calidad
    excluida            BOOLEAN NOT NULL DEFAULT false,
    motivo_exclusion    TEXT,

    -- Timestamps
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    feedback_at         TIMESTAMPTZ,

    -- Constraints de validacion
    CONSTRAINT chk_categoria_modelo CHECK (
        categoria_modelo IN (
            'estadio_1', 'estadio_2', 'estadio_3', 'estadio_4',
            'no_estadiable', 'tejido_profundo', 'sin_lesion'
        )
    ),
    CONSTRAINT chk_label_enfermera CHECK (
        label_enfermera IS NULL OR label_enfermera IN (
            'estadio_1', 'estadio_2', 'estadio_3', 'estadio_4',
            'no_estadiable', 'tejido_profundo', 'sin_lesion'
        )
    ),
    CONSTRAINT chk_zona_anatomica CHECK (
        zona_anatomica IS NULL OR zona_anatomica IN (
            'sacro', 'talon_izq', 'talon_der', 'trocanter_izq', 'trocanter_der',
            'isquion_izq', 'isquion_der', 'occipital', 'escapula_izq', 'escapula_der',
            'codo_izq', 'codo_der', 'maleolo_izq', 'maleolo_der', 'otra'
        )
    ),
    CONSTRAINT chk_calidad_foto CHECK (
        calidad_foto IS NULL OR calidad_foto IN (
            'buena', 'aceptable', 'mala', 'borrosa', 'oscura'
        )
    ),
    CONSTRAINT chk_turno CHECK (
        turno IS NULL OR turno IN ('manana', 'tarde', 'noche')
    ),
    CONSTRAINT chk_exclusion_coherente CHECK (
        (excluida = false AND motivo_exclusion IS NULL) OR
        (excluida = true AND motivo_exclusion IS NOT NULL)
    ),
    CONSTRAINT chk_probabilidades_no_vacio CHECK (
        jsonb_typeof(probabilidades) = 'object'
        AND probabilidades != '{}'::jsonb
    )
);

-- ==============================================================
-- INDICES
-- ==============================================================

-- Para el script de exportacion Python
CREATE INDEX idx_predicciones_export
    ON predicciones (label_enfermera, excluida)
    WHERE label_enfermera IS NOT NULL AND excluida = false;

-- Para dashboard/estadisticas
CREATE INDEX idx_predicciones_fecha
    ON predicciones (created_at DESC);

CREATE INDEX idx_predicciones_modelo_version
    ON predicciones (modelo_version);

CREATE INDEX idx_predicciones_no_concluyente
    ON predicciones (es_no_concluyente)
    WHERE es_no_concluyente = true;

CREATE INDEX idx_predicciones_categoria
    ON predicciones (categoria_modelo);

-- ==============================================================
-- TRIGGER: updated_at automatico
-- ==============================================================
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_predicciones_updated_at
    BEFORE UPDATE ON predicciones
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at();

-- ==============================================================
-- ROW LEVEL SECURITY (RLS)
-- ==============================================================
ALTER TABLE predicciones ENABLE ROW LEVEL SECURITY;

-- La clave anon viaja dentro del APK: se asume publica. Solo puede INSERTAR.
-- Sin politicas de SELECT ni UPDATE; los cambios pasan por las funciones RPC.
-- Para datos reales agregar autenticacion (Supabase Auth) y limitar a usuarios.
CREATE POLICY "anon_insert_predicciones" ON predicciones
    FOR INSERT TO anon
    WITH CHECK (
        label_enfermera IS NULL
        AND revision_necesaria = false
        AND excluida = false
    );

-- Bucket privado para las fotos; anon solo puede subir.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('feedback-images', 'feedback-images', false, 2097152, ARRAY['image/jpeg']);

CREATE POLICY "anon_subir_imagenes" ON storage.objects
    FOR INSERT TO anon
    WITH CHECK (bucket_id = 'feedback-images');

-- service_role tiene acceso completo por defecto (solo para scripts locales)

-- ==============================================================
-- RPC: Funcion segura para enviar feedback
-- ==============================================================
CREATE OR REPLACE FUNCTION enviar_feedback(
    p_prediccion_id UUID,
    p_label_enfermera TEXT,
    p_zona_anatomica TEXT DEFAULT NULL,
    p_tiene_aposito BOOLEAN DEFAULT NULL,
    p_calidad_foto TEXT DEFAULT NULL,
    p_turno TEXT DEFAULT NULL,
    p_notas TEXT DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    UPDATE predicciones
    SET
        label_enfermera = p_label_enfermera,
        zona_anatomica = p_zona_anatomica,
        tiene_aposito = p_tiene_aposito,
        calidad_foto = p_calidad_foto,
        turno = p_turno,
        notas_enfermera = p_notas,
        feedback_at = now()
    WHERE id = p_prediccion_id
      AND feedback_at IS NULL;

    RETURN FOUND;
END;
$$;

-- ==============================================================
-- RPC: Actualizar path de imagen despues de subir a Storage
-- ==============================================================
CREATE OR REPLACE FUNCTION actualizar_imagen_path(
    p_prediccion_id UUID,
    p_storage_path TEXT,
    p_ancho INTEGER DEFAULT NULL,
    p_alto INTEGER DEFAULT NULL,
    p_bytes INTEGER DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    UPDATE predicciones
    SET
        imagen_storage_path = p_storage_path,
        imagen_ancho = COALESCE(p_ancho, imagen_ancho),
        imagen_alto = COALESCE(p_alto, imagen_alto),
        imagen_bytes = COALESCE(p_bytes, imagen_bytes)
    WHERE id = p_prediccion_id
      AND imagen_storage_path = 'pendiente';

    RETURN FOUND;
END;
$$;

-- ==============================================================
-- RPC: Marcar discrepancia entre clasificador y LLM
-- ==============================================================
CREATE OR REPLACE FUNCTION marcar_revision(
    p_prediccion_id UUID,
    p_sugerencia TEXT,
    p_motivo TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    UPDATE predicciones
    SET revision_necesaria = true,
        sugerencia_gemma = p_sugerencia,
        motivo_revision = p_motivo
    WHERE id = p_prediccion_id
      AND revision_necesaria = false
      AND feedback_at IS NULL;

    RETURN FOUND;
END;
$$;
