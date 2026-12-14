-- Cambios que mandan celulares y tablets (instructor, sinodal, familia).
--  * La computadora de la academia los trae en orden con GET /api/v1/sync/cambios?desde=N
--    y los aplica a su estado; después sube el estado completo como siempre.
--  * Se guarda solo lo que llegó; la computadora decide qué aplica.

CREATE TABLE IF NOT EXISTS cambios_para_computadora (
  secuencia BIGSERIAL PRIMARY KEY,
  academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
  evento_id TEXT NOT NULL,
  tipo_operacion TEXT NOT NULL,
  entidad_id TEXT NOT NULL,
  payload_json JSONB NOT NULL,
  rol_origen TEXT NOT NULL,
  usuario_origen TEXT NOT NULL,
  creado_en_iso TEXT NOT NULL,
  recibido_en TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_cambios_para_computadora
  ON cambios_para_computadora(academia_id, secuencia);
