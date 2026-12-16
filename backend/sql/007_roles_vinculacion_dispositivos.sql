-- Permite generar códigos QR de vinculación para dispositivos de dueño y recepción
-- además de instructor y tutor.

ALTER TABLE codigos_vinculacion
  DROP CONSTRAINT IF EXISTS codigos_vinculacion_rol_check;

ALTER TABLE codigos_vinculacion
  ADD CONSTRAINT codigos_vinculacion_rol_check
  CHECK (rol IN ('dueno', 'recepcion', 'instructor', 'tutor'));

ALTER TABLE dispositivos_vinculados
  DROP CONSTRAINT IF EXISTS dispositivos_vinculados_rol_check;

ALTER TABLE dispositivos_vinculados
  ADD CONSTRAINT dispositivos_vinculados_rol_check
  CHECK (rol IN ('dueno', 'recepcion', 'instructor', 'tutor'));
