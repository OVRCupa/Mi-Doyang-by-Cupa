-- Esquema relacional PostgreSQL para producción · Mi Doyang by Cupa (D-04)
-- Homologado con la arquitectura Node.js / TypeScript + SQL de OVR-CUPA-V2.
-- Todos los importes monetarios se almacenan en centavos enteros MXN (BIGINT / INTEGER).

CREATE TABLE IF NOT EXISTS academias (
  id TEXT PRIMARY KEY,
  nombre TEXT NOT NULL,
  lema TEXT NOT NULL DEFAULT '',
  telefono TEXT NOT NULL DEFAULT '',
  direccion TEXT NOT NULL DEFAULT '',
  rfc_opcional TEXT,
  color_primario_hex TEXT NOT NULL DEFAULT '#1644AD',
  prefijo_caja TEXT NOT NULL DEFAULT 'CAJA1',
  dia_limite_pago INTEGER NOT NULL DEFAULT 5 CHECK (dia_limite_pago BETWEEN 1 AND 28),
  mensualidad_base_centavos INTEGER NOT NULL DEFAULT 80000 CHECK (mensualidad_base_centavos >= 0),
  actualizado_en TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS usuarios_academia (
  id TEXT PRIMARY KEY,
  academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
  correo TEXT NOT NULL UNIQUE,
  nombre TEXT NOT NULL,
  rol TEXT NOT NULL CHECK (rol IN ('dueno', 'recepcion', 'instructor', 'tutor')),
  tutor_id_opcional TEXT,
  password_hash TEXT NOT NULL,
  activo BOOLEAN NOT NULL DEFAULT TRUE,
  creado_en TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_usuarios_academia_tenant
  ON usuarios_academia(academia_id);

CREATE TABLE IF NOT EXISTS tickets_pago (
  id TEXT PRIMARY KEY,
  academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
  folio TEXT NOT NULL,
  tutor_id TEXT NOT NULL,
  metodo_pago TEXT NOT NULL CHECK (metodo_pago IN ('efectivo', 'transferencia', 'terminal')),
  referencia_pago TEXT,
  total_pagado_centavos INTEGER NOT NULL CHECK (total_pagado_centavos > 0),
  codigo_verificacion_qr TEXT NOT NULL,
  cancelado BOOLEAN NOT NULL DEFAULT FALSE,
  motivo_cancelacion TEXT,
  folio_reverso TEXT,
  emitido_en_iso TEXT NOT NULL,
  UNIQUE (academia_id, folio)
);

CREATE INDEX IF NOT EXISTS idx_tickets_academia_folio
  ON tickets_pago(academia_id, folio);

CREATE TABLE IF NOT EXISTS gastos_academia (
  id TEXT PRIMARY KEY,
  academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
  concepto TEXT NOT NULL,
  categoria TEXT NOT NULL,
  monto_centavos INTEGER NOT NULL CHECK (monto_centavos > 0),
  metodo_pago TEXT NOT NULL CHECK (metodo_pago IN ('efectivo', 'transferencia', 'terminal')),
  referencia_opcional TEXT,
  fecha_iso TEXT NOT NULL,
  cancelado BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX IF NOT EXISTS idx_gastos_academia_tenant
  ON gastos_academia(academia_id, fecha_iso);

CREATE TABLE IF NOT EXISTS eventos_outbox_procesados (
  evento_id TEXT PRIMARY KEY,
  academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
  tipo_operacion TEXT NOT NULL,
  entidad_id TEXT NOT NULL,
  creado_en_iso TEXT NOT NULL,
  payload_json JSONB NOT NULL,
  recibido_en TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_outbox_academia
  ON eventos_outbox_procesados(academia_id, recibido_en DESC);

CREATE TABLE IF NOT EXISTS snapshots_academia (
  academia_id TEXT PRIMARY KEY REFERENCES academias(id) ON DELETE CASCADE,
  estado_json JSONB NOT NULL,
  actualizado_en TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS bitacora_auditoria (
  id BIGSERIAL PRIMARY KEY,
  academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
  usuario_id TEXT NOT NULL,
  rol TEXT NOT NULL,
  accion TEXT NOT NULL,
  detalle TEXT NOT NULL,
  creado_en TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
