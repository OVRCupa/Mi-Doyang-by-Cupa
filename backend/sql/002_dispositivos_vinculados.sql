-- Vinculación de celulares con un código de un solo uso:
--  * instructores: QR que se muestra en la computadora (vence en 5 minutos);
--  * familias (tutores): link por WhatsApp o QR (vence en 72 horas).
-- Se guarda solo el hash del código, nunca el código.

CREATE TABLE IF NOT EXISTS codigos_vinculacion (
  hash_codigo TEXT PRIMARY KEY,
  academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
  rol TEXT NOT NULL CHECK (rol IN ('instructor', 'tutor')),
  usuario_id TEXT REFERENCES usuarios_academia(id) ON DELETE CASCADE,
  tutor_id TEXT,
  nombre_titular TEXT NOT NULL,
  creado_por TEXT NOT NULL,
  creado_en TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expira_en TIMESTAMPTZ NOT NULL,
  usado_en TIMESTAMPTZ,
  CHECK ((rol = 'instructor' AND usuario_id IS NOT NULL) OR (rol = 'tutor' AND tutor_id IS NOT NULL))
);

CREATE INDEX IF NOT EXISTS idx_codigos_vinculacion_tenant
  ON codigos_vinculacion(academia_id);

CREATE TABLE IF NOT EXISTS dispositivos_vinculados (
  id TEXT PRIMARY KEY,
  academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
  rol TEXT NOT NULL CHECK (rol IN ('instructor', 'tutor')),
  usuario_id TEXT REFERENCES usuarios_academia(id) ON DELETE CASCADE,
  tutor_id TEXT,
  nombre_titular TEXT NOT NULL,
  nombre TEXT NOT NULL,
  vinculado_en TIMESTAMPTZ NOT NULL,
  revocado_en TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_dispositivos_vinculados_tenant
  ON dispositivos_vinculados(academia_id);
CREATE INDEX IF NOT EXISTS idx_dispositivos_vinculados_tutor
  ON dispositivos_vinculados(academia_id, tutor_id);
