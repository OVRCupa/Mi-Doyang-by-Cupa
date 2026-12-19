-- Los QR de "Enlazar QR" (dueño y recepción) no se podían guardar: la regla de
-- la tabla solo aceptaba instructor o familia. Se quita esa regla combinada y
-- queda solo la lista de roles válidos (007).

ALTER TABLE codigos_vinculacion
  DROP CONSTRAINT IF EXISTS codigos_vinculacion_check;

ALTER TABLE dispositivos_vinculados
  DROP CONSTRAINT IF EXISTS dispositivos_vinculados_check;
