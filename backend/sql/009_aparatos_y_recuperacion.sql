-- Lista de aparatos enlazados en la nube y código de recuperación del dueño.
-- El Worker aplica esto mismo solo al usarse; aquí queda para revisarlo.

CREATE TABLE IF NOT EXISTS dispositivos_vinculados (
  id TEXT PRIMARY KEY,
  academia_id TEXT NOT NULL,
  rol TEXT NOT NULL,
  usuario_id TEXT,
  tutor_id TEXT,
  nombre_titular TEXT NOT NULL,
  nombre TEXT NOT NULL,
  vinculado_en TIMESTAMPTZ NOT NULL,
  revocado_en TIMESTAMPTZ
);

-- Solo la huella del código, nunca el código.
ALTER TABLE usuarios_academia ADD COLUMN IF NOT EXISTS recuperacion_hash TEXT;
