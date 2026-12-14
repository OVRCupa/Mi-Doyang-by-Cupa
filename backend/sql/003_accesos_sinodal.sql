-- QR del sinodal para el día del examen.
--  * Sirve una sola vez y solo dentro del día del examen.
--  * La tablet queda vinculada solo a esa convocatoria y solo hasta que termine el día.
--  * Se guarda solo el hash del código, nunca el código.

CREATE TABLE IF NOT EXISTS accesos_sinodal (
  hash_codigo TEXT PRIMARY KEY,
  academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
  convocatoria_id TEXT NOT NULL,
  nombre_sinodal TEXT NOT NULL,
  creado_por TEXT NOT NULL,
  creado_en TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  valido_desde TIMESTAMPTZ NOT NULL,
  expira_en TIMESTAMPTZ NOT NULL,
  dispositivo_id TEXT UNIQUE,
  nombre_dispositivo TEXT,
  usado_en TIMESTAMPTZ,
  revocado_en TIMESTAMPTZ,
  CHECK (expira_en > valido_desde)
);

CREATE INDEX IF NOT EXISTS idx_accesos_sinodal_tenant
  ON accesos_sinodal(academia_id);
